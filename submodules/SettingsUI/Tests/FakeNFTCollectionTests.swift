import Foundation
import XCTest
import TelegramCore
@testable import SettingsUI

final class FakeNFTCollectionTests: XCTestCase {
    func testGiftLinksAndNumbers() {
        XCTAssertEqual(FakeNFTSlug.parse(" Plush Pepe ", number: "0042"), "PlushPepe-42")
        XCTAssertEqual(FakeNFTSlug.parse("Durov’s Cap", number: "7"), "DurovsCap-7")
        XCTAssertEqual(FakeNFTSlug.parse("Jack-in-the-Box", number: "2"), "JackintheBox-2")
        XCTAssertEqual(FakeNFTSlug.parse("https://t.me/nft/PlushPepe-42?ref=123", number: "9"), "PlushPepe-42")
        XCTAssertEqual(FakeNFTSlug.parse("t.me/nft/PlushPepe-42/", number: ""), "PlushPepe-42")
        XCTAssertEqual(FakeNFTSlug.parse("PlushPepe-42", number: ""), "PlushPepe-42")
        for invalid in ["", "0", "-1", "2147483648", "one", "2.5"] {
            XCTAssertNil(FakeNFTSlug.parse("Plush Pepe", number: invalid))
        }
        for invalid in ["https://t.me.example.org/nft/Cap-2", "https://t.me/foo/Cap-2", "t.me/nft/Cap", "t.me/nft/Cap-2/3", "Cap--5"] {
            XCTAssertNil(FakeNFTSlug.parse(invalid, number: "3"))
        }
    }

    private func backdrop(_ name: String) -> FakeNFTAttribute {
        return .backdrop(name: name, id: 1, innerColor: 1, outerColor: 2, patternColor: 3, textColor: 4, rarity: .rare)
    }

    private func gift(_ name: String, number: Int32 = 42) -> StarGift.UniqueGift {
        return StarGift.UniqueGift(
            id: Int64(number), giftId: 10, title: "Test", number: number, slug: "Test-\(number)", owner: nil,
            attributes: [self.backdrop(name), .originalInfo(senderPeerId: nil, recipientPeerId: EnginePeer.Id(42),
                date: 1, text: "private message", entities: nil)],
            availability: .init(issued: 50, total: 100), giftAddress: nil, resellAmounts: nil,
            resellForTonOnly: false, releasedBy: nil, valueAmount: nil, valueCurrency: nil,
            valueUsdAmount: nil, flags: [], themePeerId: nil, peerColor: nil, hostPeerId: nil,
            minOfferStars: nil, minOfferNanotons: nil, craftChancePermille: nil
        )
    }

    func testCatalogKeepsUntitledSoldOutCollectionsAndDistinctNumbersAcrossPages() {
        let file = TelegramMediaFile(fileId: .init(namespace: 0, id: 1), partialReference: nil,
            resource: EmptyMediaResource(), previewRepresentations: [], videoThumbnails: [],
            immediateThumbnailData: nil, mimeType: "application/x-tgsticker", size: nil,
            attributes: [], alternativeRepresentations: [])
        let base = StarGift.Gift(id: 10, title: nil, file: file, price: 1, convertStars: 0,
            availability: nil, soldOut: .init(firstSale: 1, lastSale: 2), flags: [], upgradeStars: nil,
            releasedBy: nil, perUserLimit: nil, lockedUntilDate: nil, auctionSlug: nil,
            auctionGiftsPerRound: nil, auctionStartDate: nil, upgradeVariantsCount: nil, background: nil)
        let first = self.gift("Gold")
        let second = self.gift("Silver", number: 43)
        let rows = FakeNFTCatalogEntry.entries([.generic(base), .unique(first), .unique(first), .unique(second)])
        XCTAssertEqual(rows.map { $0.id }, ["collection-10", "test-42", "test-43"])
        XCTAssertEqual(rows.first?.title, "#10")
    }

    func testRefreshKeepsCustomizationAndHiddenStateUntilReset() {
        var item = FakeNFTPreview(gift: self.gift("Gold"), previous: nil)
        item.hidden = true
        item.select(self.backdrop("Rose"))
        item.select(self.backdrop("Mint"))
        var refreshed = FakeNFTPreview(gift: self.gift("Silver"), previous: item)
        XCTAssertTrue(refreshed.hidden)
        XCTAssertEqual(refreshed.overrides.count, 1)
        XCTAssertEqual(refreshed.value(.backdrop)?.previewName, "Mint")
        refreshed.overrides.removeAll()
        XCTAssertEqual(refreshed.value(.backdrop)?.previewName, "Silver")
        refreshed.select(self.backdrop("Silver"))
        XCTAssertTrue(refreshed.overrides.isEmpty)
    }

    func testLocalFileRoundTripOmitsOriginalMessage() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let collection = FakeNFTCollection(url: url)
        XCTAssertTrue(try collection.read().isEmpty)
        var item = FakeNFTPreview(gift: self.gift("Gold"), previous: nil)
        item.hidden = true
        item.select(self.backdrop("Rose"))
        try collection.write([item])
        let saved = try XCTUnwrap(collection.read().first)
        XCTAssertEqual(saved.id, "test-42")
        XCTAssertTrue(saved.hidden)
        XCTAssertEqual(saved.value(.backdrop)?.previewName, "Rose")
        XCTAssertNil(saved.value(.originalInfo))
        XCTAssertFalse(try String(contentsOf: url, encoding: .utf8).contains("private message"))
        try collection.write([])
        XCTAssertTrue(try collection.read().isEmpty)
    }
}
