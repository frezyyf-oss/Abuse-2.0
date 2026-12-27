import XCTest
import SwiftSignalKit
import Postbox
import TelegramApi
@testable import TelegramCore

final class RemovedMessageHistoryTests: StateSyncTestCase {
    private func setEnabled(_ enabled: Bool) {
        self.fixture.transaction { transaction -> Void in
            RemovedMessageHistory.setEnabled(enabled, transaction: transaction)
        }
    }

    private func history(_ peerId: PeerId) -> Signal<[Message], NoError> {
        return self.fixture.postbox.aroundMessageHistoryViewForLocation(
            .peer(peerId: peerId, threadId: nil), anchor: .upperBound,
            ignoreMessagesInTimestampRange: nil, ignoreMessageIds: [], count: 40,
            fixedCombinedReadStates: nil, topTaggedMessageIdNamespaces: [], tag: nil,
            appendMessagesFromTheSameGroup: false, namespaces: .all, orderStatistics: [],
            additionalData: [.peer(peerId), .cacheEntry(RemovedMessageHistory.entryId(peerId))]
        )
        |> map { view, _, _ -> [Message] in
            for case let .peer(_, peer?) in view.additionalData {
                return RemovedMessageHistory.mergedEntries(view: view, peer: peer, threadId: nil).map { $0.message }
            }
            return []
        }
    }

    func testPushKeepsOneCopyInOpenChatAndDisablingErasesIt() throws {
        let user = self.seedUserChat(200)
        let id = self.messageId(user, 10)
        self.fixture.storeMessage(peerId: user, id: 10, timestamp: self.baseDate, authorId: user, text: "hello")
        self.fixture.removeAllHoles(peerId: user)
        self.setEnabled(true)
        self.launchIdle()
        let history = self.fixture.observe(self.history(user))
        let original = try XCTUnwrap(history.wait { $0.last?.count == 1 }.last?.first)
        XCTAssertFalse(original.localTags.contains(.removedCopy))
        self.server.push(StateSyncApi.updates([
            .updateDeleteMessages(.init(messages: [10], pts: 101, ptsCount: 1))
        ], date: self.baseDate + 2, seq: 0))
        self.drainOperationQueue()
        XCTAssertNil(self.fixture.message(id))
        let result = history.wait { $0.last?.first?.localTags.contains(.removedCopy) == true }
        let copy = try XCTUnwrap(result.last?.first)
        XCTAssertEqual(result.last?.count, 1)
        XCTAssertEqual(copy.index, original.index)
        XCTAssertEqual(copy.stableId, original.stableId)
        XCTAssertNotEqual(copy.stableVersion, original.stableVersion)
        XCTAssertEqual(copy.text, "hello")
        XCTAssertEqual(copy.author?.id, user)
        self.setEnabled(false)
        history.wait { $0.last?.isEmpty == true }
        self.setEnabled(true)
        XCTAssertEqual(self.fixture.wait(self.history(user))?.count, 0)
    }

    func testChannelDeletionPreservesOrderAndAuthor() throws {
        let channel = self.seedChannel(304, pts: 50, storedMessageId: 9)
        let author = self.seedUserChat(200)
        self.fixture.storeMessage(peerId: channel, id: 10, timestamp: self.baseDate + 1, authorId: author, text: "middle")
        self.fixture.storeMessage(peerId: channel, id: 11, timestamp: self.baseDate + 2, authorId: nil, text: "last")
        self.fixture.removeAllHoles(peerId: channel)
        self.setEnabled(true)
        self.launchIdle()
        self.server.push(StateSyncApi.updates([
            StateSyncApi.updateDeleteChannelMessages(channelId: 304, messages: [10], pts: 51, ptsCount: 1)
        ], date: self.baseDate + 3, seq: 0))
        self.drainOperationQueue()
        XCTAssertNil(self.fixture.message(self.messageId(channel, 10)))
        let messages = try XCTUnwrap(self.fixture.wait(self.history(channel)))
        XCTAssertEqual(messages.map { $0.id.id }, [9, 10, 11])
        let removed = messages.filter { $0.localTags.contains(.removedCopy) }
        XCTAssertEqual(removed.count, 1)
        XCTAssertEqual(removed.first?.author?.id, author)
        XCTAssertEqual(removed.first?.text, "middle")
    }

    func testBulkDeleteKeepsNewestHundredWithoutDuplicates() {
        let user = self.seedUserChat(200)
        let messages = (Int32(1) ... 105).map { id in
            StoreMessage(id: self.messageId(user, id), customStableId: nil, globallyUniqueId: nil,
                groupingKey: nil, threadId: nil, timestamp: self.baseDate + id, flags: [.Incoming],
                tags: [], globalTags: [], localTags: [], forwardInfo: nil, authorId: user,
                text: "message \(id)", attributes: [], media: [])
        }
        let ids = (Int32(1) ... 105).reversed().map { self.messageId(user, $0) }
        let key = RemovedMessageHistory.entryId(user)
        self.fixture.transaction { transaction -> Void in
            let _ = transaction.addMessages(messages, location: .UpperHistoryBlock)
            RemovedMessageHistory.setEnabled(true, transaction: transaction)
            RemovedMessageHistory.capture([ids[0]] + ids, transaction: transaction)
            let bucket = transaction.retrieveItemCacheEntry(id: key)?.get(RemovedMessageHistory.Bucket.self)
            XCTAssertEqual(bucket?.messages.map { $0.index.id.id }, Array(Int32(6) ... 105))
        }
    }

    func testConfirmationRequiresOptInAndExcludesOutgoingAndTimedMessages() throws {
        let user = self.seedUserChat(200)
        let ids = (Int32(1) ... 3).map { self.messageId(user, $0) }
        for id in ids {
            self.fixture.storeMessage(peerId: user, id: id.id, timestamp: self.baseDate + id.id, authorId: user, text: "text", incoming: id.id != 2)
        }
        let message = try XCTUnwrap(self.fixture.message(ids[0]))
        XCTAssertNil(RemovedMessageHistory.Snapshot(message.withUpdatedFlags([.Incoming, .CopyProtected])))
        XCTAssertNil(RemovedMessageHistory.Snapshot(message.withUpdatedAttributes([AutoremoveTimeoutMessageAttribute(timeout: 60, countdownBeginTime: nil)])))
        XCTAssertNil(RemovedMessageHistory.Snapshot(message.withUpdatedAttributes([AutoclearTimeoutMessageAttribute(timeout: viewOnceTimeout, countdownBeginTime: nil)])))
        let mediaBox = self.fixture.postbox.mediaBox
        let key = RemovedMessageHistory.entryId(user)
        self.fixture.transaction { transaction -> Void in
            deleteStoredMessagesAsReceivedDeletion(transaction: transaction, mediaBox: mediaBox, ids: [ids[0]])
            XCTAssertNil(transaction.retrieveItemCacheEntry(id: key))
            RemovedMessageHistory.setEnabled(true, transaction: transaction)
            deleteStoredMessagesAsReceivedDeletion(transaction: transaction, mediaBox: mediaBox, ids: [ids[1], ids[2]])
            let bucket = transaction.retrieveItemCacheEntry(id: key)?.get(RemovedMessageHistory.Bucket.self)
            XCTAssertEqual(bucket?.messages.map { $0.index.id }, [ids[2]])
            _internal_clearHistory(transaction: transaction, mediaBox: mediaBox, peerId: user, threadId: nil, namespaces: .all)
            XCTAssertNil(transaction.retrieveItemCacheEntry(id: key))
        }
    }
}
