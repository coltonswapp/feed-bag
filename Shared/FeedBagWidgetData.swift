//
//  FeedBagWidgetData.swift
//  Shared: app + widget — idle “time since fed” from app group logs + active session flag.
//

import Foundation
import os

/// Separate from `FeedBagDiag` — lives in this file so both app and widget targets always resolve the logger.
private enum FeedBagWidgetDataDiag {
    static let log = Logger(subsystem: "com.Swappfunc.feed-bag", category: "WidgetData")
}

public struct FeedBagWidgetSnapshot: Sendable, Equatable {
    /// True when an in-app / Live Activity feeding session is in progress (disk snapshot).
    public var hasActiveFeeding: Bool
    /// At least one feeding log exists in app-group storage (for empty vs “never logged” UI).
    public var hasAnyFeedingHistory: Bool
    /// End time of the most recent completed feeding (for `Text(…, style: .timer)` “ago”).
    public var lastFeedEndedAt: Date?
    /// Breast session wall time total; nil when last feed was a bottle-only log.
    public var lastFeedTotalDuration: TimeInterval?
    /// When last idle feed was breast, which side the session began on (for concise “L/R” copy).
    public var lastFeedStartingSide: BreastSide?
    /// When last idle feed used a bottle, canonical volume in ml.
    public var lastFeedBottleVolumeML: Double?
    /// Today’s feeding snapshot for wider home widgets (nil when there’s no feeding history in the archive yet).
    public var todayDigest: FeedBagWidgetTodayDigest?

    /// Feeding UX mode mirrored from app settings (widgets read-only).
    public var feedingMixMode: FeedingMixMode
    public var bottleVolumeDisplayUnit: BottleVolumeDisplayUnit

    public init(
        hasActiveFeeding: Bool,
        hasAnyFeedingHistory: Bool,
        lastFeedEndedAt: Date?,
        lastFeedTotalDuration: TimeInterval?,
        lastFeedStartingSide: BreastSide?,
        lastFeedBottleVolumeML: Double?,
        todayDigest: FeedBagWidgetTodayDigest? = nil,
        feedingMixMode: FeedingMixMode,
        bottleVolumeDisplayUnit: BottleVolumeDisplayUnit
    ) {
        self.hasActiveFeeding = hasActiveFeeding
        self.hasAnyFeedingHistory = hasAnyFeedingHistory
        self.lastFeedEndedAt = lastFeedEndedAt
        self.lastFeedTotalDuration = lastFeedTotalDuration
        self.lastFeedStartingSide = lastFeedStartingSide
        self.lastFeedBottleVolumeML = lastFeedBottleVolumeML
        self.todayDigest = todayDigest
        self.feedingMixMode = feedingMixMode
        self.bottleVolumeDisplayUnit = bottleVolumeDisplayUnit
    }

    public static let empty = FeedBagWidgetSnapshot(
        hasActiveFeeding: false,
        hasAnyFeedingHistory: false,
        lastFeedEndedAt: nil,
        lastFeedTotalDuration: nil,
        lastFeedStartingSide: nil,
        lastFeedBottleVolumeML: nil,
        todayDigest: nil,
        feedingMixMode: .exclusiveBreast,
        bottleVolumeDisplayUnit: .fluidOuncesUS
    )

    /// Reads `baby_logs.json` from the app group and active feeding snapshot (same container as `LogStore`).
    public static func load() -> FeedBagWidgetSnapshot {
        let groupPath =
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: FeedBagGroup.identifier)?
            .path ?? "(nil)"

        let prefs = FeedBagGroup.defaults
        let mixMode = FeedBagFeedingPrefs.readMixMode(defaults: prefs)
        let volUnit =
            FeedBagFeedingPrefs.readBottleVolumeUnit(defaults: prefs)
            ?? BottleVolumeDisplayUnit.defaultFor(locale: .current)

        let syncPersist = prefs?.double(forKey: FeedBagWidgetSyncMarkers.lastPersistUnixKey) ?? 0
        let syncCount = prefs?.integer(forKey: FeedBagWidgetSyncMarkers.lastPersistLogCountKey) ?? -1
        let syncStoredUUID = prefs?.string(forKey: FeedBagWidgetSyncMarkers.appGroupContainerUUIDKey) ?? "(nil)"
        let widgetUUID = FeedBagWidgetSyncMarkers.appGroupContainerUUID(fromPathContainingAppGroup: "\(groupPath)/baby_logs.json")
            ?? "(parse-fail)"

        let logs = loadLogsFromAppGroupDiagnostic() ?? []
        let digest = FeedBagWidgetTodayDigest.make(logs: logs, referenceDate: Date(), calendar: .current)

        FeedBagWidgetDataDiag.log.info(
            "FeedBagWidgetSnapshot.load appGroupRoot=\(groupPath) decodedLogCount=\(logs.count) sync.persistUnix=\(syncPersist) sync.logCount=\(syncCount) sync.storedUUID=\(syncStoredUUID) widget.UUID=\(widgetUUID)"
        )

        if let snap = FeedBagActivityPersistence.loadActiveFeedingSnapshotForWidgetDisplay(), snap.isActive {
            let anyFeeding = logs.contains { $0.type == .feeding }
            let top = Self.sortedIdleFeedCandidates(from: logs).first
            FeedBagWidgetDataDiag.log.info(
                "snapshot active feedingStart=\(String(describing: snap.feedingStartTime)) isPaused=\(snap.isPaused)"
            )
            return FeedBagWidgetSnapshot(
                hasActiveFeeding: true,
                hasAnyFeedingHistory: anyFeeding,
                // `endedAt` is exposed even while a session is active so the wider widget can show “today” digest;
                // small/inline views still gate on `hasActiveFeeding` first.
                lastFeedEndedAt: top?.endedAt,
                lastFeedTotalDuration: top.flatMap {
                    guard !$0.isBottle, let w = $0.breastWallTotal, w > 0 else { return nil }
                    return w
                },
                lastFeedStartingSide: top.flatMap { $0.isBottle ? nil : $0.breastStarting },
                lastFeedBottleVolumeML: top.flatMap { $0.isBottle ? $0.bottleML : nil },
                todayDigest: digest,
                feedingMixMode: mixMode,
                bottleVolumeDisplayUnit: volUnit
            )
        }

        FeedBagWidgetDataDiag.log.debug("no active feeding snapshot for widget timeline (idle path)")
        guard !logs.isEmpty else {
            return FeedBagWidgetSnapshot(
                hasActiveFeeding: false,
                hasAnyFeedingHistory: false,
                lastFeedEndedAt: nil,
                lastFeedTotalDuration: nil,
                lastFeedStartingSide: nil,
                lastFeedBottleVolumeML: nil,
                todayDigest: nil,
                feedingMixMode: mixMode,
                bottleVolumeDisplayUnit: volUnit
            )
        }
        let feedings = logs.filter { $0.type == .feeding }
        let hasAnyFeedingHistory = !feedings.isEmpty

        guard let idle = Self.sortedIdleFeedCandidates(from: feedings).first else {
            FeedBagWidgetDataDiag.log.info(
                "idleFeedCandidate nil (decode empty or only incomplete feeds) feedingsFiltered=\(feedings.count)"
            )
            return FeedBagWidgetSnapshot(
                hasActiveFeeding: false,
                hasAnyFeedingHistory: hasAnyFeedingHistory,
                lastFeedEndedAt: nil,
                lastFeedTotalDuration: nil,
                lastFeedStartingSide: nil,
                lastFeedBottleVolumeML: nil,
                todayDigest: digest,
                feedingMixMode: mixMode,
                bottleVolumeDisplayUnit: volUnit
            )
        }

        let ended = idle.endedAt
        FeedBagWidgetDataDiag.log.info(
            "idle pick isBottle=\(idle.isBottle) feedSortDate=\(String(describing: idle.feedSortDate)) endedAt=\(String(describing: ended)) bottleML=\(String(describing: idle.bottleML))"
        )
        if idle.isBottle {
            return FeedBagWidgetSnapshot(
                hasActiveFeeding: false,
                hasAnyFeedingHistory: hasAnyFeedingHistory,
                lastFeedEndedAt: ended,
                lastFeedTotalDuration: nil,
                lastFeedStartingSide: nil,
                lastFeedBottleVolumeML: idle.bottleML,
                todayDigest: digest,
                feedingMixMode: mixMode,
                bottleVolumeDisplayUnit: volUnit
            )
        }
        return FeedBagWidgetSnapshot(
            hasActiveFeeding: false,
            hasAnyFeedingHistory: hasAnyFeedingHistory,
            lastFeedEndedAt: ended,
            lastFeedTotalDuration:
                idle.breastWallTotal.map { $0 > 0 ? $0 : nil } ?? nil,
            lastFeedStartingSide: idle.breastStarting,
            lastFeedBottleVolumeML: nil,
            todayDigest: digest,
            feedingMixMode: mixMode,
            bottleVolumeDisplayUnit: volUnit
        )
    }

    private struct IdleFeedParts {
        /// Matches `LogStore.sortLogs()` (`startDate DESC`) so the widget agrees with main list “newest first”.
        let feedSortDate: Date
        let endedAt: Date
        let isBottle: Bool
        let bottleML: Double?
        let breastWallTotal: TimeInterval?
        let breastStarting: BreastSide?

        init(log: BabyLog, detail: FeedingDetail, endedAt: Date, isBottle: Bool) {
            self.feedSortDate = log.startDate
            self.endedAt = endedAt
            self.isBottle = isBottle
            if isBottle {
                self.bottleML = detail.bottleVolumeML
                self.breastWallTotal = nil
                self.breastStarting = nil
            } else {
                self.bottleML = nil
                let wall = detail.leftBreastDuration + detail.rightBreastDuration
                self.breastWallTotal = wall > 0 ? wall : nil
                self.breastStarting = detail.startingSide
            }
        }
    }

    /// Bottle for idle widget recency: explicit kind, or volume logged with no breast timer (covers mis-tagged / decoded rows).
    private static func isBottleDetailForIdleRecency(_ d: FeedingDetail) -> Bool {
        if d.sessionKind == .bottle { return true }
        let ml = d.bottleVolumeML ?? 0
        guard ml > 0 else { return false }
        return d.leftBreastDuration == 0 && d.rightBreastDuration == 0
    }

    /// Latest instant we trust for “when this feed finished” on bottle logs (all fields should match; `max` hedges inconsistent payloads).
    private static func bottleIdleEndedAt(log: BabyLog, detail d: FeedingDetail) -> Date {
        let candidates = [log.startDate, log.endDate, d.startTime, d.endTime].compactMap { $0 }
        if let m = candidates.max() { return m }
        return log.feedingEndedAt ?? d.startTime
    }

    /// Complete breast sessions have `endTime`; bottles are complete when ml > 0. Sorted newest-first.
    private static func sortedIdleFeedCandidates(from logs: [BabyLog]) -> [IdleFeedParts] {
        guard !logs.isEmpty else { return [] }
        let completes = logs.compactMap { log -> IdleFeedParts? in
            guard let d = log.feedingDetail else { return nil }
            let isBottle = isBottleDetailForIdleRecency(d)
            if isBottle {
                guard let ml = d.bottleVolumeML, ml > 0 else { return nil }
                let ended = bottleIdleEndedAt(log: log, detail: d)
                return IdleFeedParts(log: log, detail: d, endedAt: ended, isBottle: true)
            }
            let ended = log.feedingEndedAt ?? d.endTime ?? log.endDate ?? log.startDate
            guard d.endTime != nil else { return nil }
            return IdleFeedParts(log: log, detail: d, endedAt: ended, isBottle: false)
        }
        // Lexicographic: newest `BabyLog.startDate` first (LogStore ordering), then latest end instant.
        return completes.sorted(by: {
            ($0.feedSortDate, $0.endedAt) > ($1.feedSortDate, $1.endedAt)
        })
    }

    /// Loads logs; logs file size + mtime; returns `nil` if missing or decode fails (same as before).
    private static func loadLogsFromAppGroupDiagnostic() -> [BabyLog]? {
        guard let base =
            FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: FeedBagGroup.identifier)
        else {
            FeedBagWidgetDataDiag.log.error("loadLogsFromAppGroup: no app group container URL")
            return nil
        }
        let url = base.appendingPathComponent("baby_logs.json")
        guard FileManager.default.fileExists(atPath: url.path) else {
            FeedBagWidgetDataDiag.log.info("loadLogsFromAppGroup: no file at \(url.path)")
            return nil
        }
        let attrs = (try? FileManager.default.attributesOfItem(atPath: url.path)) ?? [:]
        let size = (attrs[.size] as? NSNumber)?.intValue ?? -1
        let mtime = attrs[.modificationDate] as? Date
        FeedBagWidgetDataDiag.log.info(
            "loadLogsFromAppGroup path=\(url.path) bytes=\(size) mtime=\(String(describing: mtime))"
        )
        guard let data = try? Data(contentsOf: url) else {
            FeedBagWidgetDataDiag.log.error("loadLogsFromAppGroup: Data(contentsOf:) failed")
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let decoded = try? decoder.decode([BabyLog].self, from: data) else {
            FeedBagWidgetDataDiag.log.error("loadLogsFromAppGroup: JSON decode failed bytes=\(data.count)")
            return nil
        }
        if let newest = decoded.max(by: { $0.startDate < $1.startDate }) {
            let k = newest.feedingDetail.map { "\($0.sessionKind)" } ?? "nil"
            let ml = newest.feedingDetail?.bottleVolumeML
            FeedBagWidgetDataDiag.log.info(
                "newest-by-startDate type=\(String(describing: newest.type)) start=\(String(describing: newest.startDate)) sessionKind=\(k) bottleML=\(String(describing: ml))"
            )
        }
        return decoded
    }
}
