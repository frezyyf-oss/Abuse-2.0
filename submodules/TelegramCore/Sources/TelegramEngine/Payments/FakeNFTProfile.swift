import Foundation

public enum FakeNFTProfileStore {
    public static let didChangeNotification = Notification.Name("FakeNFTProfileStoreDidChange")

    private struct Entry: Decodable {
        let slug: String
        let giftId: Int64
        let title: String
        let number: Int32
        let syncedAt: Date?
        let original: [StarGift.UniqueGift.Attribute]
        let overrides: [StarGift.UniqueGift.Attribute]?
        let hidden: Bool?
    }

    private static func fileURL(account: Account) -> URL {
        return URL(fileURLWithPath: account.basePath).appendingPathComponent("fake-nft-v1.json")
    }

    public static func hasVisibleGifts(account: Account) -> Bool {
        return !self.gifts(account: account).isEmpty
    }

    static func gifts(account: Account) -> [ProfileGiftsContext.State.StarGift] {
        let url = self.fileURL(account: account)
        guard let data = try? Data(contentsOf: url) else {
            return []
        }
        guard let entries = try? JSONDecoder().decode([Entry].self, from: data) else {
            return []
        }
        var seen = Set<String>()
        var result: [ProfileGiftsContext.State.StarGift] = []
        for entry in entries {
            guard entry.hidden != true else {
                continue
            }
            let slugKey = entry.slug.lowercased()
            guard seen.insert(slugKey).inserted else {
                continue
            }
            var attributes = entry.original
            if let overrides = entry.overrides {
                for override in overrides {
                    attributes.removeAll { $0.attributeType == override.attributeType }
                    attributes.append(override)
                }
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
            let timestamp: Int32
            if let syncedAt = entry.syncedAt {
                timestamp = Int32(max(0.0, min(Double(Int32.max), syncedAt.timeIntervalSince1970)))
            } else {
                timestamp = 0
            }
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
