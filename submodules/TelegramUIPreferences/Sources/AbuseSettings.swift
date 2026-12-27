import Foundation

public enum AbuseMessageLanguage: String, Codable, Equatable {
    case russian = "ru"
    case english = "en"
}

public struct AbuseSettings: Codable, Equatable {
    public var epicGiftDiamondEnabled: Bool
    public var epicGiftFakeMessagesEnabled: Bool
    public var epicGiftFakeMessagesCount: Int
    public var epicGiftReplaceRealWithdrawals: Bool
    public var epicGiftFakeVipClaimEnabled: Bool
    public var epicGiftMessageLanguage: AbuseMessageLanguage

    private enum CodingKeys: String, CodingKey {
        case epicGiftDiamondEnabled
        case epicGiftFakeMessagesEnabled
        case epicGiftFakeMessagesCount
        case epicGiftReplaceRealWithdrawals
        case epicGiftFakeVipClaimEnabled
        case epicGiftMessageLanguage
    }

    public init(
        epicGiftDiamondEnabled: Bool,
        epicGiftFakeMessagesEnabled: Bool,
        epicGiftFakeMessagesCount: Int,
        epicGiftReplaceRealWithdrawals: Bool,
        epicGiftFakeVipClaimEnabled: Bool,
        epicGiftMessageLanguage: AbuseMessageLanguage
    ) {
        self.epicGiftDiamondEnabled = epicGiftDiamondEnabled
        self.epicGiftFakeMessagesEnabled = epicGiftFakeMessagesEnabled
        self.epicGiftFakeMessagesCount = epicGiftFakeMessagesCount
        self.epicGiftReplaceRealWithdrawals = epicGiftReplaceRealWithdrawals
        self.epicGiftFakeVipClaimEnabled = epicGiftFakeVipClaimEnabled
        self.epicGiftMessageLanguage = epicGiftMessageLanguage
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.epicGiftDiamondEnabled = try container.decodeIfPresent(Bool.self, forKey: .epicGiftDiamondEnabled) ?? AbuseSettings.defaults.epicGiftDiamondEnabled
        self.epicGiftFakeMessagesEnabled = try container.decodeIfPresent(Bool.self, forKey: .epicGiftFakeMessagesEnabled) ?? AbuseSettings.defaults.epicGiftFakeMessagesEnabled
        self.epicGiftFakeMessagesCount = try container.decodeIfPresent(Int.self, forKey: .epicGiftFakeMessagesCount) ?? AbuseSettings.defaults.epicGiftFakeMessagesCount
        self.epicGiftReplaceRealWithdrawals = try container.decodeIfPresent(Bool.self, forKey: .epicGiftReplaceRealWithdrawals) ?? AbuseSettings.defaults.epicGiftReplaceRealWithdrawals
        self.epicGiftFakeVipClaimEnabled = try container.decodeIfPresent(Bool.self, forKey: .epicGiftFakeVipClaimEnabled) ?? AbuseSettings.defaults.epicGiftFakeVipClaimEnabled
        self.epicGiftMessageLanguage = try container.decodeIfPresent(AbuseMessageLanguage.self, forKey: .epicGiftMessageLanguage) ?? AbuseSettings.defaults.epicGiftMessageLanguage
    }

    public static let defaults = AbuseSettings(
        epicGiftDiamondEnabled: true,
        epicGiftFakeMessagesEnabled: true,
        epicGiftFakeMessagesCount: 3,
        epicGiftReplaceRealWithdrawals: true,
        epicGiftFakeVipClaimEnabled: true,
        epicGiftMessageLanguage: .russian
    )
}

public struct AbuseEpicGiftDiamondStatus: Codable, Equatable {
    public var turnover: Double
    public var balance: Double
    public var playBonus: Double

    public init(turnover: Double, balance: Double, playBonus: Double) {
        self.turnover = turnover
        self.balance = balance
        self.playBonus = playBonus
    }
}

public struct AbuseEpicGiftFakeMessage: Codable, Equatable {
    public var gift: String
    public var number: String
    public var minutesAgo: Int

    public init(gift: String, number: String, minutesAgo: Int) {
        self.gift = gift
        self.number = number
        self.minutesAgo = minutesAgo
    }
}

public final class AbuseSettingsStore: @unchecked Sendable {
    public static let shared = AbuseSettingsStore()
    public static let didChangeNotification = Notification.Name("AbuseSettingsStoreDidChange")

    private static let settingsKey = "abuse.eahat.settings.v1"
    private static let diamondKey = "abuse.eahat.epicGift.diamond.v1"
    private static let fakeMessagesKey = "abuse.eahat.epicGift.fakeMessages.v2"
    private static let mappingKey = "abuse.eahat.epicGift.withdrawalMapping.v2"
    private static let withdrawalPattern = try! NSRegularExpression(
        pattern: "^🎉 (.+?) #(\\d+) (?:успешно выведен|has been withdrawn)"
    )
    private static let giftCatalog = [
        "Plush Pepe", "Heart Locket", "Resistance Dog", "Precious Peach",
        "Scared Cat", "Heroic Helmet", "Durov’s Glasses", "Loot Bag",
        "Westside Sign", "Nail Bracelet", "Astral Shard", "Mighty Arm",
        "Hoarse Horse", "Low Rider", "Perfume Bottle", "Ion Gem",
        "Mini Oscar", "Artisan Brick", "Swiss Watch", "Gem Signet",
        "Magic Potion", "Voodoo Doll", "Kissed Frog", "Sharp Tongue",
        "Vintage Cigar", "Bonded Ring", "Neko Helmet", "Diamond Ring",
        "Genie Lamp", "Signet Ring", "Toy Bear", "Electric Skull",
        "Eternal Rose", "Rare Bird", "Khabib’s Papakha", "Sky Stilettos",
        "Bling Binky", "Cupid Charm", "UFC Strike", "Trapped Heart",
        "Sleigh Bell", "Love Potion", "Snoop Cigar", "Ionic Dryer",
        "Valentine Box", "Crystal Ball", "Record Player", "Skull Flower",
        "Flying Broom", "Love Candle", "Mad Pumpkin", "Lucky Locket",
        "Top Hat", "Sakura Flower", "Hanging Star", "Berry Box",
        "Bunny Muffin", "Jelly Bunny", "Joyful Bundle", "Myth Mask",
        "Evil Eye", "Jingle Bells", "Snow Globe", "Fine Pen",
        "Jolly Chimp", "Santa Hat", "Snow Mittens", "Light Sword",
        "Eternal Candle", "Moon Pendant", "Lush Bouquet", "Spy Agaric",
        "Input Key", "Surge Board", "Holiday Drink", "Snoop Dogg",
        "Bow Tie", "Faith Amulet", "Ginger Cookie", "Liberty Figure",
        "Spring Basket", "Swag Bag", "Witch Hat", "Restless Jar",
        "Cookie Heart", "Winter Wreath", "Pretty Posy", "Party Sparkler",
        "Hex Pot", "Clover Pin", "Mousse Cake", "Desk Calendar",
        "Timeless Book", "Stellar Rocket", "Star Notepad", "Homemade Cake",
        "Spiced Wine", "Money Pot", "Pet Snake", "Victory Medal",
        "Fresh Socks", "Tama Gadget", "Candy Cane", "Mood Pack",
        "Happy Brownie", "Jack-in-the-Box", "B-Day Candle", "Xmas Stocking",
        "Hypno Lollipop", "Ice Cream", "Whip Cupcake", "Pool Float",
        "Big Year", "Mirage Lamp", "Vice Cream", "Instant Ramen",
        "Chill Flame", "Easter Egg", "Lol Pop", "Snake Box",
        "Lunar Snake", "Jester Hat"
    ]

    private let lock = NSLock()
    private let defaults = UserDefaults.standard

    private init() {
    }

    public var settings: AbuseSettings {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.readSettingsLocked()
    }

    public func updateSettings(_ f: (inout AbuseSettings) -> Void) {
        var changed = false
        self.lock.lock()
        var settings = self.readSettingsLocked()
        let previous = settings
        f(&settings)
        settings.epicGiftFakeMessagesCount = min(max(settings.epicGiftFakeMessagesCount, 0), 20)
        if settings != previous {
            self.writeSettingsLocked(settings)
            if !previous.epicGiftDiamondEnabled && settings.epicGiftDiamondEnabled {
                _ = self.makeDiamondLocked()
            }
            if (!previous.epicGiftFakeMessagesEnabled && settings.epicGiftFakeMessagesEnabled) || previous.epicGiftFakeMessagesCount != settings.epicGiftFakeMessagesCount {
                _ = self.makeFakeMessagesLocked(count: settings.epicGiftFakeMessagesCount)
            }
            if !previous.epicGiftReplaceRealWithdrawals && settings.epicGiftReplaceRealWithdrawals {
                self.saveMappingLocked([:])
            }
            changed = true
        }
        self.lock.unlock()
        if changed {
            NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
        }
    }

    public var diamondStatus: AbuseEpicGiftDiamondStatus {
        self.lock.lock()
        defer { self.lock.unlock() }
        if let data = self.defaults.data(forKey: Self.diamondKey),
           let status = try? JSONDecoder().decode(AbuseEpicGiftDiamondStatus.self, from: data)
        {
            return status
        }
        return self.makeDiamondLocked()
    }

    public func fakeMessages() -> [AbuseEpicGiftFakeMessage] {
        self.lock.lock()
        defer { self.lock.unlock() }
        let count = self.readSettingsLocked().epicGiftFakeMessagesCount
        if let data = self.defaults.data(forKey: Self.fakeMessagesKey),
           let messages = try? JSONDecoder().decode([AbuseEpicGiftFakeMessage].self, from: data),
           messages.count == count
        {
            return messages
        }
        return self.makeFakeMessagesLocked(count: count)
    }

    public func rollAll() {
        self.lock.lock()
        _ = self.makeDiamondLocked()
        let settings = self.readSettingsLocked()
        _ = self.makeFakeMessagesLocked(count: settings.epicGiftFakeMessagesCount)
        self.saveMappingLocked([:])
        self.lock.unlock()
        NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
    }

    public func patchedText(_ text: String) -> String {
        return self.patchedTextAndURL(text).text
    }

    public func patchedTextAndURL(_ text: String) -> (text: String, url: String?, linkText: String?) {
        guard text.hasPrefix("🎉 "), text.contains("успешно выведен") || text.contains("has been withdrawn") else {
            return (text, nil, nil)
        }
        self.lock.lock()
        defer { self.lock.unlock() }
        let settings = self.readSettingsLocked()
        guard settings.epicGiftReplaceRealWithdrawals else {
            return (text, nil, nil)
        }
        let source = text as NSString
        guard let match = Self.withdrawalPattern.firstMatch(in: text, range: NSRange(location: 0, length: source.length)) else {
            return (text, nil, nil)
        }
        let giftRange = match.range(at: 1)
        let numberRange = match.range(at: 2)
        let originalGift = source.substring(with: giftRange)
        let originalNumber = source.substring(with: numberRange)
        let key = "\(originalGift) #\(originalNumber)"
        var mapping = self.loadMappingLocked()
        let replacement: String
        if let existing = mapping[key] {
            replacement = existing
        } else {
            guard let rolled = Self.makeReplacement(gift: originalGift, number: originalNumber, used: Set(mapping.values)) else {
                return (text, nil, nil)
            }
            mapping[key] = rolled
            self.saveMappingLocked(mapping)
            replacement = rolled
        }
        let parts = replacement.components(separatedBy: " #")
        let url: String?
        if parts.count == 2 {
            url = Self.nftURL(gift: parts[0], number: parts[1])
        } else {
            url = nil
        }
        let replacedText: String
        if settings.epicGiftMessageLanguage == .english {
            replacedText = "🎉 \(replacement) has been withdrawn.\n\nNow the gift is available in your profile. ✨"
        } else {
            replacedText = "🎉 \(replacement) успешно выведен.\n\nТеперь подарок доступен в твоём профиле. ✨"
        }
        return (replacedText, url, replacement)
    }

    public static func nftURL(gift: String, number: String) -> String {
        let slug = gift
            .replacingOccurrences(of: "’", with: "")
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: " ", with: "")
        return "https://t.me/nft/\(slug)-\(number)"
    }

    private func readSettingsLocked() -> AbuseSettings {
        if let data = self.defaults.data(forKey: Self.settingsKey),
           let settings = try? JSONDecoder().decode(AbuseSettings.self, from: data)
        {
            return settings
        }
        return .defaults
    }

    private func writeSettingsLocked(_ settings: AbuseSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            self.defaults.set(data, forKey: Self.settingsKey)
        }
    }

    private func makeDiamondLocked() -> AbuseEpicGiftDiamondStatus {
        let previous = self.loadDiamondLocked()?.turnover
        var turnover = Self.random(in: 250_100.0...900_000.0, decimals: 1)
        for _ in 0..<3 {
            if let previous, abs(turnover - previous) <= 1.0 {
                turnover = Self.random(in: 250_100.0...900_000.0, decimals: 1)
            } else {
                break
            }
        }
        let status = AbuseEpicGiftDiamondStatus(
            turnover: turnover,
            balance: Self.random(in: 0.05...25.0, decimals: 3),
            playBonus: Self.random(in: 0.05...3.0, decimals: 2)
        )
        if let data = try? JSONEncoder().encode(status) {
            self.defaults.set(data, forKey: Self.diamondKey)
        }
        return status
    }

    private func loadDiamondLocked() -> AbuseEpicGiftDiamondStatus? {
        guard let data = self.defaults.data(forKey: Self.diamondKey) else {
            return nil
        }
        return try? JSONDecoder().decode(AbuseEpicGiftDiamondStatus.self, from: data)
    }

    private func makeFakeMessagesLocked(count: Int) -> [AbuseEpicGiftFakeMessage] {
        var rng = SystemRandomNumberGenerator()
        if count <= 0 {
            self.saveFakeMessagesLocked([])
            return []
        }
        let gifts = Self.giftCatalog.shuffled(using: &rng)
        var ago = Int.random(in: 20...30, using: &rng)
        var newestFirst: [AbuseEpicGiftFakeMessage] = []
        newestFirst.reserveCapacity(count)
        for index in 0..<count {
            newestFirst.append(AbuseEpicGiftFakeMessage(
                gift: gifts[index % gifts.count],
                number: String(Int.random(in: 1000...9999, using: &rng)),
                minutesAgo: ago
            ))
            ago += Int.random(in: 5...9, using: &rng)
        }
        let messages = Array(newestFirst.reversed())
        self.saveFakeMessagesLocked(messages)
        return messages
    }

    private func saveFakeMessagesLocked(_ messages: [AbuseEpicGiftFakeMessage]) {
        if let data = try? JSONEncoder().encode(messages) {
            self.defaults.set(data, forKey: Self.fakeMessagesKey)
        }
    }

    private func loadMappingLocked() -> [String: String] {
        guard let data = self.defaults.data(forKey: Self.mappingKey),
              let mapping = try? JSONDecoder().decode([String: String].self, from: data)
        else {
            return [:]
        }
        return mapping
    }

    private func saveMappingLocked(_ mapping: [String: String]) {
        if let data = try? JSONEncoder().encode(mapping) {
            self.defaults.set(data, forKey: Self.mappingKey)
        }
    }

    private static func makeReplacement(gift: String, number: String, used: Set<String>) -> String? {
        let original = "\(gift) #\(number)"
        let candidates = Self.giftCatalog.filter { $0 != gift }
        for _ in 0..<40 {
            let newGift = candidates.isEmpty ? gift : candidates.randomElement()!
            let candidate = "\(newGift) #\(Self.randomNumber(digits: number.count))"
            if candidate != original, !used.contains(candidate) {
                return candidate
            }
        }
        for _ in 0..<40 {
            let candidate = "\(gift) #\(Self.randomNumber(digits: number.count))"
            if candidate != original, !used.contains(candidate) {
                return candidate
            }
        }
        return nil
    }

    private static func randomNumber(digits: Int) -> String {
        guard digits > 0 else {
            return ""
        }
        var result = ""
        result.reserveCapacity(digits)
        for index in 0..<digits {
            let low = index == 0 && digits > 1 ? 1 : 0
            result.append(String(Int.random(in: low...9)))
        }
        return result
    }

    private static func random(in range: ClosedRange<Double>, decimals: Int) -> Double {
        let factor = pow(10.0, Double(decimals))
        return (Double.random(in: range) * factor).rounded() / factor
    }
}
