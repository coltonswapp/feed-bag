//
//  AppAccentUIKit.swift
//  feed-bag
//

import UIKit

extension Notification.Name {
    static let appAccentColorDidChange = Notification.Name("feedbag.appAccentColorDidChange")
    static let feedBagFeedingPreferencesDidChange =
        Notification.Name("feedbag.feedBagFeedingPreferencesDidChange")
    static let logListStyleDidChange = Notification.Name("feedbag.logListStyleDidChange")
}

extension AppAccentColor {
    func gradientAccentResolved(with traitCollection: UITraitCollection) -> UIColor {
        uiColor.resolvedColor(with: traitCollection)
    }

    func gradientDarkTopResolved(with traitCollection: UITraitCollection) -> UIColor {
        let accent = gradientAccentResolved(with: traitCollection)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard accent.getHue(&h, saturation: &s, brightness: &b, alpha: &a) else {
            return UIColor(red: 26 / 255, green: 23 / 255, blue: 7 / 255, alpha: 1)
        }
        return UIColor(
            hue: h,
            saturation: min(s * 0.88, 1),
            brightness: max(b * 0.1, 0.04),
            alpha: 1
        )
    }
}

enum AppAppearance {
    static func applySavedAccentToAllWindows() {
        let color = UserSettings.accentColor.uiColor
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.tintColor = color
            }
        }
    }
}
