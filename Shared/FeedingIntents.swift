//
//  FeedingIntents.swift
//  Shared: app + widget — Live Activity controls run in the app process when using LiveActivityIntent.
//

import AppIntents
import Foundation

struct StartLeftFeedIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Start left" }
    static var description = IntentDescription("Begin a feeding on the left side")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        try await FeedBagLiveActivityHelper.start(side: .left)
        return .result()
    }
}

struct StartRightFeedIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Start right" }
    static var description = IntentDescription("Begin a feeding on the right side")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        try await FeedBagLiveActivityHelper.start(side: .right)
        return .result()
    }
}

struct ToggleBreastSideIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Switch side" }
    static var description = IntentDescription("Toggle active breast")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        try await FeedBagLiveActivityHelper.toggleSide()
        return .result()
    }
}

struct PauseFeedingIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Pause feeding" }
    static var description = IntentDescription("Pause the feeding timer")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        try await FeedBagLiveActivityHelper.pause()
        return .result()
    }
}

struct ResumeFeedingIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "Resume feeding" }
    static var description = IntentDescription("Resume the feeding timer")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        try await FeedBagLiveActivityHelper.resume()
        return .result()
    }
}

struct EndFeedingIntent: LiveActivityIntent {
    static var title: LocalizedStringResource { "End feeding" }
    static var description = IntentDescription("Save feeding and stop timer")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult {
        try await FeedBagLiveActivityHelper.end()
        return .result()
    }
}
