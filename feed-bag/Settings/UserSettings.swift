//
//  UserSettings.swift
//  feed-bag
//

import Foundation

enum UserSettings {
    private enum Keys {
        static let accentColor = AppAccentColor.storageKey
        static let debugData = "settings.debugData"
        static let debugSampleIds = "feedbag.debugSampleLogIds"
    }

    private static var defaults: UserDefaults {
        UserDefaults.standard
    }

    /// Accent/tint for primary controls, calendar emphasis, and hero gradient.
    static var accentColor: AppAccentColor {
        get {
            let raw = defaults.string(forKey: Keys.accentColor) ?? AppAccentColor.blue.rawValue
            let accent = AppAccentColor(rawValue: raw) ?? .blue
            if FeedBagGroup.defaults?.string(forKey: Keys.accentColor) != accent.rawValue {
                FeedBagAccentStorage.copyAccentToAppGroup(accent)
            }
            return accent
        }
        set {
            guard defaults.string(forKey: Keys.accentColor) != newValue.rawValue else {
                AppAppearance.applySavedAccentToAllWindows()
                FeedBagAccentStorage.copyAccentToAppGroup(newValue)
                return
            }
            defaults.set(newValue.rawValue, forKey: Keys.accentColor)
            FeedBagAccentStorage.copyAccentToAppGroup(newValue)
            AppAppearance.applySavedAccentToAllWindows()
            NotificationCenter.default.post(name: .appAccentColorDidChange, object: nil)
        }
    }

    /// When true, `LogStore` can install removable sample logs for UI testing.
    static var debugDataEnabled: Bool {
        get { defaults.bool(forKey: Keys.debugData) }
        set { defaults.set(newValue, forKey: Keys.debugData) }
    }

    static var debugSampleLogIds: [String] {
        get { defaults.stringArray(forKey: Keys.debugSampleIds) ?? [] }
        set { defaults.set(newValue, forKey: Keys.debugSampleIds) }
    }
}
