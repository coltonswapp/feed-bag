//
//  AppHaptics.swift
//  feed-bag
//

import UIKit

enum AppHaptics {
    static func light() {
        HapticsHelper.lightHaptic()
    }

    static func superLight() {
        HapticsHelper.superLightHaptic()
    }

    static func success() {
        HapticsHelper.successHaptic()
    }
}
