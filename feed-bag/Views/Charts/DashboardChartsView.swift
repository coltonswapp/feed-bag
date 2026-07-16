//
//  DashboardChartsView.swift
//  feed-bag
//

import Charts
import Combine
import SwiftUI
import UIKit

/// Holds dashboard data so `DashboardViewController` can update with `withAnimation` (replacing `rootView` would skip transitions).
final class DashboardChartsState: ObservableObject {
    @Published var stats: FeedingStatistics
    @Published var diaperStats: DiaperStatistics
    @Published var accent: AppAccentColor
    let isSingleCalendarDay: Bool
    let extraScrollTopInset: CGFloat

    init(
        stats: FeedingStatistics,
        diaperStats: DiaperStatistics,
        accent: AppAccentColor,
        isSingleCalendarDay: Bool,
        extraScrollTopInset: CGFloat
    ) {
        self.stats = stats
        self.diaperStats = diaperStats
        self.accent = accent
        self.isSingleCalendarDay = isSingleCalendarDay
        self.extraScrollTopInset = extraScrollTopInset
    }
}

struct DashboardChartsView: View {
    @ObservedObject var state: DashboardChartsState
    @Environment(\.displayScale) private var displayScale

    /// Disables the outer `ScrollView` while scrubbing a chart so vertical scroll doesn’t steal the gesture.
    @State private var lockOuterScrollForChart = false

    private var stats: FeedingStatistics { state.stats }
    private var diaperStats: DiaperStatistics { state.diaperStats }
    private var accent: AppAccentColor { state.accent }
    private var isSingleCalendarDay: Bool { state.isSingleCalendarDay }
    private var extraScrollTopInset: CGFloat { state.extraScrollTopInset }

    private var accentColor: Color { Color(accent.uiColor) }
    private var leftBarColor: Color { accentColor.opacity(0.55) }
    private var rightBarColor: Color { accentColor }
    private var diaperWetColor: Color { accentColor.opacity(0.45) }
    private var diaperDirtyColor: Color { accentColor.opacity(0.78) }
    private var diaperBothColor: Color { accentColor }

    /// Wrapper so `.animation(_:value:)` has a single `Equatable` value (tuple of statistics is not accepted here on all Swift versions).
    private struct DashboardAnimationToken: Equatable {
        let feeding: FeedingStatistics
        let diaper: DiaperStatistics
    }

    private var dashboardAnimationValue: DashboardAnimationToken {
        DashboardAnimationToken(feeding: stats, diaper: diaperStats)
    }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Group {
                        statisticsScopeNote
                        overviewSection
                        if stats.summary.breastSessionCount > 0 {
                            breastDistributionSection
                        }
                        if stats.range == .calendarWeek {
                            chartSection("Feeds per day") {
                                DailyFeedCountChart(
                                    stats: stats,
                                    accentColor: accentColor,
                                    lockParentScroll: $lockOuterScrollForChart
                                )
                            }
                            chartSection("Daily feeding time") {
                                DailyFeedingChart(
                                    stats: stats,
                                    accentColor: accentColor,
                                    lockParentScroll: $lockOuterScrollForChart
                                )
                            }
                            diaperOverviewSection
                            chartSection("Diapers per day") {
                                DailyDiaperCountChart(
                                    diaperStats: diaperStats,
                                    accentColor: accentColor,
                                    lockParentScroll: $lockOuterScrollForChart
                                )
                            }
                        } else {
                            chartSection("Feeds") {
                                SessionFeedingChart(
                                    stats: stats,
                                    leftBarColor: leftBarColor,
                                    rightBarColor: rightBarColor,
                                    accentColor: accentColor,
                                    lockParentScroll: $lockOuterScrollForChart
                                )
                            }
                            diaperOverviewSection
                            chartSection("Diapers by time") {
                                SessionDiaperChart(
                                    diaperStats: diaperStats,
                                    wetColor: diaperWetColor,
                                    dirtyColor: diaperDirtyColor,
                                    bothColor: diaperBothColor,
                                    accentColor: accentColor,
                                    lockParentScroll: $lockOuterScrollForChart
                                )
                            }
                        }
                    }
                    .animation(
                        .spring(response: 0.42, dampingFraction: 0.86),
                        value: dashboardAnimationValue
                    )
                }
                .padding(.horizontal, 16)
                .padding(.top, geo.safeAreaInsets.top + 12 + extraScrollTopInset)
                .padding(.bottom, 12)
            }
            .scrollDisabled(lockOuterScrollForChart)
            .scrollContentBackground(.hidden)
            .background(Color(uiColor: .systemGroupedBackground))
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .ignoresSafeArea(edges: .top)
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
    }

    private var statisticsScopeNote: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Statistics")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            Text(
                isSingleCalendarDay
                    ? "Feeding and diaper totals and charts for this calendar day. Baths and other entries are not included."
                    : "Feeding and diaper totals and charts for the selected period. Baths and other entries are not included."
            )
            .font(.caption)
            .foregroundStyle(.tertiary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 4)
    }

    // MARK: - Overview

    private var overviewSection: some View {
        let s = stats.summary
        return section("Feeds & time") {
            VStack(spacing: 0) {
                metricRow {
                    metricCell(label: "Feeds", count: s.sessionCount)
                    metricCell(label: "Total Time", value: Self.formatDuration(s.totalDuration))
                    metricCell(label: "Avg Feed", value: s.averageSession.map(Self.formatDuration) ?? "—")
                }
                if s.bottleFeedCount > 0 {
                    cardDivider
                    metricRow {
                        metricCell(label: "Breast", count: s.breastSessionCount)
                        metricCell(label: "Bottle", count: s.bottleFeedCount)
                        metricCell(label: "Bottle vol", value: Self.formatBottleVolumeTotal(s.totalBottleVolumeML))
                    }
                }
                cardDivider
                metricRow {
                    metricCell(label: "Longest Feed", value: s.longestSession.map(Self.formatDuration) ?? "—")
                    metricCell(label: "Shortest Feed", value: s.shortestSession.map(Self.formatDuration) ?? "—")
                }
            }
        }
    }

    // MARK: - Breast distribution

    private var breastDistributionSection: some View {
        let s = stats.summary
        let totalStarts = s.startsLeftFirst + s.startsRightFirst
        let leftPct = totalStarts > 0 ? Int(round(Double(s.startsLeftFirst) / Double(totalStarts) * 100)) : 0
        let rightPct = totalStarts > 0 ? 100 - leftPct : 0

        return VStack(alignment: .leading, spacing: 18) {
            section("Left") {
                metricRow {
                    breastSideMetrics(
                        total: s.totalLeft,
                        averageWhenUsed: s.averageLeftWhenUsed,
                        startsPct: leftPct
                    )
                }
            }
            section("Right") {
                metricRow {
                    breastSideMetrics(
                        total: s.totalRight,
                        averageWhenUsed: s.averageRightWhenUsed,
                        startsPct: rightPct
                    )
                }
            }
        }
    }

    // MARK: - Diapers

    private var diaperOverviewSection: some View {
        let s = diaperStats.summary
        return section("Diapers") {
            metricRow {
                metricCell(label: "Total", count: s.totalCount)
                metricCell(label: "Wet", value: "\(s.wetCount)")
                metricCell(label: "Dirty", value: "\(s.dirtyCount)")
            }
        }
    }

    // MARK: - Layout primitives

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
                .tracking(0.4)
            card { content() }
        }
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground)))
    }

    private func metricRow<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 0) {
            content()
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 12)
    }

    private func metricCell(label: String, count: Int) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("\(count)")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .contentTransition(.numericText(countsDown: false))
        }
        .frame(maxWidth: .infinity)
    }

    private func metricCell(label: String, value: String, detail: String? = nil) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            metricValueText(value)
            if let detail {
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func breastSideMetrics(
        total: TimeInterval,
        averageWhenUsed: TimeInterval?,
        startsPct: Int
    ) -> some View {
        HStack(spacing: 0) {
                breastMetricColumn(
                    header: "Total",
                    value: Self.formatDuration(total),
                    isDuration: true
                )
                breastMetricColumn(
                    header: "Avg",
                    value: averageWhenUsed.map(Self.formatDuration) ?? "—",
                    isDuration: true
                )
                breastMetricColumn(
                    header: "Starts",
                value: "\(startsPct)%",
                isDuration: false
            )
        }
    }

    /// `42%` split so the number can use `numericText` while `%` interpolates separately.
    @ViewBuilder
    private func startsPercentMetricText(_ value: String) -> some View {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasSuffix("%"), trimmed.count > 1 {
            let num = String(trimmed.dropLast())
            HStack(spacing: 0) {
                Text(num)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .contentTransition(.numericText(countsDown: false))
                Text("%")
                    .font(.system(size: 20 * 0.82, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .contentTransition(.interpolate)
            }
            .minimumScaleFactor(0.55)
            .lineLimit(1)
        } else {
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
                .minimumScaleFactor(0.55)
                .lineLimit(1)
                .contentTransition(.interpolate)
        }
    }

    private func breastMetricColumn(
        header: String,
        value: String,
        isDuration: Bool
    ) -> some View {
        VStack(spacing: 2) {
            Text(header)
                .font(.caption)
                .foregroundStyle(.secondary)
            if isDuration {
                metricValueText(value)
            } else {
                startsPercentMetricText(value)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// Durations split into digit runs + unit letters so `numericText` can roll; units stay small/secondary like `DurationDisplayAttributedString`.
    @ViewBuilder
    private func metricValueText(_ value: String) -> some View {
        if value == "—" {
            Text(value)
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
                .contentTransition(.interpolate)
        } else {
            durationMetricValueRow(value)
                .minimumScaleFactor(0.55)
                .lineLimit(1)
        }
    }

    private static let durationDigitSize: CGFloat = 20
    private static let durationUnitSize: CGFloat = 20 * 0.82

    /// Tokens like `2h` / `34m` from `formatDuration` — digit and unit are separate `Text` for content transitions.
    private func durationMetricValueRow(_ plain: String) -> some View {
        let tokens = Self.durationTokens(from: plain)
        return Group {
            if tokens.isEmpty {
                Text(plain)
                    .font(.system(size: Self.durationDigitSize, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .contentTransition(.interpolate)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    ForEach(Array(tokens.enumerated()), id: \.offset) { index, token in
                        if index > 0 {
                            Text(" ")
                                .font(.system(size: Self.durationDigitSize, weight: .bold, design: .rounded))
                        }
                        HStack(alignment: .firstTextBaseline, spacing: 0) {
                            Text(token.digits)
                                .font(.system(size: Self.durationDigitSize, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.primary)
                                .contentTransition(.numericText(countsDown: false))
                            Text(token.unit)
                                .font(.system(size: Self.durationUnitSize, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                                .contentTransition(.interpolate)
                        }
                    }
                }
            }
        }
    }

    private struct DurationToken: Equatable {
        let digits: String
        let unit: String
    }

    /// Parses strings such as `2h 34m`, `14m 22s`, `45s` into digit + unit pairs.
    private static func durationTokens(from plain: String) -> [DurationToken] {
        guard let regex = try? NSRegularExpression(pattern: #"\d+[hms]"#) else { return [] }
        let ns = plain as NSString
        let matches = regex.matches(in: plain, range: NSRange(location: 0, length: ns.length))
        return matches.compactMap { match -> DurationToken? in
            let token = ns.substring(with: match.range)
            guard let last = token.last, "hms".contains(last) else { return nil }
            return DurationToken(digits: String(token.dropLast()), unit: String(last))
        }
    }

    private var cardDivider: some View {
        Rectangle()
            .fill(Color(uiColor: .separator).opacity(0.4))
            .frame(height: 1 / displayScale)
            .padding(.horizontal, 12)
    }

    // MARK: - Charts

    private func chartSection<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        section(title) {
            content()
                .frame(height: 220)
                .padding(16)
        }
    }

    private var emptyChartLabel: some View {
        Text("No feedings in this range")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Formatting

    /// Unambiguous duration labels: hours/minutes or minutes/seconds (never bare `m:s`).
    nonisolated static func formatDuration(_ t: TimeInterval) -> String {
        let total = Int(t.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return m > 0 ? "\(h)h \(m)m" : "\(h)h"
        }
        if m > 0 {
            return s > 0 ? "\(m)m \(s)s" : "\(m)m"
        }
        return "\(s)s"
    }

    /// Formats a **minute** total (e.g. chart Y values) using the same rules as `formatDuration`.
    nonisolated static func formatDurationFromMinutes(_ minutes: Double) -> String {
        formatDuration(minutes * 60)
    }

    static func formatBottleVolumeTotal(_ ml: Double) -> String {
        guard ml > 0 else { return "—" }
        return UserSettings.bottleVolumeDisplayUnit.format(volumeML: ml)
    }
}

// MARK: - Interactive charts (drag to inspect)

private enum ChartScrub {
    /// Horizontal movement must exceed this fraction of vertical to count as chart scrub (vs vertical scroll).
    static let horizontalDominanceRatio: CGFloat = 0.42
    /// Movement smaller than this is treated as a tap (one-shot selection).
    static let tapDistanceThreshold: CGFloat = 12
    /// Tooltip max width — keep small so it doesn’t cover the bar under the scrub line.
    static let tooltipMaxWidth: CGFloat = 118
    /// Rough intrinsic height for positioning the floating tooltip near the finger.
    static let tooltipEstimatedHeight: CGFloat = 76
    /// Opacity for bar segments when another bar/session is scrub-selected.
    static let dimmedBarOpacity: Double = 0.22
}

/// Center of the tooltip in overlay coordinates: placed **beside** the scrub line (not on top of the bar), as high as the plot allows.
private func chartTooltipCenter(anchor: CGPoint, plot: CGRect) -> CGPoint {
    let w = ChartScrub.tooltipMaxWidth
    let h = ChartScrub.tooltipEstimatedHeight
    let halfW = w / 2
    let gapFromRule: CGFloat = 6
    let edgeInset: CGFloat = 2
    // Prefer to the right of the rule so the bar and vertical line stay visible; flip left if needed.
    var cx = anchor.x + gapFromRule + halfW
    if cx + halfW > plot.maxX - edgeInset {
        cx = anchor.x - gapFromRule - halfW
    }
    cx = min(max(cx, plot.minX + halfW + edgeInset), plot.maxX - halfW - edgeInset)
    var cy = plot.minY + h / 2
    if cy + h / 2 > plot.maxY - edgeInset {
        cy = plot.maxY - edgeInset - h / 2
    }
    return CGPoint(x: cx, y: cy)
}

/// Transparent layer over the **plot area only** with tap + drag scrub, scroll-vs-scrub hysteresis, and parent scroll lock.
private struct ChartPlotScrubLayer: View {
    let plotFrame: CGRect
    @Binding var lockParentScroll: Bool
    @Binding var ruleXInGeometry: CGFloat?
    /// Finger position in the overlay (same space as `plotFrame`), so the tooltip can follow the drag.
    @Binding var scrubPointInGeometry: CGPoint?
    @State private var committedToScrub = false
    let onPlotLocalX: (CGFloat) -> Void
    /// Called when a scrub ends or after a short tap (so the tooltip can flash).
    let onGestureEnded: () -> Void

    var body: some View {
        Rectangle()
            .fill(Color.clear)
            .frame(width: plotFrame.width, height: plotFrame.height)
            .offset(x: plotFrame.minX, y: plotFrame.minY)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let dx = abs(value.translation.width)
                        let dy = abs(value.translation.height)
                        let localX = value.location.x
                        guard localX >= 0, localX <= plotFrame.width else { return }

                        if !committedToScrub {
                            if dx > dy * ChartScrub.horizontalDominanceRatio {
                                committedToScrub = true
                                lockParentScroll = true
                            } else if dy > 0, dx <= dy * ChartScrub.horizontalDominanceRatio {
                                return
                            }
                        }
                        guard committedToScrub else { return }

                        let localY = min(max(value.location.y, 0), plotFrame.height)
                        let finger = CGPoint(x: plotFrame.minX + localX, y: plotFrame.minY + localY)
                        ruleXInGeometry = finger.x
                        scrubPointInGeometry = finger
                        onPlotLocalX(localX)
                    }
                    .onEnded { value in
                        let wasScrub = committedToScrub
                        let localX = value.location.x
                        let inPlot = localX >= 0 && localX <= plotFrame.width
                            && value.location.y >= 0 && value.location.y <= plotFrame.height

                        committedToScrub = false
                        lockParentScroll = false
                        ruleXInGeometry = nil
                        scrubPointInGeometry = nil

                        if wasScrub {
                            onGestureEnded()
                            return
                        }

                        if inPlot {
                            let dist = hypot(value.translation.width, value.translation.height)
                            if dist < ChartScrub.tapDistanceThreshold {
                                let localY = min(max(value.location.y, 0), plotFrame.height)
                                let finger = CGPoint(x: plotFrame.minX + localX, y: plotFrame.minY + localY)
                                ruleXInGeometry = finger.x
                                scrubPointInGeometry = finger
                                onPlotLocalX(localX)
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                                    onGestureEnded()
                                }
                                return
                            }
                        }
                        onGestureEnded()
                    }
            )
    }
}

private struct GroupedFeedingSession: Identifiable, Equatable {
    let id: String
    let startTime: Date
    let leftMinutes: Double
    let rightMinutes: Double
    var totalMinutes: Double { leftMinutes + rightMinutes }
}

private func groupedFeedingSessions(from bars: [FeedingStatistics.SessionBarRow]) -> [GroupedFeedingSession] {
    var map: [String: (Date, Double, Double)] = [:]
    for row in bars {
        let cur = map[row.sessionId] ?? (row.startTime, 0, 0)
        let left = row.side == .left ? cur.1 + row.durationMinutes : cur.1
        let right = row.side == .right ? cur.2 + row.durationMinutes : cur.2
        map[row.sessionId] = (row.startTime, left, right)
    }
    return map.map { GroupedFeedingSession(id: $0.key, startTime: $0.value.0, leftMinutes: $0.value.1, rightMinutes: $0.value.2) }
        .sorted { $0.startTime < $1.startTime }
}

private func nearestGroupedSession(to date: Date, sessions: [GroupedFeedingSession]) -> GroupedFeedingSession? {
    guard !sessions.isEmpty else { return nil }
    return sessions.min(by: { abs($0.startTime.timeIntervalSince(date)) < abs($1.startTime.timeIntervalSince(date)) })
}

private enum FeedChartScrubSelection: Equatable {
    case breast(GroupedFeedingSession)
    case bottle(FeedingStatistics.BottleFeedBarRow)
}

private func nearestFeedChartScrubSelection(
    to date: Date,
    sessions: [GroupedFeedingSession],
    bottles: [FeedingStatistics.BottleFeedBarRow]
) -> FeedChartScrubSelection? {
    let breast = nearestGroupedSession(to: date, sessions: sessions)
    let bottle = bottles.min(by: {
        abs($0.startTime.timeIntervalSince(date)) < abs($1.startTime.timeIntervalSince(date))
    })
    switch (breast, bottle) {
    case (nil, nil): return nil
    case let (b?, nil): return .breast(b)
    case let (nil, o?): return .bottle(o)
    case let (b?, o?):
        let db = abs(b.startTime.timeIntervalSince(date))
        let dob = abs(o.startTime.timeIntervalSince(date))
        return db <= dob ? .breast(b) : .bottle(o)
    }
}

private func nearestDailyPoint(to date: Date, points: [FeedingStatistics.DailyPoint]) -> FeedingStatistics.DailyPoint? {
    let cal = Calendar.current
    let d0 = cal.startOfDay(for: date)
    guard !points.isEmpty else { return nil }
    return points.min(by: { abs($0.dayStart.timeIntervalSince(d0)) < abs($1.dayStart.timeIntervalSince(d0)) })
}

private func nearestDailyFeedCount(
    to date: Date,
    points: [FeedingStatistics.DailyFeedCountPoint]
) -> FeedingStatistics.DailyFeedCountPoint? {
    let cal = Calendar.current
    let d0 = cal.startOfDay(for: date)
    guard !points.isEmpty else { return nil }
    return points.min(by: { abs($0.dayStart.timeIntervalSince(d0)) < abs($1.dayStart.timeIntervalSince(d0)) })
}

private func nearestDiaperEvent(
    to date: Date,
    rows: [DiaperStatistics.DiaperEventRow]
) -> DiaperStatistics.DiaperEventRow? {
    guard !rows.isEmpty else { return nil }
    return rows.min(by: { abs($0.startTime.timeIntervalSince(date)) < abs($1.startTime.timeIntervalSince(date)) })
}

private func nearestDailyDiaperCount(
    to date: Date,
    points: [DiaperStatistics.DailyDiaperCountPoint]
) -> DiaperStatistics.DailyDiaperCountPoint? {
    let cal = Calendar.current
    let d0 = cal.startOfDay(for: date)
    guard !points.isEmpty else { return nil }
    return points.min(by: { abs($0.dayStart.timeIntervalSince(d0)) < abs($1.dayStart.timeIntervalSince(d0)) })
}

private struct DailyFeedCountChart: View {
    let stats: FeedingStatistics
    let accentColor: Color
    @Binding var lockParentScroll: Bool

    @State private var selectedDate: Date?
    @State private var ruleXInGeometry: CGFloat?
    @State private var scrubPointInGeometry: CGPoint?

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEE, MMM d"
        return f
    }()

    private var yAxisMax: Double {
        let m = stats.dailyFeedCounts.map(\.feedCount).max() ?? 0
        guard m > 0 else { return 1 }
        return Double(m) / 0.75
    }

    private var highlightedDayStart: Date? {
        guard let d = selectedDate,
              let p = nearestDailyFeedCount(to: d, points: stats.dailyFeedCounts) else { return nil }
        return p.dayStart
    }

    var body: some View {
        Group {
            if stats.dailyFeedCounts.allSatisfy({ $0.feedCount <= 0 }) {
                Text("No feedings in this range")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                chartBody
            }
        }
    }

    private var chartBody: some View {
        Chart(stats.dailyFeedCounts) { day in
            let isSelected = highlightedDayStart.map { Calendar.current.isDate($0, inSameDayAs: day.dayStart) } ?? false
            BarMark(
                x: .value("Day", day.dayStart, unit: .day),
                y: .value("Feeds", day.feedCount)
            )
            .foregroundStyle(accentColor.opacity(isSelected ? 1.0 : 0.5).gradient)
            .cornerRadius(4)
        }
        .chartYAxisLabel("Feeds")
        .chartXAxis {
            AxisMarks(values: .stride(by: .day)) { _ in
                AxisGridLine()
                AxisTick()
                AxisValueLabel(format: .dateTime.month(.abbreviated).day(), centered: true)
            }
        }
        .chartYScale(domain: 0...yAxisMax)
        .chartOverlay { proxy in
            GeometryReader { geo in
                let plot = proxy.plotFrame.map { geo[$0] } ?? .zero
                ZStack(alignment: .topLeading) {
                    if let x = ruleXInGeometry {
                        Path { p in
                            p.move(to: CGPoint(x: x, y: plot.minY))
                            p.addLine(to: CGPoint(x: x, y: plot.maxY))
                        }
                        .stroke(accentColor.opacity(0.55), lineWidth: 1.5)
                    }

                    if let d = selectedDate.flatMap({ nearestDailyFeedCount(to: $0, points: stats.dailyFeedCounts) }),
                       let anchor = scrubPointInGeometry {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(Self.dayFormatter.string(from: d.dayStart))
                                .font(.caption.weight(.semibold))
                            Text(String(format: "%d feeds", d.feedCount))
                                .font(.caption.weight(.medium))
                        }
                        .padding(8)
                        .frame(maxWidth: ChartScrub.tooltipMaxWidth, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(.ultraThinMaterial)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                        )
                        .position(chartTooltipCenter(anchor: anchor, plot: plot))
                    }

                    ChartPlotScrubLayer(
                        plotFrame: plot,
                        lockParentScroll: $lockParentScroll,
                        ruleXInGeometry: $ruleXInGeometry,
                        scrubPointInGeometry: $scrubPointInGeometry,
                        onPlotLocalX: { localX in
                            if let date: Date = proxy.value(atX: localX, as: Date.self) {
                                selectedDate = date
                            }
                        },
                        onGestureEnded: {
                            selectedDate = nil
                            ruleXInGeometry = nil
                            scrubPointInGeometry = nil
                        }
                    )
                }
            }
        }
    }
}

private struct SessionFeedingChart: View {
    let stats: FeedingStatistics
    let leftBarColor: Color
    let rightBarColor: Color
    let accentColor: Color
    @Binding var lockParentScroll: Bool

    @State private var selectedDate: Date?
    @State private var ruleXInGeometry: CGFloat?
    @State private var scrubPointInGeometry: CGPoint?

    /// Fixed chart height for bottle logs so they read as a light tick, not competing with nursing minutes.
    private static let bottleMarkMinutes: Double = 4

    private var sessions: [GroupedFeedingSession] {
        groupedFeedingSessions(from: stats.sessionBars)
    }

    private var bottleBarHalfWidth: TimeInterval {
        max(45, stats.interval.duration * 0.00022)
    }

    private var bottleMarkStyle: LinearGradient {
        LinearGradient(
            colors: [
                accentColor.opacity(0.3),
                accentColor.opacity(0.5),
            ],
            startPoint: .bottom,
            endPoint: .top
        )
    }

    /// Y upper bound so the tallest stacked bar uses ~75% of the plot (headroom above the max).
    private var yAxisMaxMinutes: Double {
        let breastMax = sessions.map(\.totalMinutes).max() ?? 0
        let floor = stats.bottleFeedBars.isEmpty ? 0 : Self.bottleMarkMinutes
        let m = max(breastMax, floor)
        guard m > 0 else { return 1 }
        return m / 0.75
    }

    private var scrubSelection: FeedChartScrubSelection? {
        guard let d = selectedDate else { return nil }
        return nearestFeedChartScrubSelection(to: d, sessions: sessions, bottles: stats.bottleFeedBars)
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f
    }()

    var body: some View {
        Group {
            if stats.sessionBars.isEmpty && stats.bottleFeedBars.isEmpty {
                Text("No feedings in this range")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                chartBody
            }
        }
    }

    private func breastRowOpacity(row: FeedingStatistics.SessionBarRow) -> Double {
        guard let scrubSelection else { return 1 }
        switch scrubSelection {
        case .breast(let g): return g.id == row.sessionId ? 1 : ChartScrub.dimmedBarOpacity
        case .bottle: return ChartScrub.dimmedBarOpacity
        }
    }

    private func bottleMarkOpacity(logId: String) -> Double {
        guard let scrubSelection else { return 1 }
        switch scrubSelection {
        case .breast: return ChartScrub.dimmedBarOpacity
        case .bottle(let bot): return bot.logId == logId ? 1 : ChartScrub.dimmedBarOpacity
        }
    }

    @ViewBuilder
    private var scrubTooltip: some View {
        if let sel = scrubSelection, let anchor = scrubPointInGeometry {
            switch sel {
            case .breast(let s):
                VStack(alignment: .leading, spacing: 4) {
                    Text(Self.timeFormatter.string(from: s.startTime))
                        .font(.caption.weight(.semibold))
                    Text(String(format: "Total %.0f min", s.totalMinutes))
                        .font(.caption.weight(.medium))
                    Text(String(format: "L %.0f min · R %.0f min", s.leftMinutes, s.rightMinutes))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(8)
                .frame(maxWidth: ChartScrub.tooltipMaxWidth, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(.ultraThinMaterial)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )
                .accessibilityElement(children: .combine)
            case .bottle(let bot):
                VStack(alignment: .leading, spacing: 4) {
                    Text(Self.timeFormatter.string(from: bot.startTime))
                        .font(.caption.weight(.semibold))
                    Text("Bottle")
                        .font(.caption.weight(.medium))
                    if let ml = bot.volumeML, ml > 0 {
                        Text(UserSettings.bottleVolumeDisplayUnit.format(volumeML: ml))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(8)
                .frame(maxWidth: ChartScrub.tooltipMaxWidth, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(.ultraThinMaterial)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var chartBody: some View {
        let halfWidth = bottleBarHalfWidth
        return Chart {
            ForEach(stats.sessionBars) { row in
                BarMark(
                    x: .value("Time", row.startTime),
                    y: .value("Minutes", row.durationMinutes),
                    stacking: .standard
                )
                .foregroundStyle(by: .value("Side", row.sideLabel))
                .opacity(breastRowOpacity(row: row))
            }
            ForEach(stats.bottleFeedBars) { bot in
                RectangleMark(
                    xStart: .value("Time", bot.startTime.addingTimeInterval(-halfWidth)),
                    xEnd: .value("Time", bot.startTime.addingTimeInterval(halfWidth)),
                    yStart: .value("Minutes", 0),
                    yEnd: .value("Minutes", Self.bottleMarkMinutes)
                )
                .foregroundStyle(bottleMarkStyle)
                .opacity(bottleMarkOpacity(logId: bot.logId))
                .cornerRadius(2)
            }
        }
        .chartForegroundStyleScale([
            "Left": leftBarColor,
            "Right": rightBarColor,
        ])
        .chartLegend(position: .top, alignment: .center)
        .chartXScale(domain: stats.interval.start ... stats.interval.end)
        .chartYAxisLabel("min")
        .chartXAxis {
            AxisMarks(values: .automatic) { _ in
                AxisGridLine()
                AxisTick()
                AxisValueLabel(format: .dateTime.hour().minute())
            }
        }
        .chartYScale(domain: 0...yAxisMaxMinutes)
        .chartOverlay { proxy in
            GeometryReader { geo in
                let plot = proxy.plotFrame.map { geo[$0] } ?? .zero
                ZStack(alignment: .topLeading) {
                    if let x = ruleXInGeometry {
                        Path { p in
                            p.move(to: CGPoint(x: x, y: plot.minY))
                            p.addLine(to: CGPoint(x: x, y: plot.maxY))
                        }
                        .stroke(accentColor.opacity(0.55), lineWidth: 1.5)
                    }

                    if scrubSelection != nil, let anchor = scrubPointInGeometry {
                        scrubTooltip
                            .position(chartTooltipCenter(anchor: anchor, plot: plot))
                    }

                    ChartPlotScrubLayer(
                        plotFrame: plot,
                        lockParentScroll: $lockParentScroll,
                        ruleXInGeometry: $ruleXInGeometry,
                        scrubPointInGeometry: $scrubPointInGeometry,
                        onPlotLocalX: { localX in
                            if let date: Date = proxy.value(atX: localX, as: Date.self) {
                                selectedDate = date
                            }
                        },
                        onGestureEnded: {
                            selectedDate = nil
                            ruleXInGeometry = nil
                            scrubPointInGeometry = nil
                        }
                    )
                }
            }
        }
    }
}

private struct DailyFeedingChart: View {
    let stats: FeedingStatistics
    let accentColor: Color
    @Binding var lockParentScroll: Bool

    @State private var selectedDate: Date?
    @State private var ruleXInGeometry: CGFloat?
    @State private var scrubPointInGeometry: CGPoint?

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEE, MMM d"
        return f
    }()

    var body: some View {
        Group {
            if stats.dailyTotals.allSatisfy({ $0.totalMinutes <= 0 }) {
                Text("No feedings in this range")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                chartBody
            }
        }
    }

    private var selectedDayStart: Date? {
        selectedDate.map { Calendar.current.startOfDay(for: $0) }
    }

    private var sortedDailyTotals: [FeedingStatistics.DailyPoint] {
        stats.dailyTotals.sorted { $0.dayStart < $1.dayStart }
    }

    private var yAxisMaxMinutes: Double {
        let m = stats.dailyTotals.map(\.totalMinutes).max() ?? 0
        guard m > 0 else { return 1 }
        return m / 0.75
    }

    private var chartBody: some View {
        Chart {
            ForEach(sortedDailyTotals) { day in
                AreaMark(
                    x: .value("Day", day.dayStart, unit: .day),
                    y: .value("Time (min)", day.totalMinutes)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            accentColor.opacity(0.34),
                            accentColor.opacity(0.04),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.linear)
            }
            ForEach(sortedDailyTotals) { day in
                LineMark(
                    x: .value("Day", day.dayStart, unit: .day),
                    y: .value("Time (min)", day.totalMinutes)
                )
                .foregroundStyle(accentColor.opacity(0.88))
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.linear)
            }
            ForEach(sortedDailyTotals) { day in
                let isSelected =
                    selectedDayStart.map { Calendar.current.isDate(day.dayStart, inSameDayAs: $0) } ?? false
                PointMark(
                    x: .value("Day", day.dayStart, unit: .day),
                    y: .value("Time (min)", day.totalMinutes)
                )
                .foregroundStyle(accentColor.opacity(isSelected ? 1.0 : 0.5))
                .symbolSize(isSelected ? 81 : 49)
            }
        }
        .chartYScale(domain: 0...yAxisMaxMinutes)
        .chartYAxisLabel("Time", alignment: .trailing)
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { value in
                AxisGridLine()
                AxisTick()
                AxisValueLabel {
                    if let minutes = value.as(Double.self) {
                        Text(DashboardChartsView.formatDurationFromMinutes(minutes))
                            .font(.caption2)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .day)) { _ in
                AxisGridLine()
                AxisTick()
                AxisValueLabel(format: .dateTime.month(.abbreviated).day(), centered: true)
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                let plot = proxy.plotFrame.map { geo[$0] } ?? .zero
                ZStack(alignment: .topLeading) {
                    if let x = ruleXInGeometry {
                        Path { p in
                            p.move(to: CGPoint(x: x, y: plot.minY))
                            p.addLine(to: CGPoint(x: x, y: plot.maxY))
                        }
                        .stroke(accentColor.opacity(0.55), lineWidth: 1.5)
                    }

                    if let d = selectedDate.flatMap({ nearestDailyPoint(to: $0, points: stats.dailyTotals) }),
                       let anchor = scrubPointInGeometry {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(Self.dayFormatter.string(from: d.dayStart))
                                .font(.caption.weight(.semibold))
                            Text("Total: \(DashboardChartsView.formatDurationFromMinutes(d.totalMinutes))")
                                .font(.caption.weight(.medium))
                            Text("\(d.feedCount) feeding\(d.feedCount == 1 ? "" : "s")")
                                .font(.caption.weight(.medium))
                            if d.feedCount > 0 {
                                Text("Avg: \(DashboardChartsView.formatDurationFromMinutes(d.avgMinutes))")
                                    .font(.caption.weight(.medium))
                            }
                        }
                        .padding(8)
                        .frame(maxWidth: ChartScrub.tooltipMaxWidth, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(.ultraThinMaterial)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                        )
                        .position(chartTooltipCenter(anchor: anchor, plot: plot))
                    }

                    ChartPlotScrubLayer(
                        plotFrame: plot,
                        lockParentScroll: $lockParentScroll,
                        ruleXInGeometry: $ruleXInGeometry,
                        scrubPointInGeometry: $scrubPointInGeometry,
                        onPlotLocalX: { localX in
                            if let date: Date = proxy.value(atX: localX, as: Date.self) {
                                selectedDate = date
                            }
                        },
                        onGestureEnded: {
                            selectedDate = nil
                            ruleXInGeometry = nil
                            scrubPointInGeometry = nil
                        }
                    )
                }
            }
        }
    }
}

private struct SessionDiaperChart: View {
    let diaperStats: DiaperStatistics
    let wetColor: Color
    let dirtyColor: Color
    let bothColor: Color
    let accentColor: Color
    @Binding var lockParentScroll: Bool

    @State private var selectedDate: Date?
    @State private var ruleXInGeometry: CGFloat?
    @State private var scrubPointInGeometry: CGPoint?

    private var rows: [DiaperStatistics.DiaperEventRow] { diaperStats.eventRows }

    private var highlightedLogId: String? {
        guard let d = selectedDate,
              let e = nearestDiaperEvent(to: d, rows: rows) else { return nil }
        return e.logId
    }

    private var yAxisMax: Double {
        var buckets: [Int: Int] = [:]
        for row in rows {
            let key = Int(row.startTime.timeIntervalSince(diaperStats.interval.start) / 60.0)
            buckets[key, default: 0] += 1
        }
        let m = buckets.values.max() ?? 1
        return Double(m) / 0.75
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm a"
        return f
    }()

    var body: some View {
        Group {
            if rows.isEmpty {
                Text("No diapers in this range")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                chartBody
            }
        }
    }

    private var chartBody: some View {
        Chart(rows) { row in
            BarMark(
                x: .value("Time", row.startTime),
                y: .value("Count", 1),
                stacking: .standard
            )
            .foregroundStyle(by: .value("Type", row.typeLabel))
            .opacity(
                highlightedLogId.map { $0 == row.logId ? 1 : ChartScrub.dimmedBarOpacity } ?? 1
            )
        }
        .chartForegroundStyleScale([
            "Wet": wetColor,
            "Dirty": dirtyColor,
            "Both": bothColor,
        ])
        .chartLegend(position: .top, alignment: .center)
        .chartXScale(domain: diaperStats.interval.start ... diaperStats.interval.end)
        .chartYAxisLabel("count")
        .chartXAxis {
            AxisMarks(values: .automatic) { _ in
                AxisGridLine()
                AxisTick()
                AxisValueLabel(format: .dateTime.hour().minute())
            }
        }
        .chartYScale(domain: 0...yAxisMax)
        .chartOverlay { proxy in
            GeometryReader { geo in
                let plot = proxy.plotFrame.map { geo[$0] } ?? .zero
                ZStack(alignment: .topLeading) {
                    if let x = ruleXInGeometry {
                        Path { p in
                            p.move(to: CGPoint(x: x, y: plot.minY))
                            p.addLine(to: CGPoint(x: x, y: plot.maxY))
                        }
                        .stroke(accentColor.opacity(0.55), lineWidth: 1.5)
                    }

                    if let e = selectedDate.flatMap({ nearestDiaperEvent(to: $0, rows: rows) }),
                       let anchor = scrubPointInGeometry {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(Self.timeFormatter.string(from: e.startTime))
                                .font(.caption.weight(.semibold))
                            Text(e.typeLabel)
                                .font(.caption.weight(.medium))
                        }
                        .padding(8)
                        .frame(maxWidth: ChartScrub.tooltipMaxWidth, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(.ultraThinMaterial)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                        )
                        .position(chartTooltipCenter(anchor: anchor, plot: plot))
                    }

                    ChartPlotScrubLayer(
                        plotFrame: plot,
                        lockParentScroll: $lockParentScroll,
                        ruleXInGeometry: $ruleXInGeometry,
                        scrubPointInGeometry: $scrubPointInGeometry,
                        onPlotLocalX: { localX in
                            if let date: Date = proxy.value(atX: localX, as: Date.self) {
                                selectedDate = date
                            }
                        },
                        onGestureEnded: {
                            selectedDate = nil
                            ruleXInGeometry = nil
                            scrubPointInGeometry = nil
                        }
                    )
                }
            }
        }
    }
}

private struct DailyDiaperCountChart: View {
    let diaperStats: DiaperStatistics
    let accentColor: Color
    @Binding var lockParentScroll: Bool

    @State private var selectedDate: Date?
    @State private var ruleXInGeometry: CGFloat?
    @State private var scrubPointInGeometry: CGPoint?

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "EEE, MMM d"
        return f
    }()

    private var yAxisMax: Double {
        let m = diaperStats.dailyDiaperCounts.map(\.diaperCount).max() ?? 0
        guard m > 0 else { return 1 }
        return Double(m) / 0.75
    }

    private var highlightedDayStart: Date? {
        guard let d = selectedDate,
              let p = nearestDailyDiaperCount(to: d, points: diaperStats.dailyDiaperCounts) else { return nil }
        return p.dayStart
    }

    var body: some View {
        Group {
            if diaperStats.dailyDiaperCounts.allSatisfy({ $0.diaperCount <= 0 }) {
                Text("No diapers in this range")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                chartBody
            }
        }
    }

    private var chartBody: some View {
        Chart(diaperStats.dailyDiaperCounts) { day in
            let isSelected = highlightedDayStart.map { Calendar.current.isDate($0, inSameDayAs: day.dayStart) } ?? false
            BarMark(
                x: .value("Day", day.dayStart, unit: .day),
                y: .value("Diapers", day.diaperCount)
            )
            .foregroundStyle(accentColor.opacity(isSelected ? 1.0 : 0.5).gradient)
            .cornerRadius(4)
        }
        .chartYAxisLabel("Diapers")
        .chartXAxis {
            AxisMarks(values: .stride(by: .day)) { _ in
                AxisGridLine()
                AxisTick()
                AxisValueLabel(format: .dateTime.month(.abbreviated).day(), centered: true)
            }
        }
        .chartYScale(domain: 0...yAxisMax)
        .chartOverlay { proxy in
            GeometryReader { geo in
                let plot = proxy.plotFrame.map { geo[$0] } ?? .zero
                ZStack(alignment: .topLeading) {
                    if let x = ruleXInGeometry {
                        Path { p in
                            p.move(to: CGPoint(x: x, y: plot.minY))
                            p.addLine(to: CGPoint(x: x, y: plot.maxY))
                        }
                        .stroke(accentColor.opacity(0.55), lineWidth: 1.5)
                    }

                    if let d = selectedDate.flatMap({ nearestDailyDiaperCount(to: $0, points: diaperStats.dailyDiaperCounts) }),
                       let anchor = scrubPointInGeometry {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(Self.dayFormatter.string(from: d.dayStart))
                                .font(.caption.weight(.semibold))
                            Text(String(format: "%d diapers", d.diaperCount))
                                .font(.caption.weight(.medium))
                        }
                        .padding(8)
                        .frame(maxWidth: ChartScrub.tooltipMaxWidth, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(.ultraThinMaterial)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                        )
                        .position(chartTooltipCenter(anchor: anchor, plot: plot))
                    }

                    ChartPlotScrubLayer(
                        plotFrame: plot,
                        lockParentScroll: $lockParentScroll,
                        ruleXInGeometry: $ruleXInGeometry,
                        scrubPointInGeometry: $scrubPointInGeometry,
                        onPlotLocalX: { localX in
                            if let date: Date = proxy.value(atX: localX, as: Date.self) {
                                selectedDate = date
                            }
                        },
                        onGestureEnded: {
                            selectedDate = nil
                            ruleXInGeometry = nil
                            scrubPointInGeometry = nil
                        }
                    )
                }
            }
        }
    }
}
