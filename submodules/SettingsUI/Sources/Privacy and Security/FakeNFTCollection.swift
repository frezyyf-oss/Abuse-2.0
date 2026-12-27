import Foundation
import TelegramCore

enum FakeNFTSlug {
    // Links and slugs carry their own number. Only the slug goes to Telegram.
    static func parse(_ input: String, number: String) -> String? {
        var title = input.trimmingCharacters(in: .whitespacesAndNewlines)
        var serial = number.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.contains("/") {
            let link = title.lowercased().hasPrefix("t.me/") ? "https://" + title : title
            guard let url = URLComponents(string: link), url.scheme?.lowercased() == "https",
                  url.host?.lowercased() == "t.me", url.user == nil, url.password == nil, url.port == nil else { return nil }
            let parts = url.path.split(separator: "/")
            guard parts.count == 2, parts[0] == "nft", parts[1].contains("-") else { return nil }
            title = String(parts[1])
        }
        if let separator = title.lastIndex(of: "-") {
            let suffix = title[title.index(after: separator)...]
            if suffix.allSatisfy({ $0.isNumber }) {
                serial = String(suffix)
                title = String(title[..<separator])
            } else if input.contains("/") {
                return nil
            }
        }
        guard !title.hasSuffix("-"), !title.hasPrefix("-") else { return nil }
        let name = title.filter { !" ’'.-".contains($0) }
        guard !name.isEmpty, name.count <= 100,
              name.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }),
              serial.allSatisfy({ $0.isASCII && $0.isNumber }), let value = Int32(serial), value > 0 else {
            return nil
        }
        return "\(name)-\(value)"
    }
}

typealias FakeNFTAttribute = StarGift.UniqueGift.Attribute

struct FakeNFTCatalogEntry: Identifiable {
    let gift: StarGift
    let id: String
    let title: String
    let file: TelegramMediaFile?

    init(_ gift: StarGift) {
        self.gift = gift
        switch gift {
        case let .generic(base):
            self.id = "collection-\(base.id)"
            self.title = gift.title.isEmpty ? "#\(base.id)" : gift.title
            self.file = base.file
        case let .unique(item):
            self.id = item.slug.lowercased()
            self.title = "\(item.title) #\(item.number)"
            self.file = item.attributes.compactMap { attribute -> TelegramMediaFile? in
                if case let .model(_, file, _, _) = attribute { return file }
                return nil
            }.first
        }
    }

    static func entries(_ gifts: [StarGift]) -> [FakeNFTCatalogEntry] {
        var seen = Set<String>()
        return gifts.map(FakeNFTCatalogEntry.init).filter { seen.insert($0.id).inserted }
    }
}

extension StarGift.UniqueGift.Attribute {
    var previewName: String {
        switch self {
        case let .model(name, _, _, _), let .pattern(name, _, _), let .backdrop(name, _, _, _, _, _, _):
            return name
        case .originalInfo:
            return ""
        }
    }
}

// Separate from ProfileGiftsContext. Retain the artwork and public identifiers only.
struct FakeNFTPreview: Codable, Identifiable {
    let slug: String
    let giftId: Int64
    let title: String
    let number: Int32
    let syncedAt: Date
    let original: [FakeNFTAttribute]
    var overrides: [FakeNFTAttribute] = []
    var hidden = false

    var id: String { self.slug.lowercased() }

    init(gift: StarGift.UniqueGift, previous: FakeNFTPreview?) {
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

    func value(_ type: FakeNFTAttribute.AttributeType) -> FakeNFTAttribute? {
        return self.overrides.first { $0.attributeType == type } ?? self.original.first { $0.attributeType == type }
    }

    mutating func select(_ value: FakeNFTAttribute) {
        let type = value.attributeType
        guard type != .originalInfo else { return }
        self.overrides.removeAll { $0.attributeType == type }
        if !self.original.contains(where: { $0.attributeType == type && $0.previewName == value.previewName }) {
            self.overrides.append(value)
        }
    }
}

struct FakeNFTCollection {
    let url: URL

    func read() throws -> [FakeNFTPreview] {
        guard FileManager.default.fileExists(atPath: self.url.path) else { return [] }
        return try JSONDecoder().decode([FakeNFTPreview].self, from: Data(contentsOf: self.url))
    }

    func write(_ items: [FakeNFTPreview]) throws {
        try JSONEncoder().encode(items).write(to: self.url, options: [.atomic, .completeFileProtection])
    }
}
