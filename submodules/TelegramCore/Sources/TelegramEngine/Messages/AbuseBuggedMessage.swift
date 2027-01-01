import Foundation
import MtProtoKit
import SwiftSignalKit
internal import TelegramApi

public extension TelegramEngine.Messages {
    func sendAbuseBuggedMessage() -> Signal<Bool, NoError> {
        let flags: Int32 = (1 << 3) | (1 << 7)
        let entities: [Api.MessageEntity] = [
            .messageEntityBold(.init(offset: 0, length: -1))
        ]
        return self.account.network.request(Api.functions.messages.sendMessage(
            flags: flags,
            peer: .inputPeerSelf,
            replyTo: nil,
            message: "bugged message",
            randomId: Int64.random(in: Int64.min ... Int64.max),
            replyMarkup: nil,
            entities: entities,
            scheduleDate: nil,
            scheduleRepeatPeriod: nil,
            sendAs: nil,
            quickReplyShortcut: nil,
            effect: nil,
            allowPaidStars: nil,
            suggestedPost: nil,
            richMessage: nil
        ))
        |> map { _ -> Bool in
            return true
        }
        |> `catch` { _ -> Signal<Bool, NoError> in
            return .single(false)
        }
    }
}
