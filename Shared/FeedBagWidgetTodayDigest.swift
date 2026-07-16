//
//  FeedBagWidgetTodayDigest.swift
//  Shared: app + widget — compact “today so far” stats for wider home widgets.
//

import Foundation

/// Three labeled values + normalized bar fills for a simple metrics strip (`0...1`).
public struct FeedBagWidgetTodayDigest: Sendable, Equatable {
    public struct Metric: Sendable, Equatable {
        public let label: String
        public let valueText: String
        /// Horizontal bar proportion (already clamped).
        public let fill: Double

        nonisolated public init(label: String, valueText: String, fill: Double) {
            self.label = label
            self.valueText = valueText
            self.fill = fill
        }
    }

    public let feeds: Metric
    public let breastAvg: Metric
    /// Combined breast-side time logged today (`left + right` per session).
    public let nursingTotal: Metric

    nonisolated public init(feeds: Metric, breastAvg: Metric, nursingTotal: Metric) {
        self.feeds = feeds
        self.breastAvg = breastAvg
        self.nursingTotal = nursingTotal
    }

    nonisolated public static func make(
        logs: [BabyLog],
        referenceDate: Date,
        calendar: Calendar = .current
    ) -> FeedBagWidgetTodayDigest? {
        guard !logs.filter({ $0.type == .feeding }).isEmpty else { return nil }

        let interval = Self.calendarDayInterval(containing: referenceDate, calendar: calendar)
        let feedings = logs.filter { log in
            guard log.type == .feeding, log.feedingDetail != nil else { return false }
            return log.startDate >= interval.start && log.startDate < interval.end
        }

        let sessionCount = feedings.count

        let breastLogs = feedings.filter { $0.feedingDetail?.sessionKind != .bottle }

        let durations = breastLogs.compactMap { log -> TimeInterval? in
            guard let t = log.totalFeedingDuration, t > 0 else { return nil }
            return t
        }
        let avgSeconds: Double? = durations.isEmpty
            ? nil
            : durations.reduce(0, +) / Double(durations.count)

        let totalNursingSeconds = breastLogs.reduce(0.0) { acc, log in
            guard let d = log.feedingDetail else { return acc }
            return acc + d.leftBreastDuration + d.rightBreastDuration
        }
        let totalNursingComparable = totalNursingSeconds > 0 ? totalNursingSeconds : 0

        let feedsFill = Self.clampedFill(Double(sessionCount), cap: Self.feedSessionsBarCap)
        let avgFill: Double = {
            guard let avg = avgSeconds else { return 0 }
            return Self.clampedFill(avg, cap: Self.avgBreastSecondsCap)
        }()
        let nursingFill = Self.clampedFill(totalNursingComparable, cap: Self.nursingTotalSecondsCap)

        func formatAvg(_ secs: Double) -> String {
            Self.formatShortMinutes(fromSeconds: secs)
        }

        func formatSum(_ secs: Double) -> String {
            Self.formatSummaryDuration(fromSeconds: secs)
        }

        let nursingDisplay: String = {
            if totalNursingSeconds <= 0 { return "—" }
            return formatSum(totalNursingSeconds)
        }()

        return FeedBagWidgetTodayDigest(
            feeds: Metric(label: "Feeds", valueText: "\(sessionCount)", fill: feedsFill),
            breastAvg: Metric(
                label: "Breast avg",
                valueText: avgSeconds.map { formatAvg($0) } ?? "—",
                fill: avgFill),
            nursingTotal: Metric(
                label: "Nursing",
                valueText: nursingDisplay,
                fill: nursingFill)
        )
    }

    nonisolated private static let feedSessionsBarCap: Double = 12
    /// Bar hits full width at ~5h total nursing logged today.
    nonisolated private static let nursingTotalSecondsCap: Double = 5 * 3600
    /// Bar hits full width at ~45 min average breast session.
    nonisolated private static let avgBreastSecondsCap: Double = 45 * 60

    nonisolated private static func clampedFill(_ raw: Double, cap: Double) -> Double {
        guard cap > 0 else { return 0 }
        return min(1, max(0, raw / cap))
    }

    nonisolated private static func calendarDayInterval(containing reference: Date, calendar: Calendar) -> DateInterval {
        let dayStart = calendar.startOfDay(for: reference)
        guard let next = calendar.date(byAdding: .day, value: 1, to: dayStart) else {
            return DateInterval(start: dayStart, end: dayStart.addingTimeInterval(86_400))
        }
        return DateInterval(start: dayStart, end: next)
    }

    nonisolated private static func formatSummaryDuration(fromSeconds seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded())
        let h = s / 3600
        let m = (s % 3600) / 60
        if h > 0 { return "~\(h)h \(m)m" }
        if m >= 1 { return "~\(m)m" }
        return "<1m"
    }

    nonisolated private static func formatShortMinutes(fromSeconds seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded())
        let h = s / 3600
        let m = (s % 3600) / 60
        if h > 0 {
            if m > 0 { return "~\(h)h \(m)m" }
            return "~\(h)h"
        }
        if m >= 1 { return "~\(m)m" }
        return "<1m"
    }
}
