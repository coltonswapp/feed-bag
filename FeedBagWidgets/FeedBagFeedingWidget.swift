//
//  FeedBagFeedingWidget.swift
//  FeedBagWidgetsExtension — lock screen + home idle “time since fed” (no idle Live Activity).
//

import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

private enum WidgetAccent {
    static var color: Color {
        Color(uiColor: FeedBagAccentStorage.accentForLiveActivityUI().uiColor)
    }
}

// MARK: - Copy (aligned with FeedBagLiveActivity idle)

/// Rounds elapsed time to the nearest 5 minutes for a calmer read (e.g. `~45min ago`, `~1h 20m ago`).
private func roundedAgoString(from end: Date, compact: Bool = false) -> String {
    let totalSeconds = max(0, Int(Date().timeIntervalSince(end)))
    let rawMinutes = Double(totalSeconds) / 60.0
    var roundedMin = Int((rawMinutes / 5.0).rounded() * 5)
    if roundedMin == 0, totalSeconds > 0 {
        roundedMin = 5
    }
    if roundedMin == 0 {
        return compact ? "~now" : "~just now"
    }
    if compact {
        if roundedMin < 60 {
            return "~\(roundedMin)m"
        }
        let h = roundedMin / 60
        let m = roundedMin % 60
        if m == 0 { return "~\(h)h" }
        return "~\(h)h \(m)m"
    }
    if roundedMin < 60 {
        return "~\(roundedMin)min ago"
    }
    let h = roundedMin / 60
    let m = roundedMin % 60
    if m == 0 {
        return "~\(h)h ago"
    }
    return "~\(h)h \(m)m ago"
}

/// Last session line for the home widget header, e.g. `26min, R`.
private func homeLastFeedSummaryLine(total: TimeInterval?, started: BreastSide?) -> String? {
    let durationPart: String? = {
        guard let total else { return nil }
        let secs = Int(total.rounded())
        if secs <= 0 { return "<1min" }
        let h = secs / 3600
        let m = (secs % 3600) / 60
        if h > 0, m > 0 { return "\(h)h \(m)min" }
        if h > 0 { return "\(h)h" }
        return "\(m)min"
    }()
    let sidePart = started.map { $0 == .left ? "L" : "R" }
    switch (durationPart, sidePart) {
    case let (d?, s?): return "\(d), \(s)"
    case let (d?, nil): return d
    case let (nil, s?): return "\(s)"
    case (nil, nil): return nil
    }
}

private func homeMainTimerString(from end: Date) -> String {
    let totalSeconds = max(0, Int(Date().timeIntervalSince(end)))
    if totalSeconds < 60 {
        return "<1 min ago"
    }
    let eightHours = 8 * 3600
    if totalSeconds >= eightHours {
        let rawMinutes = Double(totalSeconds) / 60.0
        var roundedMin = Int((rawMinutes / 5.0).rounded() * 5)
        if roundedMin == 0, totalSeconds > 0 {
            roundedMin = 5
        }
        let totalHours = roundedMin / 60
        let days = totalHours / 24
        let remH = totalHours % 24
        if days >= 1 {
            if remH == 0 { return "~\(days)d ago" }
            return "~\(days)d \(remH)h ago"
        }
        return "~\(totalHours)h ago"
    }
    return roundedAgoString(from: end)
}

private func homeMainTimerIsUnderOneMinute(from end: Date) -> Bool {
    max(0, Int(Date().timeIntervalSince(end))) < 60
}

/// Elapsed time for the in-progress session (frozen L/R + current segment when not paused).
private func approximateActiveFeedingElapsedSeconds(_ state: FeedingActivityAttributes.ContentState) -> TimeInterval {
    guard state.isActive else { return 0 }
    let now = Date()
    let frozen = state.leftDuration + state.rightDuration
    if state.isPaused {
        return frozen
    }
    return frozen + max(0, now.timeIntervalSince(state.sideStartedAt))
}

/// Rough feed timer for the home widget (aligned with Live Activity math).
private func homeActiveFeedingElapsedLabel(_ state: FeedingActivityAttributes.ContentState) -> String {
    let secs = Int(approximateActiveFeedingElapsedSeconds(state).rounded())
    let m = max(0, secs) / 60
    if m < 1 { return "<1 min" }
    return "~\(m) min"
}

private enum IdleWidgetCopy {
    static func sessionSummary(total: TimeInterval?, started: BreastSide?) -> String? {
        let durationPart: String? = {
            guard let total else { return nil }
            let secs = Int(total.rounded())
            if secs <= 0 { return "<1m" }
            let h = secs / 3600
            let m = (secs % 3600) / 60
            if h > 0, m > 0 { return "\(h)h \(m)m" }
            if h > 0 { return "\(h)h" }
            return "\(m)m"
        }()
        let sidePart = started.map { $0 == .left ? "L" : "R" }
        switch (durationPart, sidePart) {
        case let (d?, s?): return "\(d) · \(s)"
        case let (d?, nil): return d
        case let (nil, s?): return s
        case (nil, nil): return nil
        }
    }
}

// MARK: - Timeline

struct FeedBagFeedingEntry: TimelineEntry {
    let date: Date
    let snapshot: FeedBagWidgetSnapshot
}

struct FeedBagFeedingProvider: TimelineProvider {
    func placeholder(in context: Context) -> FeedBagFeedingEntry {
        FeedBagFeedingEntry(date: Date(), snapshot: .empty)
    }

    func getSnapshot(in context: Context, completion: @escaping (FeedBagFeedingEntry) -> Void) {
        completion(FeedBagFeedingEntry(date: Date(), snapshot: FeedBagWidgetSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FeedBagFeedingEntry>) -> Void) {
        let entry = FeedBagFeedingEntry(date: Date(), snapshot: FeedBagWidgetSnapshot.load())
        let next = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date().addingTimeInterval(900)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

// MARK: - Widget

struct FeedBagFeedingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: FeedBagWidgetConfiguration.feedingWidgetKind, provider: FeedBagFeedingProvider()) { entry in
            FeedBagFeedingWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Last feeding")
        .description("Time since last feed, quick L/R start, and tap to open the app. Add to Home Screen or Lock Screen.")
        .supportedFamilies([.accessoryInline, .accessoryRectangular, .accessoryCircular, .systemSmall])
        /// Lets `.systemSmall` sit closer to the screen edge; reduces the default leading inset on Home Screen.
        .contentMarginsDisabled()
    }
}

struct FeedBagFeedingWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    var entry: FeedBagFeedingEntry

    var body: some View {
        switch family {
        case .accessoryInline:
            inlineView
        case .accessoryRectangular:
            rectangularView
        case .accessoryCircular:
            circularView
        case .systemSmall:
            smallHomeView
        default:
            rectangularView
        }
    }

    /// Lock screen inline (above clock): one line, same data as circular / rectangular idle header.
    private var inlineView: some View {
        HStack(spacing: 5) {
            Image(.milkIcon)
                .resizable()
                .scaledToFit()
                .frame(width: 14, height: 14)
                .accessibilityHidden(true)

            if entry.snapshot.hasActiveFeeding {
                Text("Feeding")
                    .font(.caption.weight(.semibold))
            } else if let end = entry.snapshot.lastFeedEndedAt {
                Text(roundedAgoString(from: end, compact: true))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(WidgetAccent.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } else {
                Text("Ready")
                    .font(.caption.weight(.semibold))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .containerBackground(for: .widget) {
            AccessoryWidgetBackground()
        }
        .widgetURL(entry.snapshot.hasActiveFeeding ? FeedBagDeepLink.openActiveFeeding : URL(string: "\(FeedBagDeepLink.urlScheme)://"))
    }

    private var rectangularView: some View {
        Group {
            if entry.snapshot.hasActiveFeeding {
                activeFeedingRectangular
            } else {
                idleRectangular
            }
        }
        .containerBackground(for: .widget) {
            AccessoryWidgetBackground()
        }
        .widgetURL(entry.snapshot.hasActiveFeeding ? FeedBagDeepLink.openActiveFeeding : URL(string: "\(FeedBagDeepLink.urlScheme)://"))
    }

    private var activeFeedingRectangular: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(.milkIcon)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 18)
                    .accessibilityHidden(true)
                Text("Feeding")
                    .font(.headline.weight(.semibold))
                Spacer(minLength: 0)
            }
            Text("Open app for timer")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var idleRectangular: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let end = entry.snapshot.lastFeedEndedAt {
                HStack(spacing: 2) {
                    Image(.milkIcon)
                        .resizable()
                        .scaledToFit()
                        .frame(height: 34)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text(roundedAgoString(from: end))
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        
                        if let summary = IdleWidgetCopy.sessionSummary(
                            total: entry.snapshot.lastFeedTotalDuration,
                            started: entry.snapshot.lastFeedStartingSide
                        ) {
                            Text(summary)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
            } else {
                Text("Ready")
                    .font(.headline.weight(.bold))
            }
            HStack(spacing: 6) {
                Button(intent: StartLeftFeedIntent()) {
                    Text("L")
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(WidgetAccent.color)
                .controlSize(.small)
                .accessibilityLabel("Start left")

                Button(intent: StartRightFeedIntent()) {
                    Text("R")
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(WidgetAccent.color)
                .controlSize(.small)
                .accessibilityLabel("Start right")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var circularView: some View {
        ZStack {
            if entry.snapshot.hasActiveFeeding {
                Image(.milkIcon)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 26)
            } else if let end = entry.snapshot.lastFeedEndedAt {
                VStack(spacing: 0) {
                    Image(.milkIcon)
                        .resizable()
                        .scaledToFit()
                        .frame(height: 16)
                    Text(roundedAgoString(from: end, compact: true))
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .minimumScaleFactor(0.65)
                        .lineLimit(1)
                }
            } else {
                Image(.milkIcon)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 28)
            }
        }
        .containerBackground(for: .widget) {
            AccessoryWidgetBackground()
        }
        .widgetURL(entry.snapshot.hasActiveFeeding ? FeedBagDeepLink.openActiveFeeding : URL(string: "\(FeedBagDeepLink.urlScheme)://"))
    }

    /// Home screen small: header (icon + Feedings or “In progress”), timer / controls.
    private var smallHomeView: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 6) {
                Image(.milkIcon)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 28)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    if entry.snapshot.hasActiveFeeding {
                        Text("In progress")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text("Feedings")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        if entry.snapshot.hasAnyFeedingHistory, entry.snapshot.lastFeedEndedAt == nil {
                            Text("—")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if entry.snapshot.hasActiveFeeding,
               let activeState = FeedBagActivityPersistence.loadActiveFeedingSnapshot(),
               activeState.isActive
            {
                Text(homeActiveFeedingElapsedLabel(activeState))
                    .font(.system(.largeTitle, design: .rounded).weight(.bold))
                    .foregroundStyle(WidgetAccent.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.34)
                    .padding(.top, 8)

                if let line = homeLastFeedSummaryLine(
                    total: entry.snapshot.lastFeedTotalDuration,
                    started: entry.snapshot.lastFeedStartingSide
                ) {
                    Text(line)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .padding(.top, 4)
                }

                Spacer(minLength: 0)

                homeActiveSessionControlRow(state: activeState)
            } else if entry.snapshot.hasActiveFeeding {
                Text("Feeding")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(WidgetAccent.color)
                    .padding(.top, 8)
                Text("Open app")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else if let end = entry.snapshot.lastFeedEndedAt {
                Text(homeMainTimerString(from: end))
                    .font(
                        homeMainTimerIsUnderOneMinute(from: end)
                            ? .title3.weight(.semibold)
                            : .system(.largeTitle, design: .rounded).weight(.bold)
                    )
                    .foregroundStyle(WidgetAccent.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.34)
                    .padding(.top, 8)

                if let line = homeLastFeedSummaryLine(
                    total: entry.snapshot.lastFeedTotalDuration,
                    started: entry.snapshot.lastFeedStartingSide
                ) {
                    Text(line)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .padding(.top, 4)
                }

                Spacer(minLength: 0)

                homeSmallSideButtons
            } else if !entry.snapshot.hasAnyFeedingHistory {
                Text("No feedings")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)
                Spacer(minLength: 0)
                homeSmallSideButtons
            } else {
                Text("Ready")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(WidgetAccent.color)
                    .padding(.top, 8)
                Spacer(minLength: 0)
                homeSmallSideButtons
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(16)
        .containerBackground(for: .widget) {
            Color.clear
        }
        .widgetURL(entry.snapshot.hasActiveFeeding ? FeedBagDeepLink.openActiveFeeding : URL(string: "\(FeedBagDeepLink.urlScheme)://"))
    }

    private var homeSmallSideButtons: some View {
        HStack(spacing: 6) {
            Button(intent: StartLeftFeedIntent()) {
                Text("L")
                    .font(.caption.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 24)
            }
            .buttonStyle(.bordered)
            .tint(WidgetAccent.color)
            .controlSize(.mini)

            Button(intent: StartRightFeedIntent()) {
                Text("R")
                    .font(.caption.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 24)
            }
            .buttonStyle(.bordered)
            .tint(WidgetAccent.color)
            .controlSize(.mini)
        }
        .padding(.top, 4)
        .accessibilityElement(children: .contain)
    }

    private func homeActiveSessionControlRow(state: FeedingActivityAttributes.ContentState) -> some View {
        HStack(spacing: 4) {
            Button(intent: ToggleBreastSideIntent()) {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 28)
            }
            .buttonStyle(.bordered)
            .tint(WidgetAccent.color)
            .controlSize(.mini)
            .accessibilityLabel("Switch side")

            if state.isPaused {
                Button(intent: ResumeFeedingIntent()) {
                    Image(systemName: "play.fill")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 28)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .controlSize(.mini)
                .accessibilityLabel("Resume feeding")
            } else {
                Button(intent: PauseFeedingIntent()) {
                    Image(systemName: "pause.fill")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 28)
                }
                .buttonStyle(.bordered)
                .tint(WidgetAccent.color)
                .controlSize(.mini)
                .accessibilityLabel("Pause feeding")
            }

            Button(intent: EndFeedingIntent()) {
                Image(systemName: "stop.fill")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 28)
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .controlSize(.mini)
            .accessibilityLabel("End feeding")
        }
        .padding(.top, 4)
    }
}

