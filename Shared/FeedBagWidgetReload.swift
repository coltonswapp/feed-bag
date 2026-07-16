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
        let kind = feedingWidgetKind
        let blast: () -> Void = {
            WidgetCenter.shared.reloadAllTimelines()
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
        }
        if Thread.isMainThread {
            blast()
        } else {
            DispatchQueue.main.async(execute: blast)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: blast)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65, execute: blast)
    }
}
