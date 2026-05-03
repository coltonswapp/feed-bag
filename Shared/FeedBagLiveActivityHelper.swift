//
//  FeedBagLiveActivityHelper.swift
//  Shared: app + widget extension (ActivityKit + app group).
//

import ActivityKit
import Foundation

enum FeedBagLiveActivityHelper {
    static func currentActivity() -> Activity<FeedingActivityAttributes>? {
        if let id = FeedBagActivityPersistence.loadActivityID(),
           let found = Activity<FeedingActivityAttributes>.activities.first(where: { $0.id == id }) {
            return found
        }
        return Activity<FeedingActivityAttributes>.activities.first
    }

    static func start(side: BreastSide) async throws {
        let now = Date()
        for act in Activity<FeedingActivityAttributes>.activities {
            await act.end(nil, dismissalPolicy: .immediate)
        }
        FeedBagActivityPersistence.saveActivityID(nil)
        FeedBagActivityPersistence.clearActiveFeedingSnapshot(reason: "FeedBagLiveActivityHelper.start")
        let attrs = FeedingActivityAttributes(babyName: "Baby")
        let state = FeedingActivityAttributes.ContentState(
            currentSide: side,
            feedingStartTime: now,
            leftDuration: 0,
            rightDuration: 0,
            sideStartedAt: now,
            startingSide: side,
            isActive: true,
            isPaused: false,
            lastFeedEndedAt: nil,
            lastFeedTotalDuration: nil
        )
        let act = try Activity.request(
            attributes: attrs,
            content: ActivityContent(state: state, staleDate: nil),
            pushType: nil
        )
        FeedBagActivityPersistence.saveActivityID(act.id)
        FeedBagActivityPersistence.saveActiveFeedingSnapshot(state)
        FeedBagWidgetConfiguration.reloadFeedingWidgetTimelines()
    }

    static func pause() async throws {
        guard let a = currentActivity() else { return }
        var s = a.content.state
        guard s.isActive, !s.isPaused else { return }
        let now = Date()
        let elapsed = now.timeIntervalSince(s.sideStartedAt)
        switch s.currentSide {
        case .left: s.leftDuration += elapsed
        case .right: s.rightDuration += elapsed
        }
        s.isPaused = true
        await a.update(ActivityContent(state: s, staleDate: nil))
        FeedBagActivityPersistence.saveActiveFeedingSnapshot(s)
    }

    static func resume() async throws {
        guard let a = currentActivity() else { return }
        var s = a.content.state
        guard s.isActive, s.isPaused else { return }
        s.sideStartedAt = Date()
        s.isPaused = false
        await a.update(ActivityContent(state: s, staleDate: nil))
        FeedBagActivityPersistence.saveActiveFeedingSnapshot(s)
    }

    static func toggleSide() async throws {
        guard let a = currentActivity() else { return }
        var s = a.content.state
        guard s.isActive else { return }
        let now = Date()
        if !s.isPaused {
            let elapsed = now.timeIntervalSince(s.sideStartedAt)
            switch s.currentSide {
            case .left: s.leftDuration += elapsed
            case .right: s.rightDuration += elapsed
            }
        }
        s.currentSide = s.currentSide == .left ? .right : .left
        s.sideStartedAt = now
        s.isPaused = false
        await a.update(ActivityContent(state: s, staleDate: nil))
        FeedBagActivityPersistence.saveActiveFeedingSnapshot(s)
    }

    static func end() async throws {
        guard let a = currentActivity() else { return }
        var s = a.content.state
        guard s.isActive else { return }
        let now = Date()
        if !s.isPaused {
            let elapsed = now.timeIntervalSince(s.sideStartedAt)
            switch s.currentSide {
            case .left: s.leftDuration += elapsed
            case .right: s.rightDuration += elapsed
            }
        }
        let detail = FeedingDetail(
            startTime: s.feedingStartTime,
            endTime: now,
            leftBreastDuration: s.leftDuration,
            rightBreastDuration: s.rightDuration,
            startingSide: s.startingSide,
            currentSide: s.currentSide
        )
        let log = BabyLog(
            type: .feeding,
            startDate: s.feedingStartTime,
            endDate: now,
            notes: nil,
            feedingDetail: detail,
            diaperDetail: nil
        )
        try FeedBagActivityPersistence.appendFeedingLog(log)
        for act in Activity<FeedingActivityAttributes>.activities {
            await act.end(nil, dismissalPolicy: .immediate)
        }
        FeedBagActivityPersistence.saveActivityID(nil)
        FeedBagActivityPersistence.clearActiveFeedingSnapshot(reason: "FeedBagLiveActivityHelper.end")
        FeedBagWidgetConfiguration.reloadFeedingWidgetTimelines()
    }
}
