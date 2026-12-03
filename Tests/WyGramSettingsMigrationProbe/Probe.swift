import Foundation

@main struct WyGramSettingsMigrationProbe {
    static func main() throws {
        var checks: [[String: Any]] = []
        func check(_ label: String, _ value: Bool) {
            checks.append(["name": label, "passed": value])
        }
        let domain = "app.wygram.settings-migration-test." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        defaults.set(false, forKey: "inputToolbar")
        defaults.set(true, forKey: "secondsInMessages")
        defaults.set(["keep.my.keyword", "原有关键词"], forKey: "messageFilterKeywords")
        defaults.set(true, forKey: "nagram.hideStories")
        defaults.set(false, forKey: "hideStories")
        NagramSettings.migrateWyGramLegacyPreferences(defaults: defaults)
        check("disabled-toolbar-keeps-off-choice", defaults.string(forKey: "nagram.textStyleToolbarMode") == "off")
        check("stored-timestamp-setting-migrates", defaults.bool(forKey: "nagram.secondsInMessages"))
        check("existing-nagram-choice-wins", defaults.bool(forKey: "nagram.hideStories"))
        check("old-keyword-list-is-unchanged", defaults.stringArray(forKey: "messageFilterKeywords") == ["keep.my.keyword", "原有关键词"])
        check("absent-legacy-options-remain-absent", defaults.object(forKey: "nagram.showDC") == nil)
        defaults.set(true, forKey: "inputToolbar")
        NagramSettings.migrateWyGramLegacyPreferences(defaults: defaults)
        check("migration-is-not-reapplied", defaults.string(forKey: "nagram.textStyleToolbarMode") == "off")
        check("legacy-preferences-are-not-removed", defaults.object(forKey: "secondsInMessages") != nil && defaults.object(forKey: "inputToolbar") != nil)

        let standard = UserDefaults.standard
        let keys = [WyGramNotificationPreferences.pinnedKey, WyGramNotificationPreferences.mentionsKey]
        let previous = keys.map { standard.object(forKey: $0) }
        defer {
            for (index, key) in keys.enumerated() {
                if let value = previous[index] { standard.set(value, forKey: key) }
                else { standard.removeObject(forKey: key) }
            }
        }
        standard.set("default", forKey: keys[0])
        standard.set("silenced", forKey: keys[1])
        check("ordinary-messages-remain-default", WyGramNotificationPreferences.action(isPinned: false, isMentionOrReply: false, chatId: nil) == "default")
        check("mention-silent-choice-retained", WyGramNotificationPreferences.action(isPinned: false, isMentionOrReply: true, chatId: nil) == "silenced")
        standard.set("disabled", forKey: keys[0])
        check("pinned-disable-choice-retained", WyGramNotificationPreferences.action(isPinned: true, isMentionOrReply: false, chatId: nil) == "disabled")
        check("disabled-wins-over-silent", WyGramNotificationPreferences.action(isPinned: true, isMentionOrReply: true, chatId: nil) == "disabled")
        let passed = checks.allSatisfy { ($0["passed"] as? Bool) == true }
        let report: [String: Any] = ["passed": passed, "checks": checks]
        try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        print("Settings and notification preferences:", checks.count, "checks:", passed)
        if !passed { exit(1) }
    }
}
