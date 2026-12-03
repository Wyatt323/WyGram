import Foundation

// MARK: NAGRAM — preserve WyGram's notification choices and legacy storage keys.
public enum WyGramNotificationPreferences {
    public static let pinnedKey = "pinnedMessageNotifications"
    public static let mentionsKey = "mentionsAndRepliesNotifications"
    private static let actions: Set<String> = ["default", "silenced", "disabled"]

    private static var namespace: String {
        return "wygram.notificationPreferences." + sgBaseBundleIdentifier()
    }

    private static func sharedStores() -> [UserDefaults] {
        return WyGramPushCapabilities.load().groups.compactMap { identifier in
            guard FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) != nil else { return nil }
            return UserDefaults(suiteName: identifier)
        }
    }

    public static func value(for key: String) -> String {
        if let value = UserDefaults.standard.string(forKey: key), actions.contains(value) {
            return value
        }
        for store in sharedStores() {
            if let values = store.dictionary(forKey: namespace) as? [String: String],
               let value = values[key], actions.contains(value) {
                return value
            }
        }
        if let value = UserDefaults(suiteName: sgAppGroupIdentifier())?.string(forKey: key), actions.contains(value) {
            return value
        }
        return "default"
    }

    public static func set(_ value: String, for key: String) {
        guard [pinnedKey, mentionsKey].contains(key), actions.contains(value) else { return }
        UserDefaults.standard.set(value, forKey: key)
        for store in sharedStores() {
            var values = store.dictionary(forKey: namespace) as? [String: String] ?? [:]
            values[key] = value
            store.set(values, forKey: namespace)
        }
    }

    private static func value(for key: String, chatId: Int64?) -> String {
        if let chatId {
            for store in [UserDefaults.standard, UserDefaults(suiteName: sgAppGroupIdentifier())].compactMap({ $0 }) {
                if let values = store.dictionary(forKey: key + "Exceptions") as? [String: String],
                   let value = values[String(chatId)], actions.contains(value) {
                    return value
                }
            }
        }
        return value(for: key)
    }

    public static func action(isPinned: Bool, isMentionOrReply: Bool, chatId: Int64?) -> String {
        let selected = [isPinned ? value(for: pinnedKey, chatId: chatId) : "default",
                        isMentionOrReply ? value(for: mentionsKey, chatId: chatId) : "default"]
        if selected.contains("disabled") { return "disabled" }
        if selected.contains("silenced") { return "silenced" }
        return "default"
    }
}
