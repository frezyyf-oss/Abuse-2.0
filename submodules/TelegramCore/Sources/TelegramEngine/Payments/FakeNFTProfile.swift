import Foundation

public typealias FakeNFTAttribute = StarGift.UniqueGift.Attribute

public extension StarGift.UniqueGift.Attribute {
    var previewName: String {
        switch self {
        case let .model(name, _, _, _), let .pattern(name, _, _), let .backdrop(name, _, _, _, _, _, _):
            return name
        case .originalInfo:
            return ""
        }
    }
}

public struct FakeNFTPreview: Codable, Identifiable {
    public let slug: String
    public let giftId: Int64
    public let title: String
    public let number: Int32
    public let syncedAt: Date
    public let original: [FakeNFTAttribute]
    public var overrides: [FakeNFTAttribute] = []
    public var hidden = false

    public var id: String { self.slug.lowercased() }

    public init(gift: StarGift.UniqueGift, previous: FakeNFTPreview?) {
        self.slug = gift.slug
        self.giftId = gift.giftId
        self.title = gift.title
        self.number = gift.number
        self.syncedAt = Date()
        self.original = gift.attributes.filter { $0.attributeType != .originalInfo }
        if let previous, previous.id == self.id, previous.giftId == self.giftId {
            self.hidden = previous.hidden
            self.overrides = previous.overrides.filter { value in
                !self.original.contains { $0.attributeType == value.attributeType && $0.previewName == value.previewName }
            }
        }
    }

    public func value(_ type: FakeNFTAttribute.AttributeType) -> FakeNFTAttribute? {
        return self.overrides.first { $0.attributeType == type } ?? self.original.first { $0.attributeType == type }
    }

    public mutating func select(_ value: FakeNFTAttribute) {
        let type = value.attributeType
        guard type != .originalInfo else { return }
        self.overrides.removeAll { $0.attributeType == type }
        if !self.original.contains(where: { $0.attributeType == type && $0.previewName == value.previewName }) {
            self.overrides.append(value)
        }
    }
}

public enum FakeNFTProfileStore {
    public static let didChangeNotification = Notification.Name("FakeNFTProfileStoreDidChange")

    private static func fileURL(account: Account) -> URL {
        return URL(fileURLWithPath: account.basePath).appendingPathComponent("fake-nft-v1.json")
    }

    public static func hasVisibleGifts(account: Account) -> Bool {
        return !self.gifts(account: account).isEmpty
    }

    public static func gifts(account: Account) -> [ProfileGiftsContext.State.StarGift] {
        let url = self.fileURL(account: account)
        guard let data = try? Data(contentsOf: url) else {
            return []
        }
        guard let entries = try? JSONDecoder().decode([FakeNFTPreview].self, from: data) else {
            return []
        }
        var seen = Set<String>()
        var result: [ProfileGiftsContext.State.StarGift] = []
        for entry in entries {
            guard !entry.hidden else {
                continue
            }
            let slugKey = entry.slug.lowercased()
            guard seen.insert(slugKey).inserted else {
                continue
            }
            var attributes = entry.original
            for override in entry.overrides {
                attributes.removeAll { $0.attributeType == override.attributeType }
                attributes.append(override)
            }
            let uniqueGift = StarGift.UniqueGift(
                id: self.stableId(slug: entry.slug, number: entry.number),
                giftId: entry.giftId,
                title: entry.title,
                number: entry.number,
                slug: entry.slug,
                owner: .peerId(account.peerId),
                attributes: attributes,
                availability: StarGift.UniqueGift.Availability(issued: 0, total: 0),
                giftAddress: nil,
                resellAmounts: nil,
                resellForTonOnly: false,
                releasedBy: nil,
                valueAmount: nil,
                valueCurrency: nil,
                valueUsdAmount: nil,
                flags: [],
                themePeerId: nil,
                peerColor: nil,
                hostPeerId: nil,
                minOfferStars: nil,
                minOfferNanotons: nil,
                feeBps: nil,
                craftChancePermille: nil
            )
            let timestamp = Int32(max(0.0, min(Double(Int32.max), entry.syncedAt.timeIntervalSince1970)))
            result.append(ProfileGiftsContext.State.StarGift(
                gift: .unique(uniqueGift),
                reference: .slug(slug: entry.slug),
                fromPeer: nil,
                date: timestamp,
                text: nil,
                entities: nil,
                nameHidden: false,
                savedToProfile: true,
                pinnedToTop: true,
                convertStars: nil,
                canUpgrade: false,
                canExportDate: nil,
                upgradeStars: nil,
                transferStars: nil,
                canTransferDate: nil,
                canResaleDate: nil,
                collectionIds: nil,
                prepaidUpgradeHash: nil,
                upgradeSeparate: false,
                dropOriginalDetailsStars: nil,
                number: entry.number,
                isRefunded: false,
                canCraftAt: nil
            ))
        }
        return result
    }

    private static func stableId(slug: String, number: Int32) -> Int64 {
        var hash: UInt64 = 1469598103934665603
        for byte in "\(slug.lowercased())#\(number)".utf8 {
            hash = (hash ^ UInt64(byte)) &* 1099511628211
        }
        return Int64(4_000_000_000_000_000_000 + Int64(hash % 1_000_000_000_000_000))
    }
}
