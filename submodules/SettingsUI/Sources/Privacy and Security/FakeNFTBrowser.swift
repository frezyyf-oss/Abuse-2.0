import Foundation
import SwiftUI
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext

struct FakeNFTGiftRow: View {
    let context: AccountContext
    let strings: PresentationStrings
    let entry: FakeNFTCatalogEntry

    var body: some View {
        HStack(spacing: 12) {
            if let file = self.entry.file {
                FakeNFTSticker(account: self.context, file: file)
                    .id(file.fileId.id).frame(width: 48, height: 48)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(self.entry.title).foregroundColor(.primary)
                switch self.entry.gift {
                case let .generic(gift):
                    if gift.soldOut != nil {
                        Text(self.strings.FakeNFT_SoldOut).font(.caption).foregroundColor(.secondary)
                    }
                case let .unique(gift):
                    if let model = gift.attributes.first(where: { $0.attributeType == .model }) {
                        Text(model.previewName).font(.caption).foregroundColor(.secondary)
                    }
                }
            }
        }
    }
}

private final class FakeNFTPages: ObservableObject {
    @Published private(set) var rows: [FakeNFTCatalogEntry] = []
    @Published private(set) var loading = true
    @Published private(set) var hasMore = false
    private(set) var styles: [FakeNFTAttribute] = []
    private let subscription = MetaDisposable()
    let next: () -> Void
    let refresh: () -> Void

    init(context: AccountContext, giftId: Int64?) {
        if let giftId {
            let listings = ResaleGiftsContext(account: context.account, giftId: giftId, forCrafting: false,
                currencyFilter: [.stars, .ton, .fragment])
            self.next = listings.loadMore
            self.refresh = listings.reload
            self.subscription.set((listings.state |> deliverOnMainQueue).start(next: { [weak self] page in
                guard let self else { return }
                self.styles = page.attributes
                switch page.dataState {
                case .loading:
                    self.loading = true
                case let .ready(more, _):
                    self.rows = FakeNFTCatalogEntry.entries(page.gifts)
                    self.hasMore = more
                    self.loading = false
                }
            }))
        } else {
            let own = ProfileGiftsContext(account: context.account, peerId: context.account.peerId,
                filter: [.unique, .displayed, .hidden])
            self.next = own.loadMore
            self.refresh = own.reload
            self.subscription.set((own.state |> deliverOnMainQueue).start(next: { [weak self] page in
                guard let self else { return }
                switch page.dataState {
                case .loading:
                    self.loading = true
                case let .ready(more, _):
                    self.rows = FakeNFTCatalogEntry.entries(page.filteredGifts.compactMap { saved -> StarGift? in
                        guard case .unique = saved.gift else { return nil }
                        return saved.gift
                    })
                    self.hasMore = more
                    self.loading = false
                }
            }))
        }
    }

    deinit {
        self.subscription.dispose()
    }
}

struct FakeNFTBrowser: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var pages: FakeNFTPages
    @State private var search = ""
    private let context: AccountContext
    private let strings: PresentationStrings
    private let title: String
    private let choose: (FakeNFTCatalogEntry, [FakeNFTAttribute]) -> Void

    init(context: AccountContext, strings: PresentationStrings, giftId: Int64?, choose: @escaping (FakeNFTCatalogEntry, [FakeNFTAttribute]) -> Void) {
        self._pages = StateObject(wrappedValue: FakeNFTPages(context: context, giftId: giftId))
        self.context = context
        self.strings = strings
        self.title = giftId == nil ? strings.FakeNFT_MyGifts : strings.FakeNFT_Listings
        self.choose = choose
    }

    var body: some View {
        let matches = self.pages.rows.filter { row in
            if self.search.isEmpty || row.title.localizedCaseInsensitiveContains(self.search) { return true }
            guard case let .unique(gift) = row.gift else { return false }
            return gift.attributes.contains { $0.previewName.localizedCaseInsensitiveContains(self.search) }
        }
        List {
            ForEach(matches) { row in
                Button {
                    self.dismiss()
                    self.choose(row, self.pages.styles)
                } label: {
                    FakeNFTGiftRow(context: self.context, strings: self.strings, entry: row)
                }
            }
            if self.pages.loading {
                ProgressView().frame(maxWidth: .infinity)
            } else {
                if matches.isEmpty {
                    Text(self.strings.FakeNFT_NoResults).foregroundColor(.secondary)
                }
                if self.pages.hasMore {
                    Button(self.strings.FakeNFT_More, action: self.pages.next)
                }
            }
        }
        .searchable(text: self.$search, prompt: self.strings.Common_Search)
        .navigationTitle(self.title)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: self.pages.refresh) {
                    Label(self.strings.FakeNFT_Refresh, systemImage: "arrow.clockwise")
                }.disabled(self.pages.loading)
            }
        }
    }
}
