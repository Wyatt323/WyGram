import Foundation

// MARK: NAGRAM — adopt explicitly stored WyGram choices without replacing Nagram choices.
public extension NagramSettings {
    static func migrateWyGramLegacyPreferences(defaults: UserDefaults = .standard) {
        let marker = "wygram.nagramPreferences.migrated.v1"
        guard !defaults.bool(forKey: marker) else { return }
        let boolKeys = [
            "hideStories": "nagram.hideStories",
            "disableGalleryCamera": "nagram.disableGalleryCamera",
            "disableGalleryCameraPreview": "nagram.disableGalleryCameraPreview",
            "disableSendAsButton": "nagram.disableSendAsButton",
            "hideRecordingButton": "nagram.hideRecordingButton",
            "secondsInMessages": "nagram.secondsInMessages",
            "hideChannelBottomButton": "nagram.hideChannelBottomButton",
            "showProfileId": "nagram.showProfileId",
            "showDC": "nagram.showDC",
        ]
        for (source, target) in boolKeys where defaults.object(forKey: target) == nil {
            if let value = defaults.object(forKey: source) as? Bool {
                defaults.set(value, forKey: target)
            }
        }
        if defaults.object(forKey: "nagram.textStyleToolbarMode") == nil,
           defaults.object(forKey: "nagram.showTextStyleToolbar") == nil,
           let enabled = defaults.object(forKey: "inputToolbar") as? Bool {
            defaults.set(enabled ? "panel" : "off", forKey: "nagram.textStyleToolbarMode")
        }
        defaults.set(true, forKey: marker)
    }

    /// Keep the old substring/dimming filter separate from Nagram's regex/hiding rules.
    var wygramKeywordFilters: [String] {
        get { return NagramDemoMode.userDefaults.stringArray(forKey: "messageFilterKeywords") ?? [] }
        set { NagramDemoMode.userDefaults.set(newValue, forKey: "messageFilterKeywords") }
    }
}
