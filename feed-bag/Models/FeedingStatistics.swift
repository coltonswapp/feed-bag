//
//  FeedingStatistics.swift
//  feed-bag
//

import Foundation

/// Selected scope for dashboard aggregates and charts.
enum DashboardDateRange: Int, CaseIterable, Sendable {
    case today = 0
    case last7Days = 1
    case last30Days = 2
    case allTime = 3
    /// Current calendar week (locale week-of-year) containing `referenceDate`.
    case calendarWeek = 4

    var title: String {
        switch self {
        case .today: return "Today"
        case .last7Days: return "7 days"
        case .last30Days: return "30 days"
        case .allTime: return "All"
        case .calendarWeek: return "Week"
        }
    }

    /// Half-open `[start, end)` interval in the user calendar, except `allTime` which ends at end of today.
    func dateInterval(referenceDate: Date = Date(), calendar: Calendar = .current) -> DateInterval {
        let cal = calendar
        let dayStart = cal.startOfDay(for: referenceDate)
        guard let nextMidnight = cal.date(byAdding: .day, value: 1, to: dayStart) else {
            return DateInterval(start: referenceDate, end: referenceDate)
        }
        switch self {
        case .today:
            return DateInterval(start: dayStart, end: nextMidnight)
        case .last7Days:
            guard let start = cal.date(byAdding: .day, value: -6, to: dayStart) else {
                return DateInterval(start: dayStart, end: nextMidnight)
            }
            return DateInterval(start: start, end: nextMidnight)
        case .last30Days:
            guard let start = cal.date(byAdding: .day, value: -29, to: dayStart) else {
                return DateInterval(start: dayStart, end: nextMidnight)
            }
            return DateInterval(start: start, end: nextMidnight)
        case .allTime:
            // Start is refined in `make(logs:...)` using the oldest log so charts do not span empty history.
            return DateInterval(start: dayStart, end: nextMidnight)
        case .calendarWeek:
            if let week = cal.dateInterval(of: .weekOfYear, for: referenceDate) {
                return week
            }
            return DateInterval(start: dayStart, end: nextMidnight)
        }
    }
}

/// Aggregates and chart-ready series derived from `BabyLog` feeding entries.
struct FeedingStatistics: Equatable, Sendable {
    struct Summary: Equatable, Sendable {
        var sessionCount: Int
        /// Breast timer sessions (excludes bottle-only logs).
        var breastSessionCount: Int
        var bottleFeedCount: Int
        var totalBottleVolumeML: Double
        var totalDuration: TimeInterval
        var totalLeft: TimeInterval
        var totalRight: TimeInterval
        var longestSession: TimeInterval?
        var shortestSession: TimeInterval?
        var averageSession: TimeInterval?
        /// Mean left duration among sessions where left &gt; 0.
        var averageLeftWhenUsed: TimeInterval?
        /// Mean right duration among sessions where right &gt; 0.
        var averageRightWhenUsed: TimeInterval?
        var startsLeftFirst: Int
        var startsRightFirst: Int
        /// Left share of total time (left / (left+right)); nil if no time.
        var leftShareOfTotal: Double?
    }

    /// One stacked segment for Swift Charts (left or right for a session).
    struct SessionBarRow: Identifiable, Equatable, Sendable {
        var id: String { "\(sessionId)-\(side.rawValue)" }
        let sessionId: String
        let startTime: Date
        let side: BreastSide
        let duration: TimeInterval

        var durationMinutes: Double { duration / 60.0 }
        var sideLabel: String { side == .left ? "Left" : "Right" }
    }

    struct DailyPoint: Identifiable, Equatable, Sendable {
        var id: Date { dayStart }
        let dayStart: Date
        let totalMinutes: Double
        let feedCount: Int
        let avgMinutes: Double
    }

    /// One calendar day’s feeding session count (each log is one feed).
    struct DailyFeedCountPoint: Identifiable, Equatable, Sendable {
        var id: Date { dayStart }
        let dayStart: Date
        let feedCount: Int
    }

    /// Bottle-only logs for the session timeline chart (short bars; breast rows stay separate).
    struct BottleFeedBarRow: Identifiable, Equatable, Sendable {
        var id: String { logId }
        let logId: String
        let startTime: Date
        let volumeML: Double?
    }

    let range: DashboardDateRange
    /// Resolved calendar range used for filtering and daily bucketing (especially `allTime`, which starts at the oldest log day).
    let interval: DateInterval
    let summary: Summary
    let sessionBars: [SessionBarRow]
    let bottleFeedBars: [BottleFeedBarRow]
    let dailyTotals: [DailyPoint]
    let dailyFeedCounts: [DailyFeedCountPoint]

    /// Builds statistics for feedings with detail in `interval` (typically from `DashboardDateRange.dateInterval()`).
    static func make(
        logs: [BabyLog],
        range: DashboardDateRange,
        calendar: Calendar = .current,
        referenceDate: Date = Date()
    ) -> FeedingStatistics {
        let baseInterval = range.dateInterval(referenceDate: referenceDate, calendar: calendar)
        let interval: DateInterval
        if range == .allTime {
            let end = baseInterval.end
            if let oldest = logs.map(\.startDate).min() {
                let start = calendar.startOfDay(for: oldest)
                interval = DateInterval(start: start, end: end)
            } else {
                let dayStart = calendar.startOfDay(for: referenceDate)
                interval = DateInterval(start: dayStart, end: end)
            }
        } else {
            interval = baseInterval
        }
        let feedings = logs.compactMap { log -> BabyLog? in
            guard log.type == .feeding, log.feedingDetail != nil else { return nil }
            guard log.startDate >= interval.start, log.startDate < interval.end else { return nil }
            return log
        }
        .sorted { $0.startDate < $1.startDate }

        let breastLogs = feedings.filter { $0.feedingDetail?.sessionKind != .bottle }
        let bottleLogs = feedings.filter { $0.feedingDetail?.sessionKind == .bottle }

        let durations = breastLogs.compactMap(\.totalFeedingDuration).filter { $0 > 0 }

        let totalDuration = durations.reduce(0, +)
        var totalLeft: TimeInterval = 0
        var totalRight: TimeInterval = 0
        var startsLeft = 0
        var startsRight = 0

        for log in breastLogs {
            guard let d = log.feedingDetail else { continue }
            totalLeft += d.leftBreastDuration
            totalRight += d.rightBreastDuration
            switch d.startingSide {
            case .left: startsLeft += 1
            case .right: startsRight += 1
            }
        }

        let leftTotal = totalLeft + totalRight
        let leftShare: Double? = leftTotal > 0 ? totalLeft / leftTotal : nil

        let longest = durations.max()
        let shortest = durations.min()
        let average: TimeInterval? =
            durations.isEmpty ? nil : totalDuration / Double(durations.count)

        let leftWhenUsed = breastLogs.compactMap { log -> TimeInterval? in
            guard let d = log.feedingDetail, d.leftBreastDuration > 0 else { return nil }
            return d.leftBreastDuration
        }
        let rightWhenUsed = breastLogs.compactMap { log -> TimeInterval? in
            guard let d = log.feedingDetail, d.rightBreastDuration > 0 else { return nil }
            return d.rightBreastDuration
        }
        let avgLeftUsed: TimeInterval? = leftWhenUsed.isEmpty
            ? nil
            : leftWhenUsed.reduce(0, +) / Double(leftWhenUsed.count)
        let avgRightUsed: TimeInterval? = rightWhenUsed.isEmpty
            ? nil
            : rightWhenUsed.reduce(0, +) / Double(rightWhenUsed.count)

        let bottleMlTotal = bottleLogs.reduce(0.0) { acc, log in
            acc + (log.feedingDetail?.bottleVolumeML ?? 0)
        }

        let summary = Summary(
            sessionCount: feedings.count,
            breastSessionCount: breastLogs.count,
            bottleFeedCount: bottleLogs.count,
            totalBottleVolumeML: bottleMlTotal,
            totalDuration: totalDuration,
            totalLeft: totalLeft,
            totalRight: totalRight,
            longestSession: longest,
            shortestSession: shortest,
            averageSession: average,
            averageLeftWhenUsed: avgLeftUsed,
            averageRightWhenUsed: avgRightUsed,
            startsLeftFirst: startsLeft,
            startsRightFirst: startsRight,
            leftShareOfTotal: leftShare
        )

        var sessionRows: [SessionBarRow] = []
        sessionRows.reserveCapacity(breastLogs.count * 2)
        for log in breastLogs {
            guard let d = log.feedingDetail else { continue }
            if d.leftBreastDuration > 0 {
                sessionRows.append(
                    SessionBarRow(
                        sessionId: log.id,
                        startTime: log.startDate,
                        side: .left,
                        duration: d.leftBreastDuration))
            }
            if d.rightBreastDuration > 0 {
                sessionRows.append(
                    SessionBarRow(
                        sessionId: log.id,
                        startTime: log.startDate,
                        side: .right,
                        duration: d.rightBreastDuration))
            }
        }

        let dailyTotals = Self.dailyTotals(feedings: breastLogs, calendar: calendar, interval: interval)
        let dailyFeedCounts = Self.dailyFeedCounts(feedings: feedings, calendar: calendar, interval: interval)

        let bottleFeedBars = bottleLogs.map { log in
            BottleFeedBarRow(
                logId: log.id,
                startTime: log.startDate,
                volumeML: log.feedingDetail?.bottleVolumeML)
        }
        .sorted { $0.startTime < $1.startTime }

        return FeedingStatistics(
            range: range,
            interval: interval,
            summary: summary,
            sessionBars: sessionRows,
            bottleFeedBars: bottleFeedBars,
            dailyTotals: dailyTotals,
            dailyFeedCounts: dailyFeedCounts
        )
    }

    private static func dailyFeedCounts(
        feedings: [BabyLog],
        calendar: Calendar,
        interval: DateInterval
    ) -> [DailyFeedCountPoint] {
        var counts: [Date: Int] = [:]
        for log in feedings {
            let day = calendar.startOfDay(for: log.startDate)
            counts[day, default: 0] += 1
        }
        var days: [Date] = []
        var d = calendar.startOfDay(for: interval.start)
        let endDay = calendar.startOfDay(for: interval.end.addingTimeInterval(-1))
        while d <= endDay {
            days.append(d)
            guard let next = calendar.date(byAdding: .day, value: 1, to: d) else { break }
            d = next
        }
        return days.map { day in
            DailyFeedCountPoint(dayStart: day, feedCount: counts[day] ?? 0)
        }
    }

    private static func dailyTotals(
        feedings: [BabyLog],
        calendar: Calendar,
        interval: DateInterval
    ) -> [DailyPoint] {
        var byDay: [Date: TimeInterval] = [:]
        var countByDay: [Date: Int] = [:]
        for log in feedings {
            let day = calendar.startOfDay(for: log.startDate)
            guard let total = log.totalFeedingDuration, total > 0 else { continue }
            byDay[day, default: 0] += total
            countByDay[day, default: 0] += 1
        }
        var days: [Date] = []
        var d = calendar.startOfDay(for: interval.start)
        let endDay = calendar.startOfDay(for: interval.end.addingTimeInterval(-1))
        while d <= endDay {
            days.append(d)
            guard let next = calendar.date(byAdding: .day, value: 1, to: d) else { break }
            d = next
        }
        return days.map { day in
            let total = byDay[day] ?? 0
            let count = countByDay[day] ?? 0
            let avg = count > 0 ? (total / Double(count)) / 60.0 : 0
            return DailyPoint(dayStart: day, totalMinutes: total / 60.0, feedCount: count, avgMinutes: avg)
        }
    }
}
