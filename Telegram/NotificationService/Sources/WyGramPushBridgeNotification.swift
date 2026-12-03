import Foundation
import UserNotifications
import AppLockState
import WyGramSupport
import TelegramCore

// MARK: NAGRAM — authenticated payload previews use the main app's preview and lock state.
func wygramNotificationFromBridge(_ initial: UNNotificationContent, accounts: [WyGramPushBridgeAccount], previewSettings: WyGramPushPreviewSettings? = nil, lockState: LockState? = nil) -> UNNotificationContent? {
    guard var encoded = initial.userInfo["p"] as? String, encoded.count <= 1024 * 1024 else { return nil }
    encoded = encoded.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
    while encoded.count % 4 != 0 { encoded.append("=") }
    guard let packet = Data(base64Encoded: encoded), packet.count >= 40, (packet.count - 24) % 16 == 0,
          let keyId = notificationPayloadKeyId(data: packet),
          let account = accounts.first(where: { $0.keyId == keyId && $0.keyId.count == 8 && $0.key.count == 256 }),
          let decrypted = decryptedNotificationPayload(key: MasterNotificationKey(id: account.keyId, data: account.key), data: packet),
          let payload = try? JSONSerialization.jsonObject(with: decrypted) as? [String: Any],
          let content = initial.mutableCopy() as? UNMutableNotificationContent else { return nil }

    // State updates and silent notifications must not become new-message alerts.
    let outerAPS = initial.userInfo["aps"] as? [String: Any]
    let aps = payload["aps"] as? [String: Any]
    let serviceUpdate = payload["loc-key"] != nil
    let visible = !serviceUpdate && aps?["alert"] != nil && outerAPS?["alert"] != nil
    let locked = lockState.map { isAppLocked(state: $0) } ?? true
    let showNames = !locked && previewSettings?.displayNames == true
    let showBody = !locked && previewSettings?.displayPreviews == true
    let alert = aps?["alert"] as? [String: Any]
    let genericBody = (Locale.preferredLanguages.first?.hasPrefix("zh") ?? false) ? "你收到一条新消息，打开 WyGram 查看。" : "You have a new message. Open WyGram to view it."
    content.title = ""
    content.subtitle = ""
    content.body = ""
    if visible {
        content.title = "WyGram"
        if showNames {
            let title = alert?["title"] as? String
            if let topic = payload["topic_title"] as? String, !topic.isEmpty {
                content.title = title.map { "\(topic) (\($0))" } ?? topic
            } else if let title, !title.isEmpty {
                content.title = title
            }
            content.subtitle = alert?["subtitle"] as? String ?? ""
        }
        let body = (alert?["body"] as? String) ?? (aps?["alert"] as? String)
        content.body = showBody ? (body.flatMap { $0.isEmpty ? nil : $0 } ?? genericBody) : genericBody
        content.threadIdentifier = aps?["thread-id"] as? String ?? initial.threadIdentifier
    }
    content.categoryIdentifier = ""
    content.attachments = []
    content.userInfo["accountId"] = String(account.recordId)
    if !visible || String(describing: payload["silent"] ?? "0") != "0" {
        content.sound = nil
    } else if content.sound == nil, let sound = aps?["sound"] as? String, !sound.isEmpty, sound != "0" {
        content.sound = .default
    }
    // Keep message text in the displayed content and only routing identifiers in userInfo.
    for key in ["from_id", "chat_id", "channel_id", "msg_id", "topic_id"] {
        if let value = payload[key] as? String, Int64(value) != nil { content.userInfo[key] = value }
    }
    return content
}
