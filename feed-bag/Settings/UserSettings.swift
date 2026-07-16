//
//  UserSettings.swift
//  feed-bag
//

import Foundation

/// How log rows render on the main day list.
enum LogListStyle: String, CaseIterable {
    case grouped
    case cards
    case compact

    var displayName: String {
        switch self {
        case .grouped: return "Grouped"
        case .cards: return "Cards"
        case .compact: return "Compact"
        }
    }
}

enum UserSettings {

    /// Run once early in app lifecycle (scene connect) — sets locale-derived bottle units if unset.
    static func applyFeedingPreferenceDefaultsFromLocaleIfNeeded(locale: Locale = .current) {
        if defaults.object(forKey: Keys.bottleVolumeUnit) != nil {
            return
        }
        let unit = BottleVolumeDisplayUnit.defaultFor(locale: locale)
        defaults.set(unit.rawValue, forKey: Keys.bottleVolumeUnit)
        syncFeedingPrefsToAppGroup()
    }

    private enum Keys {
        static let accentColor = AppAccentColor.storageKey
        static let debugData = "settings.debugData"
        static let debugSampleIds = "feedbag.debugSampleLogIds"

        static let feedingMixMode = FeedBagFeedingPrefs.mixModeKey
        /// Same key as group — single source stored in standard defaults; mirrored to suite.
        static let bottleVolumeUnit = FeedBagFeedingPrefs.bottleVolumeUnitKey
        static let lastFeedingEntryPage = "feeding.lastEntryPageIndex"
        static let logListStyle = "settings.logListStyle"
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

    /// Breast-only, bottle-only, or mixed shortcut behavior.
    static var feedingMixMode: FeedingMixMode {
        get {
            guard let raw = defaults.string(forKey: Keys.feedingMixMode),
                let mode = FeedingMixMode(rawValue: raw)
            else { return .exclusiveBreast }
            return mode
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.feedingMixMode)
            syncFeedingPrefsToAppGroup()
            FeedBagWidgetConfiguration.reloadFeedingWidgetTimelines()
            NotificationCenter.default.post(name: .feedBagFeedingPreferencesDidChange, object: nil)
        }
    }

    /// Bottle log UI formatting (canonical storage is ml in `BabyLog`).
    static var bottleVolumeDisplayUnit: BottleVolumeDisplayUnit {
        get {
            guard let raw = defaults.string(forKey: Keys.bottleVolumeUnit),
                let unit = BottleVolumeDisplayUnit(rawValue: raw)
            else { return .defaultFor(locale: .current) }
            return unit
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.bottleVolumeUnit)
            syncFeedingPrefsToAppGroup()
            FeedBagWidgetConfiguration.reloadFeedingWidgetTimelines()
            NotificationCenter.default.post(name: .feedBagFeedingPreferencesDidChange, object: nil)
        }
    }

    /// 0 = breast page, 1 = bottle (`FeedingEntryContainerViewController`).
    static var lastFeedingEntryPageIndex: Int {
        get {
            if defaults.object(forKey: Keys.lastFeedingEntryPage) != nil {
                return defaults.integer(forKey: Keys.lastFeedingEntryPage)
            }
            return 0
        }
        set {
            defaults.set(newValue == 1 ? 1 : 0, forKey: Keys.lastFeedingEntryPage)
        }
    }

    private static func syncFeedingPrefsToAppGroup() {
        FeedBagFeedingPrefs.writeMirrored(
            mixMode: feedingMixMode,
            volumeUnit: bottleVolumeDisplayUnit)
    }

    static func mirrorFeedingPreferencesToAppGroup() {
        syncFeedingPrefsToAppGroup()
    }

    /// Main day list row appearance (grouped inset list, spaced cards, or compact grouped).
    static var logListStyle: LogListStyle {
        get {
            guard let raw = defaults.string(forKey: Keys.logListStyle),
                let style = LogListStyle(rawValue: raw)
            else { return .grouped }
            return style
        }
        set {
            guard defaults.string(forKey: Keys.logListStyle) != newValue.rawValue else { return }
            defaults.set(newValue.rawValue, forKey: Keys.logListStyle)
            NotificationCenter.default.post(name: .logListStyleDidChange, object: nil)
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
