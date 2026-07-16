//
//  FeedBagActivityPersistence.swift
//

import ActivityKit
import Foundation
import os

public enum FeedBagActivityPersistence {
    private static let abandonedLog = Logger(
        subsystem: "com.Swappfunc.feed-bag",
        category: "AbandonedFeeding"
    )
    private static let activityIDKey = "feedbag.liveActivity.id"
    private static let activeFeedingSnapshotFile = "active_feeding_session.json"
    /// Ignore disk snapshots older than this (abandoned session / stale file).
    private static let activeFeedingMaxAge: TimeInterval = 24 * 3600

    public static func saveActivityID(_ id: String?) {
        FeedBagGroup.defaults?.set(id, forKey: activityIDKey)
    }

    public static func loadActivityID() -> String? {
        FeedBagGroup.defaults?.string(forKey: activityIDKey)
    }

    private static func appGroupRoot() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: FeedBagGroup.identifier)
    }

    private static func activeFeedingSnapshotURL() -> URL? {
        appGroupRoot()?.appendingPathComponent(activeFeedingSnapshotFile)
    }

    public static func hasActiveFeedingSnapshotOnDisk() -> Bool {
        guard let url = activeFeedingSnapshotURL() else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    /// Persists in-progress feeding so we can rebuild Live Activity after Xcode reinstall / process death.
    public static func saveActiveFeedingSnapshot(_ state: FeedingActivityAttributes.ContentState) {
        guard state.isActive else {
            clearActiveFeedingSnapshot(reason: "saveActiveFeedingSnapshot(state.isActive=false)")
            return
        }
        guard let url = activeFeedingSnapshotURL() else {
            abandonedLog.warning("save snapshot skipped: no app group URL")
            return
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(state) else {
            abandonedLog.error("save snapshot failed: JSON encode error")
            return
        }
        do {
            try data.write(to: url, options: .atomic)
            abandonedLog.debug(
                "snapshot saved feedingStart=\(state.feedingStartTime, privacy: .public) side=\(String(describing: state.currentSide), privacy: .public)"
            )
        } catch {
            abandonedLog.error("save snapshot failed write: \(error.localizedDescription, privacy: .public)")
        }
    }

    public static func clearActiveFeedingSnapshot(reason: String) {
        guard let url = activeFeedingSnapshotURL() else {
            abandonedLog.warning("clear snapshot (\(reason, privacy: .public)): no app group URL")
            return
        }
        let existed = FileManager.default.fileExists(atPath: url.path)
        if existed {
            try? FileManager.default.removeItem(at: url)
            abandonedLog.notice("active feeding snapshot CLEARED — \(reason, privacy: .public)")
        } else {
            abandonedLog.debug("clear snapshot (\(reason, privacy: .public)): file already absent")
        }
    }

    public static func loadActiveFeedingSnapshot() -> FeedingActivityAttributes.ContentState? {
        validatedActiveFeedingSnapshotFromDisk()
    }

    /// Widget timelines only — clears orphaned `isActive` snapshots that have no ActivityKit session and no
    /// persisted activity id, so stale files cannot permanently block idle “last feeding” UI. The main app
    /// keeps using ``loadActiveFeedingSnapshot()`` so reinstall / snapshot recovery stays intact.
    public static func loadActiveFeedingSnapshotForWidgetDisplay() -> FeedingActivityAttributes.ContentState? {
        guard let state = validatedActiveFeedingSnapshotFromDisk() else { return nil }
        let activitiesEmpty = Activity<FeedingActivityAttributes>.activities.isEmpty
        let noPersistedId = loadActivityID() == nil
        if activitiesEmpty, noPersistedId {
            clearActiveFeedingSnapshot(
                reason:
                    "loadActiveFeedingSnapshotForWidgetDisplay: orphan on-disk snapshot (no Activity, no persisted id)"
            )
            return nil
        }
        return state
    }

    /// Decode + sanity checks shared by app recovery and widgets.
    private static func validatedActiveFeedingSnapshotFromDisk() -> FeedingActivityAttributes.ContentState? {
        guard let url = activeFeedingSnapshotURL() else {
            abandonedLog.warning("snapshot load: no app group container")
            return nil
        }
        guard FileManager.default.fileExists(atPath: url.path) else {
            abandonedLog.debug("snapshot load: no file at \(url.path, privacy: .public)")
            return nil
        }
        guard let data = try? Data(contentsOf: url) else {
            abandonedLog.error("snapshot load: Data(contentsOf:) failed")
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let state = try? decoder.decode(FeedingActivityAttributes.ContentState.self, from: data) else {
            abandonedLog.error("snapshot load: JSON decode failed (bytes=\(data.count))")
            clearActiveFeedingSnapshot(reason: "loadActiveFeedingSnapshot: corrupt JSON")
            return nil
        }
        guard state.isActive else {
            abandonedLog.notice(
                "snapshot load: decoded isActive=false (unexpected file); clearing — feedingStart=\(state.feedingStartTime, privacy: .public)"
            )
            clearActiveFeedingSnapshot(reason: "loadActiveFeedingSnapshot: decoded isActive=false")
            return nil
        }
        let age = Date().timeIntervalSince(state.feedingStartTime)
        if age > activeFeedingMaxAge {
            abandonedLog.notice(
                "snapshot load: STALE ageSeconds=\(Int(age)) max=\(Int(activeFeedingMaxAge)) feedingStart=\(state.feedingStartTime, privacy: .public)"
            )
            clearActiveFeedingSnapshot(reason: "loadActiveFeedingSnapshot: exceeded max age")
            return nil
        }
        return state
    }

    /// Append a feeding log (same JSON file as app `LogStore`).
    public static func appendFeedingLog(_ log: BabyLog) throws {
        let fileName = "baby_logs.json"
        guard let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: FeedBagGroup.identifier) else {
            throw NSError(domain: "FeedBag", code: 1)
        }
        let url = base.appendingPathComponent(fileName)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        var logs: [BabyLog] = []
        if FileManager.default.fileExists(atPath: url.path),
           let data = try? Data(contentsOf: url) {
            logs = (try? decoder.decode([BabyLog].self, from: data)) ?? []
        }
        logs.append(log)
        logs.sort { $0.startDate > $1.startDate }
        let data = try encoder.encode(logs)
        try data.write(to: url, options: .atomic)
    }
}
