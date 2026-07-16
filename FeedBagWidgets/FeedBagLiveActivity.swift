//
//  FeedBagLiveActivity.swift
//  FeedBagWidgetsExtension
//

import ActivityKit
import AppIntents
import CoreText
import SwiftUI
import UIKit
import WidgetKit

/// SwiftUI color from the user’s app accent (mirrored into the App Group from Settings).
private enum LiveActivityAccent {
    static var color: Color {
        Color(uiColor: FeedBagAccentStorage.accentForLiveActivityUI().uiColor)
    }
}

// MARK: - Idle copy

private enum IdleLiveActivityCopy {
    /// Session length + starting side on one line, e.g. `12m · L`.
    static func idleSessionSummary(total: TimeInterval?, started: BreastSide?) -> String? {
        let durationPart: String? = {
            guard let total = total else { return nil }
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
        case let (d?, s?):
            return "\(d) · \(s)"
        case let (d?, nil):
            return d
        case let (nil, s?):
            return s
        case (nil, nil):
            return nil
        }
    }
}

/// Elapsed time since `lastFeedEndedAt` for idle Live Activities.
/// `TimelineView` stops after a couple of ticks (FB15590204).
/// One interpolated `Text` (`"\(date, style: .timer) ago"`) keeps the duration and “ago” tight; `Text(…, style: .relative)` can insert a large gap between segments in Live Activities.
private struct IdleSinceLastFeedTimer: View {
    let endedAt: Date
    var font: Font
    var textAlignment: TextAlignment = .leading
    /// When set, matches `CompactIslandElapsed` width so idle/active compact trailing align in the island.
    var fixedWidth: CGFloat? = nil

    var body: some View {
        let text = Text("\(endedAt, style: .timer) ago")
            .font(font)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.75)

        Group {
            if let fixedWidth {
                text.frame(width: fixedWidth, alignment: .trailing)
            } else {
                text.multilineTextAlignment(textAlignment)
            }
        }
    }
}

// MARK: - Elapsed time (segment-frozen left/right in `ContentState`)

private func mmssString(totalSeconds: Int) -> String {
    let secs = max(0, totalSeconds)
    let m = secs / 60
    let s = secs % 60
    return String(format: "%d:%02d", m, s)
}

private struct TotalElapsedLabel: View {
    let state: FeedingActivityAttributes.ContentState
    var font: Font = .body
    var alignment: TextAlignment = .trailing

    var body: some View {
        Group {
            if state.isPaused {
                Text(mmssString(totalSeconds: Int(state.leftDuration + state.rightDuration)))
            } else {
                Text(
                    state.sideStartedAt.addingTimeInterval(-(state.leftDuration + state.rightDuration)),
                    style: .timer
                )
            }
        }
        .font(font)
        .monospacedDigit()
        .multilineTextAlignment(alignment)
        .contentTransition(.numericText())
    }
}

/// Rounded semibold ~14pt with tabular digits, matching `CompactIslandElapsed`’s SwiftUI font stack for sizing.
private enum CompactIslandElapsedMetrics {
    private static let pointSize: CGFloat = 14

    private static let uiFont: UIFont = {
        let base = UIFont.systemFont(ofSize: pointSize, weight: .semibold)
        let rounded =
            base.fontDescriptor.withDesign(.rounded)
            ?? base.fontDescriptor
        let monospacedDigitSettings: [[UIFontDescriptor.FeatureKey: Int]] = [
            [
                .featureIdentifier: kNumberSpacingType,
                .typeIdentifier: kMonospacedNumbersSelector,
            ],
        ]
        let descriptor = rounded.addingAttributes([
            .featureSettings: monospacedDigitSettings,
        ])
        return UIFont(descriptor: descriptor, size: pointSize)
    }()

    /// Running & sub-hour: `m:ss` through `59:59` (`Text(…, style: .timer)` matches this shape on the island).
    /// At 1h+ use `H:MM:SS`. Paused uses `compactElapsedLabel` (`m:ss` / `h:mm`).
    private static func sizingString(totalSeconds: Int, isRunningTimer: Bool) -> String {
        let secs = max(0, totalSeconds)
        if isRunningTimer {
            let h = secs / 3600
            let m = (secs % 3600) / 60
            let s = secs % 60
            if h == 0 {
                return String(format: "%d:%02d", m, s)
            }
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return compactElapsedLabel(totalSeconds: secs)
    }

    static func frameWidth(for state: FeedingActivityAttributes.ContentState, referenceNow: Date = .now) -> CGFloat {
        let sessionStart = state.sideStartedAt.addingTimeInterval(-(state.leftDuration + state.rightDuration))
        let totalSeconds: Int
        if state.isPaused {
            totalSeconds = Int(state.leftDuration + state.rightDuration)
        } else {
            totalSeconds = Int(referenceNow.timeIntervalSince(sessionStart))
        }
        let label = sizingString(totalSeconds: totalSeconds, isRunningTimer: !state.isPaused)
        let textWidth = (label as NSString).size(withAttributes: [.font: uiFont]).width
        let floorLabel: String
        if state.isPaused {
            floorLabel = "0:00"
        } else if totalSeconds < 3600 {
            floorLabel = "0:00"
        } else {
            floorLabel = "0:00:00"
        }
        let floorWidth = (floorLabel as NSString).size(withAttributes: [.font: uiFont]).width
        let slack: CGFloat = 3
        return max(ceil(textWidth) + slack, ceil(floorWidth) + slack)
    }
}

/// Compact Dynamic Island elapsed timer. `Text(…, style: .timer)` ticks on its own; the **frame** must still
/// track elapsed time so widths grow at `9:59` → `10:00` (extra digit). `TimelineView` re-measures every second.
private struct CompactIslandElapsed: View {
    let state: FeedingActivityAttributes.ContentState
    private static let font = Font.system(size: 14, weight: .semibold, design: .rounded)

    private var sessionStartForTimer: Date {
        state.sideStartedAt.addingTimeInterval(-(state.leftDuration + state.rightDuration))
    }

    var body: some View {
        if state.isPaused {
            pausedElapsed
        } else {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                runningElapsed(referenceNow: context.date)
            }
        }
    }

    private var pausedElapsed: some View {
        Group {
            Text(compactElapsedLabel(totalSeconds: Int(state.leftDuration + state.rightDuration)))
        }
        .font(Self.font)
        .monospacedDigit()
        .foregroundStyle(.white)
        .lineLimit(1)
        .frame(width: CompactIslandElapsedMetrics.frameWidth(for: state), alignment: .trailing)
    }

    private func runningElapsed(referenceNow: Date) -> some View {
        Group {
            Text(sessionStartForTimer, style: .timer)
        }
        .font(Self.font)
        .monospacedDigit()
        .foregroundStyle(.white)
        .lineLimit(1)
        .frame(
            width: CompactIslandElapsedMetrics.frameWidth(for: state, referenceNow: referenceNow),
            alignment: .trailing
        )
    }
}

/// Shorter than `m:ss` when over an hour: `h:mm` avoids a third segment widening the pill.
private func compactElapsedLabel(totalSeconds: Int) -> String {
    let secs = max(0, totalSeconds)
    let h = secs / 3600
    let m = (secs % 3600) / 60
    let s = secs % 60
    if h > 0 { return String(format: "%d:%02d", h, m) }
    return String(format: "%d:%02d", m, s)
}

// MARK: - Per-breast duration helpers

private enum SideDurationFormatter {
    static func format(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d:%02d", m, s)
    }

    static func frozenDuration(for side: BreastSide, state: FeedingActivityAttributes.ContentState) -> TimeInterval {
        side == .left ? state.leftDuration : state.rightDuration
    }
}

private struct SideDurationView: View {
    private static let timerColumnWidth: CGFloat = 54

    let side: BreastSide
    let state: FeedingActivityAttributes.ContentState
    var font: Font = .subheadline.weight(.semibold)

    var body: some View {
        let isActiveSide = state.currentSide == side
        let baseFrozen = SideDurationFormatter.frozenDuration(for: side, state: state)

        HStack(spacing: 3) {
            Text(side == .left ? "L" : "R")
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(isActiveSide ? LiveActivityAccent.color : .secondary)
            Group {
                if state.isActive, isActiveSide, !state.isPaused {
                    Text(state.sideStartedAt.addingTimeInterval(-baseFrozen), style: .timer)
                        .foregroundStyle(.white)
                } else {
                    Text(SideDurationFormatter.format(Int(baseFrozen)))
                        .foregroundStyle(isActiveSide ? .white : .white.opacity(0.6))
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .frame(width: Self.timerColumnWidth, alignment: .leading)
        }
        .font(font)
        .monospacedDigit()
    }
}

/// Raster milk artwork for Live Activity (widget bundles its own `Assets.xcassets`).
private struct LiveActivityMilkIcon: View {
    var sideLength: CGFloat

    var body: some View {
        Image(.milkIcon)
            .renderingMode(.original)
            .resizable()
            .scaledToFit()
            .frame(width: sideLength, height: sideLength)
            .accessibilityHidden(true)
    }
}

// MARK: - Widget Entry Point

struct FeedBagLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FeedingActivityAttributes.self) { context in
            LockScreenFeedingView(state: context.state)
                .activityBackgroundTint(.black.opacity(0.6))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(context.state.isActive ? FeedBagDeepLink.openActiveFeeding : nil)
        } dynamicIsland: { context in
            let s = context.state
            return DynamicIsland {
                // Avoid `EmptyView()` / `.center`-only content: on device that can render a blank black expansion.
                DynamicIslandExpandedRegion(.leading) {
                    if s.isActive {
                        HStack(alignment: .center, spacing: 10) {
                            LiveActivityMilkIcon(sideLength: 40)
                            VStack(alignment: .leading, spacing: 4) {
                                SideDurationView(side: .left, state: s, font: .subheadline.weight(.semibold))
                                SideDurationView(side: .right, state: s, font: .subheadline.weight(.semibold))
                            }
                        }
                        .padding(.top, 10)
                        .padding(.bottom, 4)
                        .padding(.leading, 6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    } else {
                        HStack(alignment: .top, spacing: 8) {
                            LiveActivityMilkIcon(sideLength: 40)
                            VStack(alignment: .leading, spacing: 4) {
                                if let summary = IdleLiveActivityCopy.idleSessionSummary(
                                    total: s.lastFeedTotalDuration,
                                    started: s.lastFeedStartingSide
                                ) {
                                    Text(summary)
                                        .font(.title2.weight(.bold))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.85)
                                }
                            }
                        }
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.top, 12)
                        .padding(.bottom, 4)
                        .padding(.leading, 6)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if s.isActive {
                        TotalElapsedLabel(
                            state: s,
                            font: .title3.weight(.bold),
                            alignment: .trailing
                        )
                        .foregroundStyle(.white)
                        .padding(.top, 10)
                        .padding(.bottom, 4)
                        .padding(.trailing, 6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    } else if let end = s.lastFeedEndedAt {
                        IdleSinceLastFeedTimer(
                            endedAt: end,
                            font: .title2.weight(.semibold),
                            textAlignment: .trailing
                        )
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(.top, 12)
                        .padding(.bottom, 8)
                        .padding(.trailing, 6)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    islandButtons(state: s)
                        .padding(.top, 4)
                        .padding(.bottom, 3)
                }
            } compactLeading: {
                Group {
                    if s.isActive {
                        if s.isPaused {
                            HStack(spacing: 3) {
                                LiveActivityMilkIcon(sideLength: 15)
                                Image(systemName: "pause.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                Text(s.currentSide == .left ? "L" : "R")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(LiveActivityAccent.color)
                            }
                        } else {
                            HStack(spacing: 4) {
                                LiveActivityMilkIcon(sideLength: 15)
                                Text(s.currentSide == .left ? "L" : "R")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(LiveActivityAccent.color)
                            }
                        }
                    } else {
                        LiveActivityMilkIcon(sideLength: 20)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .center)
            } compactTrailing: {
                Group {
                    if s.isActive {
                        CompactIslandElapsed(state: s)
                    } else if let end = s.lastFeedEndedAt {
                        IdleSinceLastFeedTimer(
                            endedAt: end,
                            font: .system(size: 12, weight: .semibold, design: .rounded),
                            textAlignment: .trailing,
                            fixedWidth: 56
                        )
                        .foregroundStyle(.white)
                    } else {
                        Text(verbatim: " ")
                            .font(.system(size: 1))
                            .frame(width: 2)
                    }
                }
            } minimal: {
                ZStack(alignment: .bottomTrailing) {
                    LiveActivityMilkIcon(sideLength: 20)
                    if s.isActive && s.isPaused {
                        Image(systemName: "pause.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white)
                            .offset(x: 1, y: 1)
                    }
                }
            }
            .widgetURL(s.isActive ? FeedBagDeepLink.openActiveFeeding : nil)
        }
    }
}

// MARK: - Lock Screen / Banner View

private struct LockScreenFeedingView: View {
    let state: FeedingActivityAttributes.ContentState

    var body: some View {
        if state.isActive {
            activeLockScreenView
        } else {
            idleLockScreenView
        }
    }

    private var activeLockScreenView: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 6) {
                LiveActivityMilkIcon(sideLength: 34)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Feeding")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text(state.currentSide == .left ? "Left" : "Right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(LiveActivityAccent.color)
                }
                .fixedSize(horizontal: true, vertical: false)

                TotalElapsedLabel(
                    state: state,
                    font: .system(.largeTitle, design: .rounded).weight(.bold),
                    alignment: .trailing
                )
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }

            ActiveFeedingControlBar(state: state)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    private var idleLockScreenView: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    if let end = state.lastFeedEndedAt {
                        IdleSinceLastFeedTimer(
                            endedAt: end,
                            font: .title3.weight(.semibold),
                            textAlignment: .leading
                        )
                        .foregroundStyle(LiveActivityAccent.color)
                        .minimumScaleFactor(0.75)
                        if let summary = IdleLiveActivityCopy.idleSessionSummary(
                            total: state.lastFeedTotalDuration,
                            started: state.lastFeedStartingSide
                        ) {
                            Text(summary)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.88)
                        }
                    } else {
                        Text("Ready")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(.white)
                    }
                }
                Spacer(minLength: 8)
                LiveActivityMilkIcon(sideLength: 34)
                    .opacity(0.9)
                    .padding(.top, 2)
            }

            HStack(spacing: 10) {
                StartLeftButton()
                StartRightButton()
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }
}

// MARK: - Dynamic Island Buttons

@ViewBuilder
private func islandButtons(state: FeedingActivityAttributes.ContentState) -> some View {
    if state.isActive {
        // One row: expanded island bottom height is small; a second row was clipping the End button.
        ActiveFeedingControlBar(state: state)
    } else {
        HStack(spacing: 8) {
            StartLeftButton()
            StartRightButton()
        }
    }
}

// MARK: - Active feeding controls (Dynamic Island + lock screen)

private struct ActiveFeedingControlBar: View {
    private static let islandControlHeight: CGFloat = 36

    let state: FeedingActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 6) {
            if state.isPaused {
                Button(intent: ResumeFeedingIntent()) {
                    Label("Resume feeding", systemImage: "play.fill")
                        .labelStyle(.iconOnly)
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: Self.islandControlHeight)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .clipShape(Capsule())
                .controlSize(.small)
            } else {
                Button(intent: PauseFeedingIntent()) {
                    Label("Pause feeding", systemImage: "pause.fill")
                        .labelStyle(.iconOnly)
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: Self.islandControlHeight)
                }
                .buttonStyle(.bordered)
                .tint(LiveActivityAccent.color)
                .clipShape(Capsule())
                .controlSize(.small)
            }
            Button(intent: ToggleBreastSideIntent()) {
                Label("Switch side", systemImage: "arrow.left.arrow.right")
                    .labelStyle(.iconOnly)
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: Self.islandControlHeight)
            }
            .buttonStyle(.bordered)
            .tint(LiveActivityAccent.color)
            .clipShape(Capsule())
            .controlSize(.small)

            Button(intent: EndFeedingIntent()) {
                Label("End feeding", systemImage: "stop.fill")
                    .labelStyle(.iconOnly)
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: Self.islandControlHeight)
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .clipShape(Capsule())
            .controlSize(.small)
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - Button Components

private struct StartLeftButton: View {
    var body: some View {
        Button(intent: StartLeftFeedIntent()) {
            Label("Left", systemImage: "l.circle.fill")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(LiveActivityAccent.color)
        .clipShape(Capsule())
    }
}

private struct StartRightButton: View {
    var body: some View {
        Button(intent: StartRightFeedIntent()) {
            Label("Right", systemImage: "r.circle.fill")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(LiveActivityAccent.color)
        .clipShape(Capsule())
    }
}
