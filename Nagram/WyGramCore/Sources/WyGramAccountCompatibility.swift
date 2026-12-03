import Foundation
import SwiftSignalKit

// MARK: NAGRAM — keep WyGram lifecycle operations behind the engine facade.
public extension TelegramEngine {
    func wygramResumeTransactionsAfterSuspension() {
        self.account.postbox.setCanBeginTransactions(true)
    }

    func wygramGhostSettings() -> Signal<WyGramGhostModeSettings, NoError> {
        return wygramGhostModeSettings(postbox: self.account.postbox)
    }

    func wygramUpdateGhostSettings(_ update: @escaping (inout WyGramGhostModeSettings) -> Void) -> Signal<Void, NoError> {
        return wygramUpdateGhostModeSettings(postbox: self.account.postbox, update)
    }

    func wygramHistorySettings() -> Signal<WyGramMessageHistorySettings, NoError> {
        return wygramMessageHistorySettings(postbox: self.account.postbox)
    }

    func wygramUpdateHistorySettings(_ settings: WyGramMessageHistorySettings) -> Signal<Void, NoError> {
        return wygramUpdateMessageHistorySettings(postbox: self.account.postbox, settings: settings)
    }

    func wygramHistory(messageId: EngineMessage.Id? = nil, peerId: EnginePeer.Id? = nil) -> Signal<[WyGramArchivedMessage], NoError> {
        return wygramMessageHistory(postbox: self.account.postbox, messageId: messageId, peerId: peerId)
    }

    func wygramRemoveHistory(keys: [Data]? = nil) -> Signal<Void, NoError> {
        return wygramRemoveMessageHistory(postbox: self.account.postbox, keys: keys)
    }

    func wygramHistoryDirectory() -> URL {
        return wygramMessageHistoryDirectory(mediaBox: self.account.postbox.mediaBox)
    }

}
