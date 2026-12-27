import Foundation
import SwiftUI
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext

private final class FakeNFTEditorModel: ObservableObject {
    let context: AccountContext
    let strings: PresentationStrings
    let editing: Bool
    @Published var preview: FakeNFTPreview?
    @Published var collection = ""
    @Published var selectedGiftId: Int64?
    @Published var number = ""
    @Published var loading = false
    @Published var loadingStyles = false
    @Published var error: String?
    @Published private(set) var variants: [FakeNFTAttribute] = []
    @Published private(set) var catalog: [FakeNFTCatalogEntry] = []
    private var listingStyles: [FakeNFTAttribute] = []
    private let lookup = MetaDisposable()
    private let styles = MetaDisposable()
    private let catalogView = MetaDisposable()
    private let catalogRefresh = MetaDisposable()

    init(context: AccountContext, strings: PresentationStrings, existing: FakeNFTPreview?) {
        self.context = context
        self.strings = strings
        self.editing = existing != nil
        self.preview = existing
        if let existing {
            self.loadStyles(existing.giftId)
        } else {
            self.catalogView.set((context.engine.payments.cachedStarGifts()
            |> deliverOnMainQueue).start(next: { [weak self] gifts in
                self?.catalog = FakeNFTCatalogEntry.entries(gifts ?? []).sorted {
                    $0.title.localizedStandardCompare($1.title) == .orderedAscending
                }
            }))
            self.refreshCatalog()
        }
    }

    func refreshCatalog() {
        self.catalogRefresh.set(self.context.engine.payments.keepStarGiftsUpdated().start())
    }

    func choose(_ entry: FakeNFTCatalogEntry, listingStyles: [FakeNFTAttribute] = []) {
        self.error = nil
        self.number = ""
        self.selectedGiftId = entry.gift.giftId
        switch entry.gift {
        case let .generic(base):
            self.collection = base.title ?? ""
        case let .unique(gift):
            guard !gift.flags.contains(.isBurned) else {
                self.error = self.strings.FakeNFT_Burned
                return
            }
            self.collection = gift.slug
            self.listingStyles = listingStyles.filter { $0.attributeType != .originalInfo }
            self.variants = self.listingStyles
            self.preview = FakeNFTPreview(gift: gift, previous: nil)
            self.loadStyles(gift.giftId)
        }
    }

    func load() {
        guard !self.loading else { return }
        guard let slug = self.preview?.slug ?? FakeNFTSlug.parse(self.collection, number: self.number) else {
            self.error = self.strings.FakeNFT_Invalid
            return
        }
        self.loading = true
        self.error = nil
        self.lookup.set((self.context.engine.payments.getUniqueStarGift(slug: slug)
        |> deliverOnMainQueue).start(next: { [weak self] gift in
            guard let self else { return }
            self.loading = false
            guard gift.slug.caseInsensitiveCompare(slug) == .orderedSame else {
                self.error = self.strings.FakeNFT_NotFound
                return
            }
            guard !gift.flags.contains(.isBurned) else {
                self.error = self.strings.FakeNFT_Burned
                return
            }
            let item = FakeNFTPreview(gift: gift, previous: self.preview)
            self.preview = item
            self.loadStyles(item.giftId)
        }, error: { [weak self] failure in
            guard let self else { return }
            self.loading = false
            switch failure {
            case .invalidSlug:
                self.error = self.strings.FakeNFT_NotFound
            case .alreadyBurned:
                self.error = self.strings.FakeNFT_Burned
            case .generic:
                self.error = self.strings.FakeNFT_Failed
            }
        }))
    }

    func changeGift() {
        self.styles.set(nil)
        self.preview = nil
        self.variants = []
        self.listingStyles = []
        self.loadingStyles = false
        self.error = nil
    }

    private func loadStyles(_ giftId: Int64) {
        self.loadingStyles = true
        self.styles.set((self.context.engine.payments.getStarGiftUpgradeAttributes(giftId: giftId)
        |> deliverOnMainQueue).start(next: { [weak self] values in
            guard let self, self.preview?.giftId == giftId else { return }
            self.loadingStyles = false
            // The engine delivers cached options before the network response.
            guard let values, !values.isEmpty else { return }
            self.variants = values.filter { $0.attributeType != .originalInfo } + self.listingStyles
            if var current = self.preview, !current.overrides.isEmpty {
                // Refresh stale file references while keeping the chosen look.
                current.overrides = current.overrides.map { old in
                    values.first { $0.attributeType == old.attributeType && $0.previewName == old.previewName } ?? old
                }
                self.preview = current
            }
        }))
    }

    deinit {
        self.lookup.dispose()
        self.styles.dispose()
        self.catalogView.dispose()
        self.catalogRefresh.dispose()
    }
}

private struct FakeNFTCatalog: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var model: FakeNFTEditorModel
    @State private var search = ""

    init(model: FakeNFTEditorModel) {
        self.model = model
    }

    var body: some View {
        let gifts = self.model.catalog.filter { self.search.isEmpty || $0.title.localizedCaseInsensitiveContains(self.search) }
        List {
            if self.model.catalog.isEmpty {
                Text(self.model.strings.FakeNFT_NoCatalog).foregroundColor(.secondary)
            }
            ForEach(gifts) { gift in
                Button {
                    self.dismiss()
                    self.model.choose(gift)
                } label: {
                    FakeNFTGiftRow(context: self.model.context, strings: self.model.strings, entry: gift)
                }
            }
        }
        .searchable(text: self.$search, prompt: self.model.strings.Common_Search)
        .navigationTitle(self.model.strings.FakeNFT_Catalog)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: self.model.refreshCatalog) {
                    Label(self.model.strings.FakeNFT_Refresh, systemImage: "arrow.clockwise")
                }
            }
        }
    }
}

struct FakeNFTEditor: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: FakeNFTEditorModel
    private let strings: PresentationStrings
    private let save: (FakeNFTPreview) -> String?

    init(context: AccountContext, strings: PresentationStrings, existing: FakeNFTPreview?, save: @escaping (FakeNFTPreview) -> String?) {
        self._model = StateObject(wrappedValue: FakeNFTEditorModel(context: context, strings: strings, existing: existing))
        self.strings = strings
        self.save = save
    }

    private func picker(_ item: FakeNFTPreview, _ type: FakeNFTAttribute.AttributeType, _ title: String) -> some View {
        var names = Set<String>()
        let options = (item.original + self.model.variants + item.overrides).filter {
            $0.attributeType == type && names.insert($0.previewName).inserted
        }
        let choice = Binding<String>(
            get: { item.value(type)?.previewName ?? "" },
            set: { name in
                if let value = options.first(where: { $0.previewName == name }) {
                    self.model.preview?.select(value)
                }
            }
        )
        return Picker(title, selection: choice) {
            ForEach(options, id: \.previewName) { option in
                Text(option.previewName).tag(option.previewName)
            }
        }
        .pickerStyle(.menu)
        .disabled(options.count <= 1)
    }

    @ViewBuilder private func appearance(_ item: FakeNFTPreview) -> some View {
        Section {
            FakeNFTCard(context: self.model.context, strings: self.strings, item: item)
                .id(item.syncedAt)
                .frame(maxWidth: 250).frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
        }
        Section {
            self.picker(item, .model, self.strings.FakeNFT_Model)
            self.picker(item, .backdrop, self.strings.FakeNFT_Backdrop)
            self.picker(item, .pattern, self.strings.FakeNFT_Pattern)
            if self.model.loadingStyles {
                ProgressView()
            } else if self.model.variants.isEmpty {
                Text(self.strings.FakeNFT_Unavailable).font(.footnote).foregroundColor(.secondary)
            }
            if !item.overrides.isEmpty {
                Button(self.strings.FakeNFT_Original) { self.model.preview?.overrides = [] }
            }
            Toggle(self.strings.FakeNFT_Hidden, isOn: Binding(
                get: { item.hidden }, set: { self.model.preview?.hidden = $0 }
            ))
        } header: {
            if !item.overrides.isEmpty { Text(self.strings.FakeNFT_Custom) }
        }
        Section {
            Button(action: self.model.load) {
                Label(self.strings.FakeNFT_Sync, systemImage: "arrow.triangle.2.circlepath")
            }
            HStack {
                Text(item.slug).lineLimit(1).minimumScaleFactor(0.65)
                Spacer()
                Text(item.syncedAt, style: .relative)
            }
            .font(.footnote).foregroundColor(.secondary)
            if !self.model.editing {
                Button(self.strings.FakeNFT_Change, action: self.model.changeGift)
            }
        } footer: {
            Text(self.strings.FakeNFT_SyncInfo)
        }
    }

    var body: some View {
        NavigationView {
            Form {
                if let item = self.model.preview {
                    self.appearance(item)
                } else {
                    Section {
                        NavigationLink(destination: FakeNFTCatalog(model: self.model)) {
                            Label(self.strings.FakeNFT_Catalog, systemImage: "square.grid.2x2")
                        }
                        NavigationLink(destination: FakeNFTBrowser(context: self.model.context, strings: self.strings, giftId: nil, choose: self.model.choose)) {
                            Label(self.strings.FakeNFT_MyGifts, systemImage: "gift")
                        }
                        if let giftId = self.model.selectedGiftId {
                            NavigationLink(destination: FakeNFTBrowser(context: self.model.context, strings: self.strings, giftId: giftId, choose: self.model.choose).id(giftId)) {
                                Label(self.strings.FakeNFT_Listings, systemImage: "list.bullet")
                            }
                        }
                        TextField(self.strings.FakeNFT_Input, text: Binding(get: { self.model.collection }, set: {
                            self.model.collection = $0
                            self.model.selectedGiftId = nil
                        }))
                            .textInputAutocapitalization(.never).disableAutocorrection(true)
                        if !self.model.collection.contains("/") && FakeNFTSlug.parse(self.model.collection, number: "") == nil {
                            TextField(self.strings.FakeNFT_Number, text: self.$model.number).keyboardType(.numberPad)
                        }
                        Button(self.strings.FakeNFT_Load, action: self.model.load)
                    } footer: {
                        Text(self.strings.FakeNFT_Empty)
                    }
                }
                if self.model.loading {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .disabled(self.model.loading)
            .navigationTitle(self.model.editing ? self.strings.FakeNFT_Edit : self.strings.FakeNFT_Add)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(self.strings.Common_Cancel) { self.dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(self.strings.Common_Save) {
                        guard let item = self.model.preview else { return }
                        if let error = self.save(item) {
                            self.model.error = error
                        } else {
                            self.dismiss()
                        }
                    }
                    .disabled(self.model.preview == nil || self.model.loading)
                }
            }
        }
        .navigationViewStyle(.stack)
        .alert(self.model.error ?? "", isPresented: Binding(
            get: { self.model.error != nil }, set: { if !$0 { self.model.error = nil } }
        )) {
            Button(self.strings.Common_OK, role: .cancel) {}
        }
    }
}
