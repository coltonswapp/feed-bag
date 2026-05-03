//
//  DiaperStatistics.swift
//  feed-bag
//

import Foundation

/// Aggregates and chart-ready series derived from `BabyLog` diaper entries.
struct DiaperStatistics: Equatable, Sendable {
    struct Summary: Equatable, Sendable {
        var totalCount: Int
        var wetCount: Int
        var dirtyCount: Int
        var bothCount: Int
    }

    /// One row per diaper log for time-of-day charts.
    struct DiaperEventRow: Identifiable, Equatable, Sendable {
        var id: String { logId }
        let logId: String
        let startTime: Date
        let diaperType: DiaperType

        var typeLabel: String {
            switch diaperType {
            case .wet: return "Wet"
            case .dirty: return "Dirty"
            case .both: return "Both"
            }
        }
    }

    struct DailyDiaperCountPoint: Identifiable, Equatable, Sendable {
        var id: Date { dayStart }
        let dayStart: Date
        let diaperCount: Int
    }

    let range: DashboardDateRange
    let interval: DateInterval
    let summary: Summary
    let eventRows: [DiaperEventRow]
    let dailyDiaperCounts: [DailyDiaperCountPoint]

    static func make(
        logs: [BabyLog],
        range: DashboardDateRange,
        calendar: Calendar = .current,
        referenceDate: Date = Date()
    ) -> DiaperStatistics {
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

        let diapers = logs.compactMap { log -> BabyLog? in
            guard log.type == .diaper, log.diaperDetail != nil else { return nil }
            guard log.startDate >= interval.start, log.startDate < interval.end else { return nil }
            return log
        }
        .sorted { $0.startDate < $1.startDate }

        var wet = 0
        var dirty = 0
        var both = 0
        for log in diapers {
            guard let t = log.diaperDetail?.type else { continue }
            switch t {
            case .wet: wet += 1
            case .dirty: dirty += 1
            case .both: both += 1
            }
        }

        let summary = Summary(
            totalCount: diapers.count,
            wetCount: wet,
            dirtyCount: dirty,
            bothCount: both
        )

        let eventRows: [DiaperEventRow] = diapers.compactMap { log in
            guard let t = log.diaperDetail?.type else { return nil }
            return DiaperEventRow(logId: log.id, startTime: log.startDate, diaperType: t)
        }

        let dailyDiaperCounts = Self.dailyDiaperCounts(diapers: diapers, calendar: calendar, interval: interval)

        return DiaperStatistics(
            range: range,
            interval: interval,
            summary: summary,
            eventRows: eventRows,
            dailyDiaperCounts: dailyDiaperCounts
        )
    }

    private static func dailyDiaperCounts(
        diapers: [BabyLog],
        calendar: Calendar,
        interval: DateInterval
    ) -> [DailyDiaperCountPoint] {
        var counts: [Date: Int] = [:]
        for log in diapers {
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
            DailyDiaperCountPoint(dayStart: day, diaperCount: counts[day] ?? 0)
        }
    }
}
