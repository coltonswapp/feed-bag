//
//  FeedBagWidgetReload.swift
//  Shared: app + widget extension — request timeline reload after log / session changes.
//

import Foundation
import WidgetKit

public enum FeedBagWidgetConfiguration {
    /// Must match `FeedBagFeedingWidget`’s `kind`.
    public static let feedingWidgetKind = "FeedBagFeedingWidget"

    public static func reloadFeedingWidgetTimelines() {
        WidgetCenter.shared.reloadTimelines(ofKind: feedingWidgetKind)
    }
}
