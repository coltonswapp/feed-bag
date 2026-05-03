//
//  FeedBagWidgetsBundle.swift
//  FeedBagWidgetsExtension
//

import SwiftUI
import WidgetKit

@main
struct FeedBagWidgetsBundle: WidgetBundle {
    var body: some Widget {
        FeedBagLiveActivityWidget()
        FeedBagFeedingWidget()
    }
}
