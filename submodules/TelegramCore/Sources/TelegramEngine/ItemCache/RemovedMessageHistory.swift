import Foundation
import Postbox

public enum RemovedMessageHistory {
    private static let chatLimit = 128
    private static let messageLimit = 100

    // Presence of this index is the opt-in. Keep the index and its buckets in the
    // account's Postbox, so a deletion and the change to the visible cache commit together.
    struct Index: Codable {
        var peers: [PeerId] = []
    }

    struct Bucket: Codable {
        var messages: [Snapshot] = []
    }

    struct Snapshot: Codable {
        let index: MessageIndex
        let stableId: Int32
        let version: Int32
        let threadId: Int64?
        let text: String
        let entities: [MessageTextEntity]
        let author: Data?

        init?(_ message: Message) {
            guard message.id.namespace == Namespaces.Message.Cloud, message.flags.contains(.Incoming),
                  !message.flags.contains(.CopyProtected), !message.text.isEmpty,
                  message.autoremoveAttribute == nil, message.autoclearAttribute == nil,
                  !message.attributes.contains(where: { $0 is RestrictedContentMessageAttribute || $0 is EphemeralMessageAttribute || $0 is EphemeralReplacementMessageAttribute }),
                  message.media.allSatisfy({ $0 is TelegramMediaWebpage || $0 is TelegramMediaImage || $0 is TelegramMediaFile }) else {
                return nil
            }
            self.index = message.index
            self.stableId = Int32(bitPattern: message.stableId)
            self.version = Int32(bitPattern: message.stableVersion &+ 1)
            self.threadId = message.threadId
            self.text = message.text
            self.entities = message.textEntitiesAttribute?.entities ?? []
            if let author = message.author, author.id != message.id.peerId {
                let encoder = PostboxEncoder()
                encoder.encodeRootObject(author)
                self.author = encoder.makeData()
            } else {
                self.author = nil
            }
        }

        func entry(peer: Peer) -> MessageHistoryEntry {
            let author = self.author.flatMap { PostboxDecoder(buffer: MemoryBuffer(data: $0)).decodeRootObject() as? Peer } ?? peer
            var peers = SimpleDictionary<PeerId, Peer>([peer.id: peer])
            peers[author.id] = author
            let message = Message(
                stableId: UInt32(bitPattern: self.stableId), stableVersion: UInt32(bitPattern: self.version), id: self.index.id,
                globallyUniqueId: nil, groupingKey: nil, groupInfo: nil, threadId: self.threadId,
                timestamp: self.index.timestamp, flags: [.Incoming], tags: [], globalTags: [],
                localTags: [.removedCopy], customTags: [], forwardInfo: nil, author: author,
                text: self.text, attributes: [TextEntitiesMessageAttribute(entities: self.entities)],
                media: [], peers: peers, associatedMessages: SimpleDictionary<MessageId, Message>(),
                associatedMessageIds: [], associatedMedia: [:], associatedThreadInfo: nil, associatedStories: [:]
            )
            return MessageHistoryEntry(message: message, isRead: true, location: nil, monthLocation: nil, attributes: MutableMessageHistoryEntryAttributes(authorIsContact: false))
        }
    }

    static let settingsId = ItemCacheEntryId(collectionId: Namespaces.CachedItemCollection.removedMessages, key: ValueBoxKey("removedMessages.index"))

    public static func entryId(_ peerId: PeerId) -> ItemCacheEntryId {
        let key = ValueBoxKey(length: 8)
        key.setInt64(0, value: peerId.toInt64())
        return ItemCacheEntryId(collectionId: Namespaces.CachedItemCollection.removedMessages, key: key)
    }

    static func setEnabled(_ enabled: Bool, transaction: Transaction) {
        let current = transaction.retrieveItemCacheEntry(id: settingsId)?.get(Index.self)
        if enabled {
            if current == nil, let value = CodableEntry(Index()) {
                transaction.putItemCacheEntry(id: settingsId, entry: value)
            }
        } else {
            // Removing individual keys also invalidates open history views.
            for peerId in current?.peers ?? [] {
                transaction.removeItemCacheEntry(id: entryId(peerId))
            }
            transaction.removeItemCacheEntry(id: settingsId)
        }
    }

    static func capture(_ ids: [MessageId], transaction: Transaction) {
        guard !ids.isEmpty, var index = transaction.retrieveItemCacheEntry(id: settingsId)?.get(Index.self) else { return }
        let previous = index.peers
        for (peerId, group) in Dictionary(grouping: ids, by: { $0.peerId }) {
            guard peerId.namespace == Namespaces.Peer.CloudUser || peerId.namespace == Namespaces.Peer.CloudGroup || peerId.namespace == Namespaces.Peer.CloudChannel,
                  let peer = transaction.getPeer(peerId), !peer.isCopyProtectionEnabled,
                  (transaction.getPeerCachedData(peerId: peerId) as? CachedUserData)?.flags.contains(.copyProtectionEnabled) != true else { continue }
            let key = entryId(peerId)
            var bucket = transaction.retrieveItemCacheEntry(id: key)?.get(Bucket.self) ?? Bucket()
            var seen = Set(bucket.messages.map { $0.index.id })
            // A single update can remove thousands of messages. Stop loading bodies
            // as soon as the newest eligible messages fill the bucket.
            var additions: [Snapshot] = []
            for id in group.sorted(by: { $0.id > $1.id }) where id.namespace == Namespaces.Message.Cloud && seen.insert(id).inserted {
                if let message = transaction.getMessage(id), let snapshot = Snapshot(message) {
                    additions.append(snapshot)
                    if additions.count == messageLimit { break }
                }
            }
            guard !additions.isEmpty else { continue }
            bucket.messages = Array(bucket.messages.suffix(messageLimit - additions.count))
            bucket.messages.append(contentsOf: additions.reversed())
            guard let value = CodableEntry(bucket) else { continue }
            transaction.putItemCacheEntry(id: key, entry: value)
            index.peers.removeAll { $0 == peerId }
            index.peers.append(peerId)
            if index.peers.count > chatLimit {
                transaction.removeItemCacheEntry(id: entryId(index.peers.removeFirst()))
            }
        }
        if index.peers != previous, let value = CodableEntry(index) {
            transaction.putItemCacheEntry(id: settingsId, entry: value)
        }
    }

    static func remove(transaction: Transaction, peerId: PeerId, matching: (Snapshot) -> Bool) {
        let key = entryId(peerId)
        guard var bucket = transaction.retrieveItemCacheEntry(id: key)?.get(Bucket.self) else { return }
        let count = bucket.messages.count
        bucket.messages.removeAll(where: matching)
        guard bucket.messages.count != count else { return }
        if bucket.messages.isEmpty {
            transaction.removeItemCacheEntry(id: key)
        } else if let value = CodableEntry(bucket) {
            transaction.putItemCacheEntry(id: key, entry: value)
        }
    }

    public static func mergedEntries(view: MessageHistoryView, peer: Peer, threadId: Int64?) -> [MessageHistoryEntry] {
        guard !view.isLoading else { return view.entries }
        let key = entryId(peer.id)
        for data in view.additionalData {
            guard case let .cacheEntry(id, entry) = data, id == key, let bucket = entry?.get(Bucket.self) else { continue }
            let liveIds = Set(view.entries.map { $0.message.id })
            let lower = view.earlierId != nil || view.holeEarlier ? view.entries.first?.index : nil
            let upper = view.laterId != nil || view.holeLater ? view.entries.last?.index : nil
            var entries = view.entries
            for snapshot in bucket.messages {
                guard snapshot.index.id.peerId == peer.id, !liveIds.contains(snapshot.index.id),
                      threadId == nil || threadId == snapshot.threadId else { continue }
                if let lower, snapshot.index < lower { continue }
                if let upper, upper < snapshot.index { continue }
                entries.append(snapshot.entry(peer: peer))
            }
            if entries.count != view.entries.count {
                entries.sort { $0.index < $1.index }
            }
            return entries
        }
        return view.entries
    }
}
