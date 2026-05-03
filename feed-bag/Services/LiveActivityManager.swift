//
//  LiveActivityManager.swift
//  feed-bag
//

import ActivityKit
import Foundation
import os

@MainActor
final class LiveActivityManager {
    private static let abandonedLog = Logger(
        subsystem: "com.Swappfunc.feed-bag",
        category: "AbandonedFeeding"
    )
    enum IdleRestoreOutcome {
        case restored
        case liveActivitiesDisabled
        case alreadyHasLiveActivity
        case requestFailed
    }

    static let shared = LiveActivityManager()

    private init() {
        NotificationCenter.default.addObserver(
            forName: .logsDidChange,
            object: nil,
            queue: .main
        ) { _ in
            FeedBagWidgetConfiguration.reloadFeedingWidgetTimelines()
        }
    }

    private var currentActivity: Activity<FeedingActivityAttributes>?
    /// Merges overlapping `refreshIdleIfNeeded` calls (e.g. `viewWillAppear` + `didBecomeActive`) into one run.
    private var refreshIdleCoalesced: Task<Void, Never>?

    private func attributes() -> FeedingActivityAttributes {
        FeedingActivityAttributes(babyName: "Baby")
    }

    func startActiveSessionFromApp(starting side: BreastSide, sessionStart: Date) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        await endAllFeedingActivities()
        let state = FeedingActivityAttributes.ContentState(
            currentSide: side,
            feedingStartTime: sessionStart,
            leftDuration: 0,
            rightDuration: 0,
            sideStartedAt: sessionStart,
            startingSide: side,
            isActive: true,
            isPaused: false,
            lastFeedEndedAt: nil,
            lastFeedTotalDuration: nil
        )
        let content = ActivityContent(state: state, staleDate: nil)
        do {
            let act = try Activity.request(attributes: attributes(), content: content, pushType: nil)
            currentActivity = act
            FeedBagActivityPersistence.saveActivityID(act.id)
            FeedBagActivityPersistence.saveActiveFeedingSnapshot(state)
            FeedBagWidgetConfiguration.reloadFeedingWidgetTimelines()
        } catch {
            currentActivity = nil
            Self.abandonedLog.error(
                "startActiveSessionFromApp Activity.request failed: \(String(describing: error), privacy: .public)"
            )
        }
    }

    /// `LiveActivityIntent` / `FeedBagLiveActivityHelper` run in the app process and advance `sideStartedAt` when the user
    /// switches sides (or pauses/resumes). The feeding sheet’s timer can still emit pushes with older timestamps; skip those
    /// so we never stomp an external control update.
    private func shouldSkipPushBecauseExternalSegmentIsNewer(
        proposedSideStartedAt: Date,
        resolvedActivity: Activity<FeedingActivityAttributes>?
    ) -> Bool {
        let ε = 0.05
        if let activity = resolvedActivity {
            switch activity.activityState {
            case .active, .stale:
                let live = activity.content.state
                if live.isActive, live.sideStartedAt.timeIntervalSince(proposedSideStartedAt) > ε {
                    return true
                }
            default:
                break
            }
        }
        if let snap = FeedBagActivityPersistence.loadActiveFeedingSnapshot(),
           snap.isActive,
           snap.sideStartedAt.timeIntervalSince(proposedSideStartedAt) > ε {
            return true
        }
        return false
    }

    /// Pushes **segment-frozen** left/right (current side’s running stretch is *not* folded in—use `sideStartedAt`).
    /// When `feedingStartTime` is non-nil, replaces the activity session start (e.g. user back-dates after manual time).
    func pushDurationsFromApp(
        left: TimeInterval,
        right: TimeInterval,
        side: BreastSide,
        sideStartedAt: Date,
        isPaused: Bool,
        feedingStartTime: Date? = nil
    ) async {
        let activity = resolveActivity()
        if shouldSkipPushBecauseExternalSegmentIsNewer(
            proposedSideStartedAt: sideStartedAt,
            resolvedActivity: activity
        ) {
            return
        }
        guard let activity else {
            // After reinstall Live Activity is gone but the timer UI still runs — keep disk snapshot in sync.
            guard let existing = FeedBagActivityPersistence.loadActiveFeedingSnapshot() else { return }
            let sessionStart = feedingStartTime ?? existing.feedingStartTime
            let state = FeedingActivityAttributes.ContentState(
                currentSide: side,
                feedingStartTime: sessionStart,
                leftDuration: left,
                rightDuration: right,
                sideStartedAt: sideStartedAt,
                startingSide: existing.startingSide,
                isActive: true,
                isPaused: isPaused,
                lastFeedEndedAt: existing.lastFeedEndedAt,
                lastFeedTotalDuration: existing.lastFeedTotalDuration,
                lastFeedStartingSide: existing.lastFeedStartingSide
            )
            FeedBagActivityPersistence.saveActiveFeedingSnapshot(state)
            return
        }
        switch activity.activityState {
        case .active, .stale: break
        default: return
        }
        let existing = activity.content.state
        guard existing.isActive else { return }
        let sessionStart = feedingStartTime ?? existing.feedingStartTime
        let state = FeedingActivityAttributes.ContentState(
            currentSide: side,
            feedingStartTime: sessionStart,
            leftDuration: left,
            rightDuration: right,
            sideStartedAt: sideStartedAt,
            startingSide: existing.startingSide,
            isActive: true,
            isPaused: isPaused,
            lastFeedEndedAt: existing.lastFeedEndedAt,
            lastFeedTotalDuration: existing.lastFeedTotalDuration,
            lastFeedStartingSide: existing.lastFeedStartingSide
        )
        await activity.update(ActivityContent(state: state, staleDate: nil))
        FeedBagActivityPersistence.saveActiveFeedingSnapshot(state)
    }

    func cancelActiveSessionFromApp() async {
        await endAllFeedingActivities()
    }

    func endSessionFromApp(completedLog: BabyLog) async {
        await cancelActiveSessionFromApp()
        FeedBagWidgetConfiguration.reloadFeedingWidgetTimelines()
    }

    private func endAllFeedingActivities() async {
        let count = Activity<FeedingActivityAttributes>.activities.count
        for act in Activity<FeedingActivityAttributes>.activities {
            await act.end(nil, dismissalPolicy: .immediate)
        }
        FeedBagActivityPersistence.saveActivityID(nil)
        FeedBagActivityPersistence.clearActiveFeedingSnapshot(reason: "endAllFeedingActivities")
        currentActivity = nil
        Self.abandonedLog.debug("endAllFeedingActivities ended \(count) activity(ies)")
    }

    func refreshIdleIfNeeded() async {
        if let existing = refreshIdleCoalesced {
            await existing.value
            return
        }
        let work = Task { @MainActor in
            await self.refreshIdleIfNeededBody()
        }
        refreshIdleCoalesced = work
        await work.value
        refreshIdleCoalesced = nil
    }

    private func refreshIdleIfNeededBody() async {
        let hadSnapshotBefore = FeedBagActivityPersistence.hasActiveFeedingSnapshotOnDisk()
        logRelaunchPhase("refreshIdleIfNeeded start")
        await prepareActivityRegistryForRead()
        await dismissIdleFeedingLiveActivitiesIfAny()
        logRelaunchPhase("after prepareActivityRegistryForRead")
        let activityKitWasEmpty = Activity<FeedingActivityAttributes>.activities.isEmpty
        if let live = activeSessionContentStateIfActive() {
            FeedBagActivityPersistence.saveActiveFeedingSnapshot(live)
            if activityKitWasEmpty {
                Self.abandonedLog.notice(
                    "refreshIdle: active session from disk snapshot only (ActivityKit empty; will recreate Live Activity in restoreIdle if needed)"
                )
            } else {
                Self.abandonedLog.debug("refreshIdle: active session from ActivityKit + snapshot synced")
            }
        } else {
            Self.abandonedLog.notice("refreshIdle: no active session — attempting disk recovery")
            await recoverActiveFeedingFromDiskSnapshotIfNeeded()
            logRelaunchPhase("after recoverActiveFeedingFromDiskSnapshotIfNeeded")
        }
        let outcome = await restoreAfterActiveRecoveryIfNeeded()
        FeedBagWidgetConfiguration.reloadFeedingWidgetTimelines()
        if hadSnapshotBefore, activeSessionContentStateIfActive() == nil {
            Self.abandonedLog.error(
                "POSSIBLE ABANDONED FEED: had snapshot file at relaunch start but no active session after refreshIdle (restore outcome=\(String(describing: outcome), privacy: .public)). Check prior CLEARED / STALE / recreate logs."
            )
        }
        logRelaunchPhase("refreshIdleIfNeeded end")
    }

    /// Ends legacy idle Live Activities (we no longer keep an idle Live Activity; the lock screen widget shows idle state).
    private func dismissIdleFeedingLiveActivitiesIfAny() async {
        for act in Activity<FeedingActivityAttributes>.activities {
            guard !act.content.state.isActive else { continue }
            await act.end(nil, dismissalPolicy: .immediate)
        }
        if Activity<FeedingActivityAttributes>.activities.isEmpty {
            FeedBagActivityPersistence.saveActivityID(nil)
        }
    }

    /// Refreshes lock screen widget data and recreates an active feeding Live Activity if needed (no idle Live Activity).
    func restoreIdleLiveActivityAfterUserDismissed() async -> IdleRestoreOutcome {
        await prepareActivityRegistryForRead()
        await dismissIdleFeedingLiveActivitiesIfAny()
        if let live = activeSessionContentStateIfActive() {
            FeedBagActivityPersistence.saveActiveFeedingSnapshot(live)
            return .alreadyHasLiveActivity
        }
        await recoverActiveFeedingFromDiskSnapshotIfNeeded()
        if activeSessionContentStateIfActive() != nil {
            return .alreadyHasLiveActivity
        }
        let outcome = await restoreAfterActiveRecoveryIfNeeded()
        FeedBagWidgetConfiguration.reloadFeedingWidgetTimelines()
        return outcome
    }

    /// Recreates a Live Activity from the app-group file when ActivityKit dropped it (e.g. Xcode reinstall) but the session never ended.
    private func recoverActiveFeedingFromDiskSnapshotIfNeeded() async {
        guard let snapshot = FeedBagActivityPersistence.loadActiveFeedingSnapshot() else { return }
        await recreateActiveLiveActivityFromDiskSnapshot(snapshot)
    }

    private func recreateActiveLiveActivityFromDiskSnapshot(_ snapshot: FeedingActivityAttributes.ContentState) async {
        guard snapshot.isActive else {
            FeedBagActivityPersistence.clearActiveFeedingSnapshot(
                reason: "recreateActiveLiveActivityFromDiskSnapshot: snapshot not active"
            )
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            Self.abandonedLog.error("recreate from snapshot: Live Activities disabled in Settings")
            return
        }
        Self.abandonedLog.notice(
            "recreate from snapshot: feedingStart=\(snapshot.feedingStartTime, privacy: .public) side=\(String(describing: snapshot.currentSide), privacy: .public)"
        )
        for act in Activity<FeedingActivityAttributes>.activities {
            await act.end(nil, dismissalPolicy: .immediate)
        }
        FeedBagActivityPersistence.saveActivityID(nil)
        currentActivity = nil
        FeedBagActivityPersistence.saveActiveFeedingSnapshot(snapshot)
        let content = ActivityContent(state: snapshot, staleDate: nil)
        do {
            let act = try Activity.request(attributes: attributes(), content: content, pushType: nil)
            currentActivity = act
            FeedBagActivityPersistence.saveActivityID(act.id)
            Self.abandonedLog.notice(
                "recreate from snapshot: Activity.request SUCCESS id=\(String(act.id.prefix(12)), privacy: .public)…"
            )
        } catch {
            currentActivity = nil
            Self.abandonedLog.error(
                "recreate from snapshot: Activity.request FAILED — \(String(describing: error), privacy: .public). Snapshot file still on disk."
            )
        }
    }

    /// When there is no active feeding session in ActivityKit, try to recreate from disk snapshot; otherwise idle state is shown by the lock screen widget (not a Live Activity).
    private func restoreAfterActiveRecoveryIfNeeded() async -> IdleRestoreOutcome {
        if await activitiesNonEmptyAfterMaterializationGrace() {
            return .alreadyHasLiveActivity
        }
        if let snapshot = FeedBagActivityPersistence.loadActiveFeedingSnapshot() {
            guard ActivityAuthorizationInfo().areActivitiesEnabled else {
                return .liveActivitiesDisabled
            }
            await recreateActiveLiveActivityFromDiskSnapshot(snapshot)
            if await activitiesNonEmptyAfterMaterializationGrace() {
                return .alreadyHasLiveActivity
            }
            Self.abandonedLog.error(
                "restoreAfterActive: still no ActivityKit activities after snapshot recreate — return requestFailed (feeding may look abandoned in UI until next launch)"
            )
            return .requestFailed
        }
        return .restored
    }

    /// On cold launch, `Activity.activities` can briefly be empty while ActivityKit hydrates a session
    /// (for example one started from the Lock Screen).
    private func activitiesNonEmptyAfterMaterializationGrace() async -> Bool {
        if !Activity<FeedingActivityAttributes>.activities.isEmpty { return true }
        // Snapshot-only (no persisted UUID): nothing for ActivityKit to “re-hydrate”; skip 2s wait.
        guard FeedBagActivityPersistence.loadActivityID() != nil else { return false }
        for attempt in 0..<20 {
            try? await Task.sleep(nanoseconds: 100_000_000)
            if !Activity<FeedingActivityAttributes>.activities.isEmpty { return true }
            if attempt == 19 {
                Self.abandonedLog.warning(
                    "activitiesNonEmptyAfterMaterializationGrace: timed out (~2s) with 0 activities (persistedId=\(FeedBagActivityPersistence.loadActivityID() ?? "nil", privacy: .public) snapshotOnDisk=\(FeedBagActivityPersistence.hasActiveFeedingSnapshotOnDisk()))"
                )
            }
        }
        clearGhostPersistedActivityIDIfNeeded(reason: "activitiesNonEmptyAfterMaterializationGrace timeout")
        return false
    }

    private func resolveActivity() -> Activity<FeedingActivityAttributes>? {
        let all = Activity<FeedingActivityAttributes>.activities
        if let c = currentActivity {
            if let updated = all.first(where: { $0.id == c.id }) {
                currentActivity = updated
                return updated
            }
            currentActivity = nil
        }
        let id = FeedBagActivityPersistence.loadActivityID()
        if let id, let found = all.first(where: { $0.id == id }) {
            currentActivity = found
            return found
        }
        if let found = all.first {
            currentActivity = found
            FeedBagActivityPersistence.saveActivityID(found.id)
            return found
        }
        if id != nil {
            FeedBagActivityPersistence.saveActivityID(nil)
            Self.abandonedLog.notice(
                "resolveActivity: cleared ghost persisted ID (Activity.activities empty — e.g. post–Xcode reinstall). Disk snapshot kept."
            )
        }
        return nil
    }

    /// Snapshot for reopening the in-app timer while a feeding session exists (Live Activity and/or on-disk backup).
    func activeSessionContentStateIfActive() -> FeedingActivityAttributes.ContentState? {
        if let activity = resolveActivity() {
            switch activity.activityState {
            case .active, .stale:
                break
            default:
                return FeedBagActivityPersistence.loadActiveFeedingSnapshot()
            }
            let state = activity.content.state
            if state.isActive {
                return state
            }
            // System shows idle; drop any stray active snapshot so UI matches.
            FeedBagActivityPersistence.clearActiveFeedingSnapshot(
                reason: "activeSessionContentStateIfActive: Live Activity content is idle (isActive=false)"
            )
            return nil
        }
        return FeedBagActivityPersistence.loadActiveFeedingSnapshot()
    }

    /// Waits briefly for `Activity.activities` only when we still hold a persisted activity id (hydration after unlock / process start).
    private func prepareActivityRegistryForRead() async {
        if !Activity<FeedingActivityAttributes>.activities.isEmpty { return }
        // Without a persisted UUID, an on-disk snapshot alone does not imply a pending ActivityKit entry to wait for.
        guard FeedBagActivityPersistence.loadActivityID() != nil else { return }
        for attempt in 0..<20 {
            try? await Task.sleep(nanoseconds: 100_000_000)
            if !Activity<FeedingActivityAttributes>.activities.isEmpty { return }
            if attempt == 19 {
                Self.abandonedLog.warning(
                    "prepareActivityRegistryForRead: still empty after wait (persistedId=\(FeedBagActivityPersistence.loadActivityID() ?? "nil", privacy: .public) snapshotOnDisk=\(FeedBagActivityPersistence.hasActiveFeedingSnapshotOnDisk()))"
                )
            }
        }
        clearGhostPersistedActivityIDIfNeeded(reason: "prepareActivityRegistryForRead wait ended with 0 activities")
    }

    private func clearGhostPersistedActivityIDIfNeeded(reason: String) {
        guard Activity<FeedingActivityAttributes>.activities.isEmpty,
              FeedBagActivityPersistence.loadActivityID() != nil else { return }
        FeedBagActivityPersistence.saveActivityID(nil)
        Self.abandonedLog.notice("cleared stale persisted activity ID — \(reason, privacy: .public)")
    }

    private func logRelaunchPhase(_ label: String) {
        let activities = Activity<FeedingActivityAttributes>.activities
        let summary = activities.map { act in
            let sid = String(act.id.prefix(8))
            return "\(sid) state=\(String(describing: act.activityState)) active=\(act.content.state.isActive)"
        }.joined(separator: "; ")
        let snap = FeedBagActivityPersistence.hasActiveFeedingSnapshotOnDisk()
        let pid = FeedBagActivityPersistence.loadActivityID().map { String($0.prefix(8)) + "…" } ?? "nil"
        Self.abandonedLog.notice(
            "[relaunch] \(label, privacy: .public) activityCount=\(activities.count) {\(summary, privacy: .public)} snapshotOnDisk=\(snap) persistedId=\(pid, privacy: .public)"
        )
    }
}
