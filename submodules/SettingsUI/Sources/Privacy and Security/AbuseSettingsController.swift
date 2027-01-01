import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramUIPreferences
import ItemListUI
import PresentationDataUtils
import AccountContext
import UndoUI

private final class AbuseSettingsControllerArguments {
    let openFakeMessages: () -> Void
    let openFakeNFT: () -> Void
    let sendBuggedMessage: () -> Void
    let setReadRemovedMessages: (Bool) -> Void
    let updateSettings: ((inout AbuseSettings) -> Void) -> Void
    let roll: () -> Void

    init(openFakeMessages: @escaping () -> Void, openFakeNFT: @escaping () -> Void, sendBuggedMessage: @escaping () -> Void, setReadRemovedMessages: @escaping (Bool) -> Void, updateSettings: @escaping ((inout AbuseSettings) -> Void) -> Void, roll: @escaping () -> Void) {
        self.openFakeMessages = openFakeMessages
        self.openFakeNFT = openFakeNFT
        self.sendBuggedMessage = sendBuggedMessage
        self.setReadRemovedMessages = setReadRemovedMessages
        self.updateSettings = updateSettings
        self.roll = roll
    }
}

private enum AbuseSettingsSection: Int32 {
    case epicGift
    case messages
    case gifts
    case language
}

public enum AbuseSettingsEntryTag: ItemListItemTag {
    case diamond
    case fakeMessages
    case fakeMessagesCount
    case replaceReal
    case readRemovedMessages
    case fakeVipClaim

    public func isEqual(to other: ItemListItemTag) -> Bool {
        if let other = other as? AbuseSettingsEntryTag, self == other {
            return true
        } else {
            return false
        }
    }
}

private enum AbuseSettingsEntry: ItemListNodeEntry {
    case header(PresentationTheme, String)
    case diamond(PresentationTheme, String, Bool)
    case diamondInfo(PresentationTheme, String)
    case fakeMessages(PresentationTheme, String, Bool)
    case fakeMessagesInfo(PresentationTheme, String)
    case count(PresentationTheme, String, String, Bool)
    case countInfo(PresentationTheme, String)
    case replaceReal(PresentationTheme, String, Bool)
    case replaceRealInfo(PresentationTheme, String)
    case fakeVipClaim(PresentationTheme, String, Bool)
    case fakeVipClaimInfo(PresentationTheme, String)
    case fakeMessagesEditor(PresentationTheme, String)
    case buggedMessage(PresentationTheme, String)
    case roll(PresentationTheme, String)
    case readRemovedMessages(PresentationTheme, String, Bool)
    case readRemovedMessagesInfo(PresentationTheme, String)
    case fakeNFT(PresentationTheme, String)
    case languageHeader(PresentationTheme, String)
    case languageRussian(PresentationTheme, String, Bool)
    case languageEnglish(PresentationTheme, String, Bool)

    var section: ItemListSectionId {
        switch self {
        case .fakeNFT:
            return AbuseSettingsSection.gifts.rawValue
        case .readRemovedMessages, .readRemovedMessagesInfo:
            return AbuseSettingsSection.messages.rawValue
        case .languageHeader, .languageRussian, .languageEnglish:
            return AbuseSettingsSection.language.rawValue
        default:
            return AbuseSettingsSection.epicGift.rawValue
        }
    }

    var stableId: Int32 {
        switch self {
        case .header:
            return 0
        case .diamond:
            return 1
        case .diamondInfo:
            return 2
        case .fakeMessages:
            return 3
        case .fakeMessagesInfo:
            return 4
        case .count:
            return 5
        case .countInfo:
            return 6
        case .replaceReal:
            return 7
        case .replaceRealInfo:
            return 8
        case .fakeVipClaim:
            return 9
        case .fakeVipClaimInfo:
            return 10
        case .fakeMessagesEditor:
            return 11
        case .buggedMessage:
            return 12
        case .roll:
            return 13
        case .readRemovedMessages:
            return 14
        case .readRemovedMessagesInfo:
            return 15
        case .fakeNFT:
            return 16
        case .languageHeader:
            return 17
        case .languageRussian:
            return 18
        case .languageEnglish:
            return 19
        }
    }

    static func ==(lhs: AbuseSettingsEntry, rhs: AbuseSettingsEntry) -> Bool {
        switch lhs {
        case let .fakeNFT(theme, text):
            guard case let .fakeNFT(otherTheme, otherText) = rhs else { return false }
            return theme === otherTheme && text == otherText
        case let .languageHeader(lhsTheme, lhsText):
            if case let .languageHeader(rhsTheme, rhsText) = rhs, lhsTheme === rhsTheme, lhsText == rhsText {
                return true
            }
            return false
        case let .languageRussian(lhsTheme, lhsText, lhsSelected):
            if case let .languageRussian(rhsTheme, rhsText, rhsSelected) = rhs, lhsTheme === rhsTheme, lhsText == rhsText, lhsSelected == rhsSelected {
                return true
            }
            return false
        case let .languageEnglish(lhsTheme, lhsText, lhsSelected):
            if case let .languageEnglish(rhsTheme, rhsText, rhsSelected) = rhs, lhsTheme === rhsTheme, lhsText == rhsText, lhsSelected == rhsSelected {
                return true
            }
            return false
        case let .readRemovedMessages(theme, text, value):
            guard case let .readRemovedMessages(otherTheme, otherText, otherValue) = rhs else { return false }
            return theme === otherTheme && text == otherText && value == otherValue
        case let .readRemovedMessagesInfo(theme, text):
            guard case let .readRemovedMessagesInfo(otherTheme, otherText) = rhs else { return false }
            return theme === otherTheme && text == otherText
        case let .header(lhsTheme, lhsText):
            if case let .header(rhsTheme, rhsText) = rhs, lhsTheme === rhsTheme, lhsText == rhsText {
                return true
            }
            return false
        case let .diamond(lhsTheme, lhsText, lhsValue):
            if case let .diamond(rhsTheme, rhsText, rhsValue) = rhs, lhsTheme === rhsTheme, lhsText == rhsText, lhsValue == rhsValue {
                return true
            }
            return false
        case let .diamondInfo(lhsTheme, lhsText):
            if case let .diamondInfo(rhsTheme, rhsText) = rhs, lhsTheme === rhsTheme, lhsText == rhsText {
                return true
            }
            return false
        case let .fakeMessages(lhsTheme, lhsText, lhsValue):
            if case let .fakeMessages(rhsTheme, rhsText, rhsValue) = rhs, lhsTheme === rhsTheme, lhsText == rhsText, lhsValue == rhsValue {
                return true
            }
            return false
        case let .fakeMessagesInfo(lhsTheme, lhsText):
            if case let .fakeMessagesInfo(rhsTheme, rhsText) = rhs, lhsTheme === rhsTheme, lhsText == rhsText {
                return true
            }
            return false
        case let .count(lhsTheme, lhsText, lhsValue, lhsEnabled):
            if case let .count(rhsTheme, rhsText, rhsValue, rhsEnabled) = rhs, lhsTheme === rhsTheme, lhsText == rhsText, lhsValue == rhsValue, lhsEnabled == rhsEnabled {
                return true
            }
            return false
        case let .countInfo(lhsTheme, lhsText):
            if case let .countInfo(rhsTheme, rhsText) = rhs, lhsTheme === rhsTheme, lhsText == rhsText {
                return true
            }
            return false
        case let .replaceReal(lhsTheme, lhsText, lhsValue):
            if case let .replaceReal(rhsTheme, rhsText, rhsValue) = rhs, lhsTheme === rhsTheme, lhsText == rhsText, lhsValue == rhsValue {
                return true
            }
            return false
        case let .replaceRealInfo(lhsTheme, lhsText):
            if case let .replaceRealInfo(rhsTheme, rhsText) = rhs, lhsTheme === rhsTheme, lhsText == rhsText {
                return true
            }
            return false
        case let .fakeVipClaim(lhsTheme, lhsText, lhsValue):
            if case let .fakeVipClaim(rhsTheme, rhsText, rhsValue) = rhs, lhsTheme === rhsTheme, lhsText == rhsText, lhsValue == rhsValue {
                return true
            }
            return false
        case let .fakeVipClaimInfo(lhsTheme, lhsText):
            if case let .fakeVipClaimInfo(rhsTheme, rhsText) = rhs, lhsTheme === rhsTheme, lhsText == rhsText {
                return true
            }
            return false
        case let .fakeMessagesEditor(lhsTheme, lhsText):
            if case let .fakeMessagesEditor(rhsTheme, rhsText) = rhs, lhsTheme === rhsTheme, lhsText == rhsText {
                return true
            }
            return false
        case let .buggedMessage(lhsTheme, lhsText):
            if case let .buggedMessage(rhsTheme, rhsText) = rhs, lhsTheme === rhsTheme, lhsText == rhsText {
                return true
            }
            return false
        case let .roll(lhsTheme, lhsText):
            if case let .roll(rhsTheme, rhsText) = rhs, lhsTheme === rhsTheme, lhsText == rhsText {
                return true
            }
            return false
        }
    }

    static func <(lhs: AbuseSettingsEntry, rhs: AbuseSettingsEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! AbuseSettingsControllerArguments
        switch self {
        case let .fakeNFT(_, text):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: text, label: "", sectionId: self.section, style: .blocks, disclosureStyle: .arrow, action: arguments.openFakeNFT)
        case let .header(_, text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .diamond(_, text, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: text, value: value, sectionId: self.section, style: .blocks, updated: { updatedValue in
                arguments.updateSettings { settings in
                    settings.epicGiftDiamondEnabled = updatedValue
                }
            }, tag: AbuseSettingsEntryTag.diamond)
        case let .readRemovedMessages(_, text, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: text, value: value, sectionId: self.section, style: .blocks, updated: arguments.setReadRemovedMessages, tag: AbuseSettingsEntryTag.readRemovedMessages)
        case let .diamondInfo(_, text), let .readRemovedMessagesInfo(_, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .fakeMessages(_, text, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: text, value: value, sectionId: self.section, style: .blocks, updated: { updatedValue in
                arguments.updateSettings { settings in
                    settings.epicGiftFakeMessagesEnabled = updatedValue
                }
            }, tag: AbuseSettingsEntryTag.fakeMessages)
        case let .fakeMessagesInfo(_, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .count(theme, text, value, enabled):
            return ItemListSingleLineInputItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: NSAttributedString(string: text, textColor: theme.list.itemPrimaryTextColor),
                text: value,
                placeholder: "0",
                type: .number,
                alignment: .right,
                maxLength: 2,
                enabled: enabled,
                tag: AbuseSettingsEntryTag.fakeMessagesCount,
                sectionId: self.section,
                textUpdated: { updatedValue in
                    guard let count = Int(updatedValue) else {
                        return
                    }
                    arguments.updateSettings { settings in
                        settings.epicGiftFakeMessagesCount = count
                    }
                },
                shouldUpdateText: { updatedValue in
                    return updatedValue.isEmpty || (updatedValue.count <= 2 && updatedValue.allSatisfy({ $0.isNumber }))
                },
                action: {}
            )
        case let .countInfo(_, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .replaceReal(_, text, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: text, value: value, sectionId: self.section, style: .blocks, updated: { updatedValue in
                arguments.updateSettings { settings in
                    settings.epicGiftReplaceRealWithdrawals = updatedValue
                }
            }, tag: AbuseSettingsEntryTag.replaceReal)
        case let .replaceRealInfo(_, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .fakeVipClaim(_, text, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: text, value: value, sectionId: self.section, style: .blocks, updated: { updatedValue in
                arguments.updateSettings { settings in
                    settings.epicGiftFakeVipClaimEnabled = updatedValue
                }
            }, tag: AbuseSettingsEntryTag.fakeVipClaim)
        case let .fakeVipClaimInfo(_, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .fakeMessagesEditor(_, text):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: text, label: "", sectionId: self.section, style: .blocks, disclosureStyle: .arrow, action: arguments.openFakeMessages)
        case let .buggedMessage(_, text):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: text, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                arguments.sendBuggedMessage()
            })
        case let .roll(_, text):
            return ItemListActionItem(presentationData: presentationData, systemStyle: .glass, title: text, kind: .generic, alignment: .natural, sectionId: self.section, style: .blocks, action: {
                arguments.roll()
            })
        case let .languageHeader(_, text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .languageRussian(_, text, selected):
            return ItemListCheckboxItem(presentationData: presentationData, systemStyle: .glass, title: text, style: .left, checked: selected, zeroSeparatorInsets: false, sectionId: self.section, action: {
                arguments.updateSettings { settings in
                    settings.epicGiftMessageLanguage = .russian
                }
            })
        case let .languageEnglish(_, text, selected):
            return ItemListCheckboxItem(presentationData: presentationData, systemStyle: .glass, title: text, style: .left, checked: selected, zeroSeparatorInsets: false, sectionId: self.section, action: {
                arguments.updateSettings { settings in
                    settings.epicGiftMessageLanguage = .english
                }
            })
        }
    }
}

private struct AbuseSettingsControllerState: Equatable {
    var settings: AbuseSettings
}

private func abuseSettingsControllerEntries(presentationData: PresentationData, state: AbuseSettingsControllerState, readRemovedMessages: Bool) -> [AbuseSettingsEntry] {
    var entries: [AbuseSettingsEntry] = []
    let strings = presentationData.strings
    entries.append(.header(presentationData.theme, strings.AbuseSettings_EpicGiftTitle))
    entries.append(.diamond(presentationData.theme, strings.AbuseSettings_EpicGiftDiamond, state.settings.epicGiftDiamondEnabled))
    entries.append(.diamondInfo(presentationData.theme, strings.AbuseSettings_EpicGiftDiamondInfo))
    entries.append(.fakeMessages(presentationData.theme, strings.AbuseSettings_FakeMessages, state.settings.epicGiftFakeMessagesEnabled))
    entries.append(.fakeMessagesInfo(presentationData.theme, strings.AbuseSettings_FakeMessagesInfo))
    entries.append(.count(presentationData.theme, strings.AbuseSettings_FakeMessagesCount, "\(state.settings.epicGiftFakeMessagesCount)", state.settings.epicGiftFakeMessagesEnabled))
    entries.append(.countInfo(presentationData.theme, strings.AbuseSettings_FakeMessagesCountInfo))
    entries.append(.replaceReal(presentationData.theme, strings.AbuseSettings_ReplaceRealWithdrawals, state.settings.epicGiftReplaceRealWithdrawals))
    entries.append(.replaceRealInfo(presentationData.theme, strings.AbuseSettings_ReplaceRealWithdrawalsInfo))
    entries.append(.fakeVipClaim(presentationData.theme, strings.AbuseSettings_FakeVipClaim, state.settings.epicGiftFakeVipClaimEnabled))
    entries.append(.fakeVipClaimInfo(presentationData.theme, strings.AbuseSettings_FakeVipClaimInfo))
    entries.append(.fakeMessagesEditor(presentationData.theme, strings.AbuseSettings_FakeMessagesEditor))
    entries.append(.buggedMessage(presentationData.theme, strings.AbuseSettings_BuggedMessage))
    entries.append(.roll(presentationData.theme, strings.AbuseSettings_Roll))
    entries.append(.readRemovedMessages(presentationData.theme, strings.AbuseSettings_ReadRemovedMessages, readRemovedMessages))
    entries.append(.readRemovedMessagesInfo(presentationData.theme, strings.AbuseSettings_ReadRemovedMessagesInfo))
    entries.append(.fakeNFT(presentationData.theme, strings.AbuseSettings_FakeNFT))
    entries.append(.languageHeader(presentationData.theme, strings.AbuseSettings_LanguageTitle))
    entries.append(.languageRussian(presentationData.theme, "Русский", state.settings.epicGiftMessageLanguage == .russian))
    entries.append(.languageEnglish(presentationData.theme, "English", state.settings.epicGiftMessageLanguage == .english))
    return entries
}

public func abuseSettingsController(context: AccountContext) -> ViewController {
    let initialState = AbuseSettingsControllerState(settings: AbuseSettingsStore.shared.settings)
    let statePromise = ValuePromise(initialState, ignoreRepeated: true)
    let stateValue = Atomic(value: initialState)
    let updateState: ((AbuseSettingsControllerState) -> AbuseSettingsControllerState) -> Void = { f in
        statePromise.set(stateValue.modify { f($0) })
    }

    var presentControllerImpl: ((ViewController) -> Void)?

    let arguments = AbuseSettingsControllerArguments(openFakeMessages: {
        presentFakeMessagesEditor(context: context)
    }, openFakeNFT: {
        presentFakeNFTGallery(context: context)
    }, sendBuggedMessage: {
        let _ = (context.engine.messages.sendAbuseBuggedMessage()
        |> deliverOnMainQueue).start(next: { success in
            let presentationData = context.sharedContext.currentPresentationData.with { $0 }
            presentControllerImpl?(UndoOverlayController(presentationData: presentationData, content: .succeed(text: success ? presentationData.strings.AbuseSettings_BuggedMessageSent : presentationData.strings.AbuseSettings_BuggedMessageFailed, timeout: nil, customUndoText: nil), elevatedLayout: false, action: { _ in return false }))
        })
    }, setReadRemovedMessages: { enabled in
        let _ = context.engine.itemCache.setReadRemovedMessages(enabled).startStandalone()
    }, updateSettings: { f in
        AbuseSettingsStore.shared.updateSettings(f)
        let settings = AbuseSettingsStore.shared.settings
        updateState { state in
            var state = state
            state.settings = settings
            return state
        }
    }, roll: {
        AbuseSettingsStore.shared.rollAll()
        let settings = AbuseSettingsStore.shared.settings
        updateState { state in
            var state = state
            state.settings = settings
            return state
        }
        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        presentControllerImpl?(UndoOverlayController(presentationData: presentationData, content: .succeed(text: presentationData.strings.AbuseSettings_RolledInfo, timeout: nil, customUndoText: nil), elevatedLayout: false, action: { _ in return false }))
    })

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, statePromise.get(), context.engine.itemCache.readRemovedMessages)
    |> map { presentationData, state, readRemovedMessages -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(presentationData.strings.AbuseSettings_Title), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back), animateChanges: false)
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: abuseSettingsControllerEntries(presentationData: presentationData, state: state, readRemovedMessages: readRemovedMessages), style: .blocks, animateChanges: false)
        return (controllerState, (listState, arguments))
    }

    let controller = ItemListController(context: context, state: signal)
    presentControllerImpl = { [weak controller] c in
        controller?.present(c, in: .window(.root))
    }

    return controller
}
