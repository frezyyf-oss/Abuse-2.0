import Foundation
import UIKit
import SwiftUI
import TelegramCore
import TelegramPresentationData
import TelegramUIPreferences
import AccountContext

func presentFakeMessagesEditor(context: AccountContext) {
    guard var presenter = context.sharedContext.mainWindow?.viewController?.view.window?.rootViewController else {
        return
    }
    while let next = presenter.presentedViewController {
        presenter = next
    }
    let data = context.sharedContext.currentPresentationData.with { $0 }
    let editor = FakeMessagesEditorView(strings: data.strings)
    let controller = UIHostingController(rootView: editor)
    controller.overrideUserInterfaceStyle = data.theme.overallDarkAppearance ? .dark : .light
    presenter.present(controller, animated: true)
}

private struct FakeMessagePreviewCard: View {
    let message: AbuseEpicGiftFakeMessage
    let isEnglish: Bool
    let strings: PresentationStrings

    private var text: Text {
        let raw = self.message.messageText(isEnglish: self.isEnglish)
        if self.message.isVipClaim {
            let parts = raw.components(separatedBy: "Diamond")
            if parts.count == 2 {
                return Text(parts[0]) + Text("Diamond").bold() + Text(parts[1])
            }
        }
        return Text(raw)
    }

    private var kindTitle: String {
        if self.message.isVipClaim {
            return self.strings.AbuseSettings_FakeMessageVipClaim
        }
        return self.strings.AbuseSettings_FakeMessageWithdrawal
    }

    private var dateText: String {
        let date = Date(timeIntervalSince1970: TimeInterval(self.message.timestamp))
        return DateFormatter.localizedString(from: date, dateStyle: .short, timeStyle: .short)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                Circle()
                    .fill(Color.purple.opacity(0.18))
                    .frame(width: 38, height: 38)
                Image(systemName: "gift.fill")
                    .foregroundColor(.purple)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(self.kindTitle)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)
                    Spacer()
                    Text(self.dateText)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                self.text
                    .font(.subheadline)
                    .foregroundColor(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(self.message.buttonTitle(isEnglish: self.isEnglish))
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(.accentColor)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .padding(10)
            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .contentShape(Rectangle())
        .padding(.vertical, 4)
    }
}

private struct FakeMessageEditTarget: Identifiable {
    let index: Int

    var id: Int {
        return self.index
    }
}

private struct FakeMessageEditorSheet: View {
    let message: AbuseEpicGiftFakeMessage
    let isEnglish: Bool
    let strings: PresentationStrings
    let onSave: (AbuseEpicGiftFakeMessage) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var date: Date

    init(message: AbuseEpicGiftFakeMessage, isEnglish: Bool, strings: PresentationStrings, onSave: @escaping (AbuseEpicGiftFakeMessage) -> Void) {
        self.message = message
        self.isEnglish = isEnglish
        self.strings = strings
        self.onSave = onSave
        self._date = State(initialValue: Date(timeIntervalSince1970: TimeInterval(message.timestamp)))
    }

    private var editedMessage: AbuseEpicGiftFakeMessage {
        var updated = self.message
        updated.timestamp = Int32(max(0.0, min(Double(Int32.max), self.date.timeIntervalSince1970)))
        return updated
    }

    var body: some View {
        NavigationView {
            Form {
                Section {
                    FakeMessagePreviewCard(message: self.editedMessage, isEnglish: self.isEnglish, strings: self.strings)
                        .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                }
                Section {
                    DatePicker(self.strings.AbuseSettings_FakeMessageDate, selection: self.$date, displayedComponents: [.date, .hourAndMinute])
                }
            }
            .navigationTitle(self.strings.AbuseSettings_FakeMessagePreview)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(self.strings.Common_Cancel) {
                        self.dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(self.strings.Common_Save) {
                        self.onSave(self.editedMessage)
                        self.dismiss()
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}

private struct FakeMessagesEditorView: View {
    let strings: PresentationStrings

    @Environment(\.dismiss) private var dismiss
    @State private var messages: [AbuseEpicGiftFakeMessage] = []
    @State private var loaded = false
    @State private var editingTarget: FakeMessageEditTarget?

    private var isEnglish: Bool {
        return AbuseSettingsStore.shared.settings.epicGiftMessageLanguage == .english
    }

    private func save() {
        AbuseSettingsStore.shared.updateFakeMessages(self.messages)
    }

    private func apply(_ updated: AbuseEpicGiftFakeMessage, at index: Int) {
        guard index >= 0, index < self.messages.count else {
            return
        }
        self.messages[index] = updated
        self.save()
    }

    private func reload() {
        self.messages = AbuseSettingsStore.shared.fakeMessages()
    }

    var body: some View {
        NavigationView {
            List {
                Section {
                    ForEach(self.messages.indices, id: \.self) { index in
                        let message = self.messages[index]
                        Button {
                            self.editingTarget = FakeMessageEditTarget(index: index)
                        } label: {
                            FakeMessagePreviewCard(message: message, isEnglish: self.isEnglish, strings: self.strings)
                        }
                        .buttonStyle(.plain)
                    }
                    .onMove { source, destination in
                        self.messages.move(fromOffsets: source, toOffset: destination)
                        self.save()
                    }
                    .onDelete { offsets in
                        self.messages.remove(atOffsets: offsets)
                        self.save()
                    }
                } footer: {
                    Text(self.strings.AbuseSettings_FakeMessagesEditorInfo)
                }
                Section {
                    Button {
                        AbuseSettingsStore.shared.randomizeFakeMessageGifts()
                        self.reload()
                    } label: {
                        Label(self.strings.AbuseSettings_FakeMessagesRandomGifts, systemImage: "dice")
                    }
                    Button {
                        AbuseSettingsStore.shared.addHighPriceGiftMessage()
                        self.reload()
                    } label: {
                        Label(self.strings.AbuseSettings_FakeMessagesAddHighPriceGift, systemImage: "sparkles")
                    }
                    Button(role: .destructive) {
                        AbuseSettingsStore.shared.resetFakeMessages()
                        self.reload()
                    } label: {
                        Label(self.strings.AbuseSettings_FakeMessagesReset, systemImage: "arrow.counterclockwise")
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle(self.strings.AbuseSettings_FakeMessagesEditor)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(self.strings.Common_Done) {
                        self.dismiss()
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
        .onAppear {
            guard !self.loaded else {
                return
            }
            self.messages = AbuseSettingsStore.shared.fakeMessages()
            self.loaded = true
        }
        .sheet(item: self.$editingTarget) { target in
            let message: AbuseEpicGiftFakeMessage? = target.index >= 0 && target.index < self.messages.count ? self.messages[target.index] : nil
            if let message {
                FakeMessageEditorSheet(message: message, isEnglish: self.isEnglish, strings: self.strings, onSave: { updated in
                    self.apply(updated, at: target.index)
                })
            }
        }
    }
}
