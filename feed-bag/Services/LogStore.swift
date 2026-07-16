//
//  LogStore.swift
//  feed-bag
//

import Foundation
import os

extension Notification.Name {
    static let logsDidChange = Notification.Name("feedbag.logsDidChange")
}

@MainActor
final class LogStore {
    static let shared = LogStore()

    private let fileName = "baby_logs.json"
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private(set) var logs: [BabyLog] = []

    private var fileURL: URL {
        if let group = AppGroup.containerURL {
            return group.appendingPathComponent(fileName, isDirectory: false)
        }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent(fileName, isDirectory: false)
    }

    private init() {
        load()
        reconcileDebugSampleDataIfNeeded()
    }

    /// After launch, re-install debug samples if the flag is on but stored logs / id list are out of sync.
    private func reconcileDebugSampleDataIfNeeded() {
        guard UserSettings.debugDataEnabled else { return }
        let ids = UserSettings.debugSampleLogIds
        if ids.isEmpty && logs.isEmpty {
            applyDebugSampleData(enabled: true)
            return
        }
        guard !ids.isEmpty else { return }
        let idSet = Set(logs.map(\.id))
        if ids.contains(where: { !idSet.contains($0) }) {
            applyDebugSampleData(enabled: true)
        }
    }

    /// Call when returning to foreground (e.g. after extension appended a log).
    func reloadFromDisk() {
        load()
        NotificationCenter.default.post(name: .logsDidChange, object: nil)
    }

    func load() {
        migrateLegacyDocumentsLogIntoAppGroupIfNeeded()
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            logs = []
            return
        }
        do {
            let data = try Data(contentsOf: fileURL)
            logs = try decoder.decode([BabyLog].self, from: data)
            sortLogs()
        } catch {
            logs = []
        }
    }

    private func persist() {
        migrateLegacyDocumentsLogIntoAppGroupIfNeeded()
        let groupPath = AppGroup.containerURL?.path ?? "(nil)"
        do {
            let data = try encoder.encode(logs)
            try data.write(to: fileURL, options: [.atomic])
            if AppGroup.containerURL != nil,
                let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            {
                let docCopy = docs.appendingPathComponent(fileName, isDirectory: false)
                try data.write(to: docCopy, options: [.atomic])
            }
            let latest = logs.first
            let kindStr: String =
                latest?.feedingDetail.flatMap {
                    sessionKindSummary($0.sessionKind)
                } ?? "(no detail)"
            let ml = latest?.feedingDetail?.bottleVolumeML
            FeedBagDiag.log.info(
                "persist logs.json path=\(self.fileURL.path) appGroupContainer=\(groupPath) bytes=\(data.count) logCount=\(self.logs.count) latestKind=\(kindStr) latestStart=\(String(describing: latest?.startDate)) bottleML=\(String(describing: ml))"
            )
            FeedBagWidgetSyncMarkers.noteLogsPersisted(logCount: self.logs.count, logsFilePath: self.fileURL.path)
            FeedBagWidgetSyncMarkers.synchronizeSuiteForCrossProcessReads()
        } catch {
            FeedBagDiag.log.error(
                "persist FAILED path=\(self.fileURL.path) appGroupContainer=\(groupPath) error=\(String(describing: error))"
            )
        }
        NotificationCenter.default.post(name: .logsDidChange, object: nil)
        // Widget reads `baby_logs.json` from the app group — reload timelines so deletes/edits show immediately
        // (not only when `LiveActivityManager` has registered its observer).
        FeedBagWidgetConfiguration.reloadFeedingWidgetTimelines()
    }

    /// Log-friendly subtype for diagnostics.
    private func sessionKindSummary(_ kind: FeedingSessionKind) -> String {
        switch kind {
        case .breast: return "breast"
        case .bottle: return "bottle"
        }
    }

    private func sortLogs() {
        logs.sort { $0.startDate > $1.startDate }
    }

    /// Widgets and extensions only read `baby_logs.json` in the app group. If an older build (or a mis-signed run)
    /// wrote logs under Documents while a stale copy lived in the group, merge forward so the widget sees fresh data.
    private func migrateLegacyDocumentsLogIntoAppGroupIfNeeded() {
        guard let group = AppGroup.containerURL else { return }
        let dest = group.appendingPathComponent(fileName, isDirectory: false)
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return
        }
        let src = docs.appendingPathComponent(fileName, isDirectory: false)
        guard FileManager.default.fileExists(atPath: src.path) else { return }

        if !FileManager.default.fileExists(atPath: dest.path) {
            try? FileManager.default.copyItem(at: src, to: dest)
            return
        }
        guard let srcDate = try? FileManager.default.attributesOfItem(atPath: src.path)[.modificationDate]
            as? Date,
            let destDate = try? FileManager.default.attributesOfItem(atPath: dest.path)[.modificationDate]
                as? Date,
            srcDate > destDate
        else { return }
        try? FileManager.default.removeItem(at: dest)
        try? FileManager.default.copyItem(at: src, to: dest)
    }

    func allLogs() -> [BabyLog] {
        logs
    }

    /// Logs whose `startDate` falls on the same calendar day as `date`, newest first.
    func logs(for date: Date) -> [BabyLog] {
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: date)
        guard let dayEnd = cal.date(byAdding: .day, value: 1, to: dayStart) else { return [] }
        return logs
            .filter { $0.startDate >= dayStart && $0.startDate < dayEnd }
            .sorted { $0.startDate > $1.startDate }
    }

    /// Distinct calendar days that have logs in `interval`, newest first.
    func daySections(inRange interval: DateInterval) -> [Date] {
        let cal = Calendar.current
        let startBound = cal.startOfDay(for: interval.start)
        let endBound = cal.startOfDay(for: interval.end)
        var seen: Set<Date> = []
        var ordered: [Date] = []
        for log in logs {
            let day = cal.startOfDay(for: log.startDate)
            guard day >= startBound && day <= endBound else { continue }
            if seen.insert(day).inserted {
                ordered.append(day)
            }
        }
        ordered.sort { $0 > $1 }
        if ordered.isEmpty {
            return [cal.startOfDay(for: Date())]
        }
        return ordered
    }

    /// All day starts from range start through end (for empty calendar), newest first.
    func allDaysInRange(_ interval: DateInterval) -> [Date] {
        let cal = Calendar.current
        var d = cal.startOfDay(for: interval.end)
        let startBound = cal.startOfDay(for: interval.start)
        var days: [Date] = []
        while d >= startBound {
            days.append(d)
            guard let prev = cal.date(byAdding: .day, value: -1, to: d) else { break }
            d = prev
        }
        return days
    }

    func add(_ log: BabyLog) {
        logs.append(log)
        sortLogs()
        persist()
    }

    func update(_ log: BabyLog) {
        guard let i = logs.firstIndex(where: { $0.id == log.id }) else { return }
        logs[i] = log
        sortLogs()
        persist()
    }

    func delete(id: String) {
        logs.removeAll { $0.id == id }
        persist()
    }

    /// Most recent feeding by completed `feedingEndedAt`; falls back to newest feeding start.
    func mostRecentFeeding() -> BabyLog? {
        let feedings = logs.filter { $0.type == .feeding }
        guard !feedings.isEmpty else { return nil }
        return feedings.max(by: { a, b in
            let ae = a.feedingEndedAt ?? a.startDate
            let be = b.feedingEndedAt ?? b.startDate
            return ae < be
        })
    }

    func calendarDateRange() -> DateInterval {
        let cal = Calendar.current
        let now = Date()
        let end = cal.endOfDay(for: now)
        if let oldest = logs.map(\.startDate).min() {
            let start = min(cal.startOfDay(for: oldest), cal.date(byAdding: .day, value: -7, to: cal.startOfDay(for: now))!)
            return DateInterval(start: start, end: end)
        }
        let start = cal.date(byAdding: .day, value: -7, to: cal.startOfDay(for: now))!
        return DateInterval(start: start, end: end)
    }

    /// Calendar week starts (Sunday/Monday per locale) for which at least one log exists.
    func weekStartsWithData(calendar: Calendar = .current) -> Set<Date> {
        var result: Set<Date> = []
        for log in logs {
            if let ws = calendar.dateInterval(of: .weekOfYear, for: log.startDate)?.start {
                result.insert(ws)
            }
        }
        return result
    }

    func sessionEventsBucketed() -> [Date: [SessionEvent]] {
        var dict: [Date: [SessionEvent]] = [:]
        for log in logs {
            let key = Calendar.current.startOfDay(for: log.startDate)
            dict[key, default: []].append(log.asSessionEvent)
        }
        return dict
    }

    // MARK: - Debug sample data (removable; ids tracked in `UserSettings`)

    func applyDebugSampleData(enabled: Bool) {
        if !enabled {
            let ids = UserSettings.debugSampleLogIds
            for id in ids {
                logs.removeAll { $0.id == id }
            }
            UserSettings.debugSampleLogIds = []
            sortLogs()
            persist()
            return
        }

        for id in UserSettings.debugSampleLogIds {
            logs.removeAll { $0.id == id }
        }
        UserSettings.debugSampleLogIds = []

        let newSamples = Self.makeDebugSampleLogs(
            referenceDate: Date(),
            rngSeed: UInt64.random(in: .min ... .max))
        var ids: [String] = []
        for log in newSamples {
            logs.append(log)
            ids.append(log.id)
        }
        UserSettings.debugSampleLogIds = ids
        sortLogs()
        persist()
    }

    private static func makeDebugSampleLogs(referenceDate now: Date, rngSeed: UInt64) -> [BabyLog] {
        var rng = SplitMix64(seed: rngSeed)
        var samples: [BabyLog] = []
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: now)

        for dayOffset in -55...0 {
            let dayStart = cal.date(byAdding: .day, value: dayOffset, to: todayStart)!
            let nFeedings = Int.random(in: 9...12, using: &rng)
            let nDiapers = Int.random(in: 6...10, using: &rng)
            let feedingTimes = feedingTimesForDay(dayStart: dayStart, count: nFeedings, rng: &rng)
            let diaperTimes = diaperTimesForDay(dayStart: dayStart, count: nDiapers, rng: &rng)
            for t in feedingTimes {
                if Int.random(in: 0..<100, using: &rng) < 18 {
                    samples.append(makeSampleBottle(at: t, rng: &rng))
                } else {
                    samples.append(makeSampleFeeding(at: t, rng: &rng))
                }
            }
            for t in diaperTimes {
                samples.append(makeSampleDiaper(at: t, rng: &rng))
            }
            if dayOffset == -3 {
                let bathHour = cal.date(byAdding: .hour, value: 19, to: dayStart)!
                let bathStart = bathHour.addingTimeInterval(Double.random(in: 0..<(45 * 60), using: &rng))
                samples.append(BabyLog(
                    type: .bath,
                    startDate: bathStart,
                    notes: "Quick rinse"
                ))
            }
        }

        return Self.staggerFeedingLogsToRemoveOverlap(samples)
    }

    /// Ensures no two feedings overlap in time (shift later sessions forward). Per calendar day.
    private static func staggerFeedingLogsToRemoveOverlap(_ logs: [BabyLog]) -> [BabyLog] {
        let cal = Calendar.current
        var byDay: [Date: [BabyLog]] = [:]
        var other: [BabyLog] = []
        for log in logs {
            if log.type == .feeding {
                let d = cal.startOfDay(for: log.startDate)
                byDay[d, default: []].append(log)
            } else {
                other.append(log)
            }
        }
        var out = other
        for (dayStart, dayFeedings) in byDay {
            let sorted = dayFeedings.sorted { $0.startDate < $1.startDate }
            out.append(contentsOf: staggerFeedingsInSameDay(sorted, dayStart: dayStart, calendar: cal))
        }
        return out
    }

    private static func staggerFeedingsInSameDay(
        _ sorted: [BabyLog],
        dayStart: Date,
        calendar: Calendar
    ) -> [BabyLog] {
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return sorted }
        let minGap: TimeInterval = 120
        var result: [BabyLog] = []
        var previousEnd: Date?
        for var log in sorted {
            let rawDuration = (log.endDate ?? log.startDate).timeIntervalSince(log.startDate)
            let duration = max(60, rawDuration)
            var start = log.startDate
            if let prevEnd = previousEnd {
                let minStart = prevEnd.addingTimeInterval(minGap)
                if start < minStart { start = minStart }
            }
            var end = start.addingTimeInterval(duration)
            if end > dayEnd {
                start = dayEnd.addingTimeInterval(-duration)
                if let prevEnd = previousEnd, start < prevEnd.addingTimeInterval(minGap) {
                    start = prevEnd.addingTimeInterval(minGap)
                }
                end = min(start.addingTimeInterval(duration), dayEnd)
            }
            log.startDate = start
            log.endDate = end
            if var d = log.feedingDetail {
                d.startTime = start
                d.endTime = end
                log.feedingDetail = d
            }
            result.append(log)
            previousEnd = end
        }
        return result
    }

    /// Deterministic PRNG from `rngSeed` so each `applyDebugSampleData(enabled: true)` run can vary counts/times.
    private struct SplitMix64: RandomNumberGenerator {
        private var state: UInt64
        init(seed: UInt64) { state = seed }
        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }

    /// ~5:30am–11:15pm, one feeding per bucket with jitter (cluster-feeding-ish density).
    private static func feedingTimesForDay(dayStart: Date, count: Int, rng: inout SplitMix64) -> [Date] {
        guard count > 0 else { return [] }
        let windowStart = dayStart.addingTimeInterval(5.5 * 3600)
        let windowEnd = dayStart.addingTimeInterval(23.25 * 3600)
        let span = windowEnd.timeIntervalSince(windowStart)
        let bucket = span / Double(count)
        var times: [Date] = []
        for i in 0..<count {
            let jitter = Double.random(in: 0..<0.85, using: &rng) * bucket
            times.append(windowStart.addingTimeInterval(Double(i) * bucket + jitter))
        }
        return times.sorted()
    }

    /// Spreads diapers through the waking day; interleaves naturally with feedings when sorted by time.
    private static func diaperTimesForDay(dayStart: Date, count: Int, rng: inout SplitMix64) -> [Date] {
        guard count > 0 else { return [] }
        let wStart = dayStart.addingTimeInterval(5 * 3600)
        let wEnd = dayStart.addingTimeInterval(23.5 * 3600)
        let span = wEnd.timeIntervalSince(wStart)
        let seg = span / Double(count)
        var out: [Date] = []
        for i in 0..<count {
            let jitter = Double.random(in: 0..<0.75, using: &rng) * seg
            out.append(wStart.addingTimeInterval(Double(i) * seg + jitter))
        }
        return out.sorted()
    }

    private static func makeSampleFeeding(at start: Date, rng: inout SplitMix64) -> BabyLog {
        let totalSec = Double.random(in: (10 * 60)...(28 * 60), using: &rng)
        let leftShare = Double.random(in: 0.25...0.75, using: &rng)
        var left = totalSec * leftShare
        var right = totalSec - left
        left = Double(Int(left / 30) * 30)
        right = Double(Int(right / 30) * 30)
        if left + right < 5 * 60 {
            left = totalSec / 2
            right = totalSec - left
        }
        let starting: BreastSide = Bool.random(using: &rng) ? .left : .right
        let end = start.addingTimeInterval(totalSec)
        return BabyLog(
            type: .feeding,
            startDate: start,
            endDate: end,
            feedingDetail: FeedingDetail(
                startTime: start,
                endTime: end,
                leftBreastDuration: left,
                rightBreastDuration: right,
                startingSide: starting,
                currentSide: starting
            )
        )
    }

    private static func makeSampleBottle(at start: Date, rng: inout SplitMix64) -> BabyLog {
        let ml = Double([60, 90, 120, 150, 180, 210].randomElement(using: &rng)!)
        let liquid = BottleLiquidKind.allCases.randomElement(using: &rng)!
        let detail = FeedingDetail(
            startTime: start,
            endTime: start,
            leftBreastDuration: 0,
            rightBreastDuration: 0,
            startingSide: .left,
            currentSide: .left,
            sessionKind: .bottle,
            bottleVolumeML: ml,
            bottleLiquidKind: liquid
        )
        return BabyLog(
            type: .feeding,
            startDate: start,
            endDate: start,
            feedingDetail: detail
        )
    }

    private static func makeSampleDiaper(at start: Date, rng: inout SplitMix64) -> BabyLog {
        let roll = Int.random(in: 0..<100, using: &rng)
        let kind: DiaperType
        switch roll {
        case 0..<52: kind = .wet
        case 52..<82: kind = .dirty
        default: kind = .both
        }
        let note: String?
        switch Int.random(in: 0..<8, using: &rng) {
        case 0: note = "Lots of giggles today."
        case 1: note = "Blowout — outfit change."
        default: note = nil
        }
        return BabyLog(
            type: .diaper,
            startDate: start,
            notes: note,
            diaperDetail: DiaperDetail(type: kind)
        )
    }
}
