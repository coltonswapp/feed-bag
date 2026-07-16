//
//  FeedBagShared.swift
//  Shared between feed-bag app and FeedBagWidgets extension (ActivityKit + enums).
//

import ActivityKit
import Foundation

// MARK: - Deep links (Live Activity / lock screen tap → main app)

public enum FeedBagDeepLink {
    /// Scheme for deep links and widget `widgetURL` (e.g. `feedbag://`).
    public static let urlScheme = "feedbag"
    public static let activeFeedingHost = "active-feeding"
    /// Used by the home widget B button to jump straight into the bottle entry sheet.
    public static let addBottleHost = "add-bottle"

    /// Opens the in-app feeding sheet when a session is active (used by Live Activity `widgetURL`).
    public static var openActiveFeeding: URL {
        URL(string: "\(urlScheme)://\(activeFeedingHost)")!
    }

    /// Opens the bottle entry sheet directly (used by widget B quick-add button).
    public static var openAddBottle: URL {
        URL(string: "\(urlScheme)://\(addBottleHost)")!
    }

    public static func matchesOpenActiveFeeding(_ url: URL) -> Bool {
        url.scheme?.caseInsensitiveCompare(urlScheme) == .orderedSame
            && url.host?.caseInsensitiveCompare(activeFeedingHost) == .orderedSame
    }

    public static func matchesOpenAddBottle(_ url: URL) -> Bool {
        url.scheme?.caseInsensitiveCompare(urlScheme) == .orderedSame
            && url.host?.caseInsensitiveCompare(addBottleHost) == .orderedSame
    }
}

public struct FeedingActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var currentSide: BreastSide
        public var feedingStartTime: Date
        public var leftDuration: TimeInterval
        public var rightDuration: TimeInterval
        /// Start time of the current `currentSide` segment (for accurate toggles).
        public var sideStartedAt: Date
        public var startingSide: BreastSide
        public var isActive: Bool
        /// Completed time on each side; the running segment for `currentSide` starts at `sideStartedAt`.
        public var isPaused: Bool
        /// When idle, time the last feeding session ended (for "Fed X ago").
        public var lastFeedEndedAt: Date?
        /// When idle, combined left+right duration of that session (seconds).
        public var lastFeedTotalDuration: TimeInterval?
        /// When idle, which breast the last session **started** on (for quick reference).
        public var lastFeedStartingSide: BreastSide?

        public init(
            currentSide: BreastSide,
            feedingStartTime: Date,
            leftDuration: TimeInterval,
            rightDuration: TimeInterval,
            sideStartedAt: Date,
            startingSide: BreastSide,
            isActive: Bool,
            isPaused: Bool = false,
            lastFeedEndedAt: Date? = nil,
            lastFeedTotalDuration: TimeInterval? = nil,
            lastFeedStartingSide: BreastSide? = nil
        ) {
            self.currentSide = currentSide
            self.feedingStartTime = feedingStartTime
            self.leftDuration = leftDuration
            self.rightDuration = rightDuration
            self.sideStartedAt = sideStartedAt
            self.startingSide = startingSide
            self.isActive = isActive
            self.isPaused = isPaused
            self.lastFeedEndedAt = lastFeedEndedAt
            self.lastFeedTotalDuration = lastFeedTotalDuration
            self.lastFeedStartingSide = lastFeedStartingSide
        }

        private enum CodingKeys: String, CodingKey {
            case currentSide, feedingStartTime, leftDuration, rightDuration, sideStartedAt, startingSide
            case isActive, isPaused, lastFeedEndedAt, lastFeedTotalDuration, lastFeedStartingSide
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            currentSide = try c.decode(BreastSide.self, forKey: .currentSide)
            feedingStartTime = try c.decode(Date.self, forKey: .feedingStartTime)
            leftDuration = try c.decode(TimeInterval.self, forKey: .leftDuration)
            rightDuration = try c.decode(TimeInterval.self, forKey: .rightDuration)
            sideStartedAt = try c.decode(Date.self, forKey: .sideStartedAt)
            startingSide = try c.decode(BreastSide.self, forKey: .startingSide)
            isActive = try c.decode(Bool.self, forKey: .isActive)
            isPaused = try c.decodeIfPresent(Bool.self, forKey: .isPaused) ?? false
            lastFeedEndedAt = try c.decodeIfPresent(Date.self, forKey: .lastFeedEndedAt)
            lastFeedTotalDuration = try c.decodeIfPresent(TimeInterval.self, forKey: .lastFeedTotalDuration)
            lastFeedStartingSide = try c.decodeIfPresent(BreastSide.self, forKey: .lastFeedStartingSide)
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(currentSide, forKey: .currentSide)
            try c.encode(feedingStartTime, forKey: .feedingStartTime)
            try c.encode(leftDuration, forKey: .leftDuration)
            try c.encode(rightDuration, forKey: .rightDuration)
            try c.encode(sideStartedAt, forKey: .sideStartedAt)
            try c.encode(startingSide, forKey: .startingSide)
            try c.encode(isActive, forKey: .isActive)
            try c.encode(isPaused, forKey: .isPaused)
            try c.encodeIfPresent(lastFeedEndedAt, forKey: .lastFeedEndedAt)
            try c.encodeIfPresent(lastFeedTotalDuration, forKey: .lastFeedTotalDuration)
            try c.encodeIfPresent(lastFeedStartingSide, forKey: .lastFeedStartingSide)
        }
    }

    public var babyName: String

    public init(babyName: String) {
        self.babyName = babyName
    }
}
