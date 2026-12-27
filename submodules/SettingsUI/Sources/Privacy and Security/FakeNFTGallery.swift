import Foundation
import UIKit
import SwiftUI
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import AccountContext
import AsyncDisplayKit
import AnimatedStickerNode
import TelegramAnimatedStickerNode

func presentFakeNFTGallery(context: AccountContext) {
    guard var presenter = context.sharedContext.mainWindow?.viewController?.view.window?.rootViewController else { return }
    while let next = presenter.presentedViewController {
        presenter = next
    }
    let data = context.sharedContext.currentPresentationData.with { $0 }
    let gallery = FakeNFTGallery(context: context, strings: data.strings)
    let controller = UIHostingController(rootView: gallery)
    controller.overrideUserInterfaceStyle = data.theme.overallDarkAppearance ? .dark : .light
    presenter.present(controller, animated: true)
}

final class FakeNFTStickerView: UIView {
    let sticker = DefaultAnimatedStickerNodeImpl()
    private let fetch = MetaDisposable()

    init(account: AccountContext, file: TelegramMediaFile) {
        super.init(frame: .zero)
        self.addSubview(self.sticker.view)
        let resources = account.engine.resources
        let path = resources.shortLivedResourceCachePathPrefix(id: EngineMediaResource.Id(file.resource.id))
        self.sticker.setup(source: AnimatedStickerResourceSource(account: account.account, resource: file.resource),
            width: 384, height: 384, playbackMode: .still(.start), mode: .direct(cachePathPrefix: path))
        self.sticker.autoplay = true
        self.fetch.set(resources.fetch(reference: MediaResourceReference.media(media: .standalone(media: file), resource: file.resource),
            userLocation: .other, userContentType: .other).start())
    }

    required init?(coder: NSCoder) { return nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        self.sticker.visibility = self.window != nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.sticker.frame = self.bounds
        self.sticker.updateLayout(size: self.bounds.size)
    }

    deinit {
        self.fetch.dispose()
    }
}

struct FakeNFTSticker: UIViewRepresentable {
    let account: AccountContext
    let file: TelegramMediaFile

    func makeUIView(context: Context) -> FakeNFTStickerView {
        return FakeNFTStickerView(account: self.account, file: self.file)
    }

    func updateUIView(_ uiView: FakeNFTStickerView, context: Context) {}
}

struct FakeNFTCard: View {
    let context: AccountContext
    let strings: PresentationStrings
    let item: FakeNFTPreview

    private func color(_ rgb: Int32) -> Color {
        return Color(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }

    private var colors: [Color] {
        if case let .backdrop(_, _, inner, outer, _, _, _)? = self.item.value(.backdrop) {
            return [self.color(inner), self.color(outer)]
        }
        return [.indigo, .purple]
    }

    var body: some View {
        VStack(spacing: 7) {
            GeometryReader { geo in
                let side = geo.size.width
                ZStack {
                    RadialGradient(colors: self.colors, center: .center, startRadius: 0, endRadius: side * 0.72)
                    if case let .pattern(_, file, _)? = self.item.value(.pattern) {
                        ForEach(0 ..< 2, id: \.self) { i in
                            FakeNFTSticker(account: self.context, file: file)
                                .id(file.fileId.id)
                                .frame(width: side * 0.18, height: side * 0.18)
                                .opacity(0.35)
                                .position(x: side * (i == 0 ? 0.15 : 0.85), y: side * (i == 0 ? 0.75 : 0.28))
                        }
                    }
                    if case let .model(_, file, _, _)? = self.item.value(.model) {
                        FakeNFTSticker(account: self.context, file: file)
                            .id(file.fileId.id)
                            .frame(width: side * 0.68, height: side * 0.68)
                    } else {
                        Image(systemName: "gift.fill").font(.largeTitle).foregroundColor(.white)
                    }
                }
                .overlay(alignment: .topLeading) {
                    Text(self.strings.FakeNFT_Demo).font(.caption2.bold()).tracking(1)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .foregroundColor(.white).background(.black.opacity(0.4), in: Capsule()).padding(9)
                }
                .overlay(alignment: .bottomTrailing) {
                    Text("#\(String(self.item.number))").font(.caption.bold().monospacedDigit())
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .foregroundColor(.white).background(.black.opacity(0.4), in: Capsule()).padding(9)
                }
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .aspectRatio(1, contentMode: .fit)
            Text(self.item.title).font(.headline).lineLimit(1).minimumScaleFactor(0.75)
            if let model = self.item.value(.model) {
                Text(model.previewName).font(.subheadline).foregroundColor(.secondary).lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private enum FakeNFTDestination: Identifiable {
    case add
    case edit(FakeNFTPreview)

    var item: FakeNFTPreview? {
        if case let .edit(item) = self { return item }
        return nil
    }

    var id: String { self.item?.id ?? "new" }
}

private struct FakeNFTGallery: View {
    let context: AccountContext
    let strings: PresentationStrings
    @Environment(\.dismiss) private var dismiss
    @State private var items: [FakeNFTPreview] = []
    @State private var showHidden = false
    @State private var destination: FakeNFTDestination?
    @State private var storageError = false
    @State private var loaded = false
    @State private var removal: FakeNFTPreview?

    init(context: AccountContext, strings: PresentationStrings) {
        self.context = context
        self.strings = strings
    }

    private var collection: FakeNFTCollection {
        let url = URL(fileURLWithPath: self.context.account.basePath).appendingPathComponent("fake-nft-v1.json")
        return FakeNFTCollection(url: url)
    }

    private func commit(_ updated: [FakeNFTPreview]) throws {
        try self.collection.write(updated)
        NotificationCenter.default.post(name: FakeNFTProfileStore.didChangeNotification, object: nil)
        self.items = updated
    }

    private func save(_ item: FakeNFTPreview, replacing id: String?) -> String? {
        var updated = self.items
        if let index = updated.firstIndex(where: { $0.id == item.id }) {
            guard id == item.id else { return self.strings.FakeNFT_Duplicate }
            updated[index] = item
        } else {
            updated.insert(item, at: 0)
        }
        do {
            try self.commit(updated)
            self.showHidden = item.hidden
            return nil
        } catch {
            return self.strings.FakeNFT_StorageError
        }
    }

    private func tile(_ item: FakeNFTPreview) -> some View {
        VStack {
            Button(action: { self.destination = .edit(item) }) {
                FakeNFTCard(context: self.context, strings: self.strings, item: item)
                    .id(item.syncedAt)
            }
            .buttonStyle(.plain)
            HStack {
                Button {
                    var changed = item
                    changed.hidden.toggle()
                    do {
                        try self.commit(self.items.map { $0.id == changed.id ? changed : $0 })
                    } catch {
                        self.storageError = true
                    }
                } label: {
                    Label(item.hidden ? self.strings.FakeNFT_Show : self.strings.FakeNFT_Hide,
                        systemImage: item.hidden ? "eye" : "eye.slash")
                }
                Spacer()
                Button(role: .destructive, action: { self.removal = item }) {
                    Label(self.strings.Common_Delete, systemImage: "trash").labelStyle(.iconOnly)
                }
            }
            .padding(.horizontal, 6).font(.subheadline).frame(minHeight: 44)
        }
    }

    var body: some View {
        let filtered = self.items.filter { $0.hidden == self.showHidden }
        NavigationView {
            ScrollView {
                VStack(spacing: 18) {
                    Text(self.strings.FakeNFT_Note).font(.footnote).foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Picker(self.strings.AbuseSettings_FakeNFT, selection: self.$showHidden) {
                        Text(self.strings.FakeNFT_Visible).tag(false)
                        Text(self.strings.FakeNFT_Hidden).tag(true)
                    }.pickerStyle(.segmented)
                    if filtered.isEmpty {
                        VStack(spacing: 14) {
                            Image(systemName: self.showHidden ? "eye.slash" : "gift.fill")
                                .font(.system(size: 46)).foregroundColor(.indigo)
                            Text(self.showHidden ? self.strings.FakeNFT_NoHidden : self.strings.FakeNFT_Empty)
                                .multilineTextAlignment(.center).foregroundColor(.secondary)
                        }.padding(.vertical, 44)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 145, maximum: 240), spacing: 16)], spacing: 20) {
                            ForEach(filtered) { item in self.tile(item) }
                        }
                    }
                }.padding()
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: { self.destination = .add }) {
                    Label(self.strings.FakeNFT_Add, systemImage: "plus").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).controlSize(.large).disabled(!self.loaded)
                .padding().background(.regularMaterial)
            }
            .navigationTitle(self.strings.AbuseSettings_FakeNFT)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(self.strings.Common_Done) { self.dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
        .onAppear {
            guard !self.loaded else { return }
            do {
                self.items = try self.collection.read()
                self.loaded = true
            } catch {
                self.storageError = true
            }
        }
        .sheet(item: self.$destination) { target in
            FakeNFTEditor(context: self.context, strings: self.strings, existing: target.item) { item in
                self.save(item, replacing: target.item?.id)
            }
        }
        .alert(self.strings.FakeNFT_StorageError, isPresented: self.$storageError) {
            Button(self.strings.Common_OK, role: .cancel) {}
        }
        .confirmationDialog(self.strings.FakeNFT_Remove, isPresented: Binding(
            get: { self.removal != nil }, set: { if !$0 { self.removal = nil } }
        ), titleVisibility: .visible, presenting: self.removal) { item in
            Button(self.strings.Common_Delete, role: .destructive) {
                do {
                    try self.commit(self.items.filter { $0.id != item.id })
                } catch {
                    self.storageError = true
                }
            }
            Button(self.strings.Common_Cancel, role: .cancel) {}
        }
    }
}
