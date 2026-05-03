//
//  AppAccentColor.swift
//  Shared between the app and widget extension (Live Activity tint).
//

import UIKit

enum AppAccentColor: String, CaseIterable, Sendable {
    static let storageKey = "feedbag.accentColor"

    case blue
    case green
    case pink
    case purple
    case red
    case teal
    case orange

    var displayName: String {
        switch self {
        case .blue: return "Blue"
        case .green: return "Green"
        case .pink: return "Pink"
        case .purple: return "Purple"
        case .red: return "Red"
        case .teal: return "Teal"
        case .orange: return "Orange"
        }
    }

    var uiColor: UIColor {
        switch self {
        case .blue: return .systemBlue
        case .green: return .systemGreen
        case .pink: return .systemPink
        case .purple: return .systemPurple
        case .red: return .systemRed
        case .teal: return .systemTeal
        case .orange: return .systemOrange
        }
    }
}

enum FeedBagAccentStorage {
    /// Widget / Live Activity: app group only (extension `UserDefaults.standard` is not the app’s).
    static func accentForLiveActivityUI() -> AppAccentColor {
        guard let raw = FeedBagGroup.defaults?.string(forKey: AppAccentColor.storageKey),
              let accent = AppAccentColor(rawValue: raw)
        else { return .blue }
        return accent
    }

    static func copyAccentToAppGroup(_ accent: AppAccentColor) {
        FeedBagGroup.defaults?.set(accent.rawValue, forKey: AppAccentColor.storageKey)
    }
}
