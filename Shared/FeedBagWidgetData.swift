//
//  FeedBagWidgetData.swift
//  Shared: app + widget — idle “time since fed” from app group logs + active session flag.
//

import Foundation

/// Snapshot for WidgetKit timelines (mirrors idle Live Activity fields without ActivityKit).
public struct FeedBagWidgetSnapshot: Sendable, Equatable {
    /// True when an in-app / Live Activity feeding session is in progress (disk snapshot).
    public var hasActiveFeeding: Bool
    /// At least one feeding log exists in app-group storage (for empty vs “never logged” UI).
    public var hasAnyFeedingHistory: Bool
    /// End time of the most recent completed feeding (for `Text(…, style: .timer)` “ago”).
    public var lastFeedEndedAt: Date?
    public var lastFeedTotalDuration: TimeInterval?
    public var lastFeedStartingSide: BreastSide?

    public init(
        hasActiveFeeding: Bool,
        hasAnyFeedingHistory: Bool,
        lastFeedEndedAt: Date?,
        lastFeedTotalDuration: TimeInterval?,
        lastFeedStartingSide: BreastSide?
    ) {
        self.hasActiveFeeding = hasActiveFeeding
        self.hasAnyFeedingHistory = hasAnyFeedingHistory
        self.lastFeedEndedAt = lastFeedEndedAt
        self.lastFeedTotalDuration = lastFeedTotalDuration
        self.lastFeedStartingSide = lastFeedStartingSide
    }

    public static let empty = FeedBagWidgetSnapshot(
        hasActiveFeeding: false,
        hasAnyFeedingHistory: false,
        lastFeedEndedAt: nil,
        lastFeedTotalDuration: nil,
        lastFeedStartingSide: nil
    )

    /// Reads `baby_logs.json` from the app group and active feeding snapshot (same container as `LogStore`).
    public static func load() -> FeedBagWidgetSnapshot {
        let logs = loadLogsFromAppGroup() ?? []
        if let snap = FeedBagActivityPersistence.loadActiveFeedingSnapshot(), snap.isActive {
            let anyFeeding = logs.contains { $0.type == .feeding }
            let prev = Self.lastCompletedFeedingSummary(from: logs)
            return FeedBagWidgetSnapshot(
                hasActiveFeeding: true,
                hasAnyFeedingHistory: anyFeeding,
                lastFeedEndedAt: nil,
                lastFeedTotalDuration: prev.total,
                lastFeedStartingSide: prev.started
            )
        }
        guard !logs.isEmpty else {
            return .empty
        }
        let feedings = logs.filter { $0.type == .feeding }
        let hasAnyFeedingHistory = !feedings.isEmpty
        let completed = feedings
            .filter { $0.feedingDetail?.endTime != nil }
            .sorted { ($0.feedingDetail?.endTime ?? .distantPast) > ($1.feedingDetail?.endTime ?? .distantPast) }
        let recent = completed.first ?? feedings.first
        guard let log = recent, let detail = log.feedingDetail else {
            return FeedBagWidgetSnapshot(
                hasActiveFeeding: false,
                hasAnyFeedingHistory: hasAnyFeedingHistory,
                lastFeedEndedAt: nil,
                lastFeedTotalDuration: nil,
                lastFeedStartingSide: nil
            )
        }
        let end = detail.endTime ?? log.endDate ?? log.startDate
        let total = detail.leftBreastDuration + detail.rightBreastDuration
        return FeedBagWidgetSnapshot(
            hasActiveFeeding: false,
            hasAnyFeedingHistory: hasAnyFeedingHistory,
            lastFeedEndedAt: end,
            lastFeedTotalDuration: total > 0 ? total : nil,
            lastFeedStartingSide: detail.startingSide
        )
    }

    /// Most recent *completed* feeding in logs (for “last session” line while a new session is active).
    private static func lastCompletedFeedingSummary(from logs: [BabyLog]) -> (total: TimeInterval?, started: BreastSide?) {
        let feedings = logs.filter { $0.type == .feeding }
        let completed = feedings
            .filter { $0.feedingDetail?.endTime != nil }
            .sorted { ($0.feedingDetail?.endTime ?? .distantPast) > ($1.feedingDetail?.endTime ?? .distantPast) }
        guard let log = completed.first, let d = log.feedingDetail else {
            return (nil, nil)
        }
        let total = d.leftBreastDuration + d.rightBreastDuration
        return (total > 0 ? total : nil, d.startingSide)
    }

    private static func loadLogsFromAppGroup() -> [BabyLog]? {
        guard let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: FeedBagGroup.identifier) else {
            return nil
        }
        let url = base.appendingPathComponent("baby_logs.json")
        guard FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode([BabyLog].self, from: data)
    }
}
