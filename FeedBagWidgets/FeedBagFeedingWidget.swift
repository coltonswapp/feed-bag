//
//  FeedBagFeedingWidget.swift
//  FeedBagWidgetsExtension — lock screen + home idle “time since fed” (no idle Live Activity).
//

import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit
import os

private enum WidgetAccent {
  static var color: Color {
    Color(uiColor: FeedBagAccentStorage.accentForLiveActivityUI().uiColor)
  }
}

/// Exclusive bottle mode: opens the add-bottle flow via deep link (same host as the **B** quick action).
@ViewBuilder
private func bottleModeOpenAppLink(controlSize: ControlSize = .mini) -> some View {
  Link(destination: FeedBagDeepLink.openAddBottle) {
    Text("Add a Bottle")
      .font(.caption.weight(.semibold))
      .frame(maxWidth: .infinity)
      .frame(minHeight: controlSize == .small ? 28 : 24)
      .multilineTextAlignment(.center)
      .lineLimit(2)
      .minimumScaleFactor(0.85)
  }
  .buttonStyle(.bordered)
  .tint(WidgetAccent.color)
  .controlSize(controlSize)
  .accessibilityLabel("Add a bottle")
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

/// True when the snapshot’s last *completed* idle feed was a bottle (`lastFeedBottleVolumeML` is set).
private func snapshotIdleLastFeedWasBottle(_ snap: FeedBagWidgetSnapshot) -> Bool {
  guard let ml = snap.lastFeedBottleVolumeML else { return false }
  return ml > 0
}

private struct FeedingWidgetLeadIcon: View {
  let snapshot: FeedBagWidgetSnapshot
  /// When false, milk icon (e.g. active session or no idle last-feed).
  var reflectIdleBottleLastFeed: Bool
  var frameWidth: CGFloat?
  var frameHeight: CGFloat
  var hideAccessibility: Bool = true

  var body: some View {
    let assetName =
      reflectIdleBottleLastFeed && snapshotIdleLastFeedWasBottle(snapshot)
      ? "bottle-icon"
      : "milk-icon"
    Image(assetName)
      .resizable()
      .scaledToFit()
      .modifier(IconFrameModifier(width: frameWidth, height: frameHeight))
      .accessibilityHidden(hideAccessibility)
  }
}

private struct IconFrameModifier: ViewModifier {
  let width: CGFloat?
  let height: CGFloat

  func body(content: Content) -> some View {
    if let width {
      content.frame(width: width, height: height)
    } else {
      content.frame(height: height)
    }
  }
}

/// Last idle session subtitle for home widgets (volume for bottle, duration + side for breast).
private func lastFeedSubtitleFromSnapshot(_ snap: FeedBagWidgetSnapshot) -> String? {
  feedSummaryDetailLine(
    bottleVolumeML: snap.lastFeedBottleVolumeML,
    totalDuration: snap.lastFeedTotalDuration,
    startingSide: snap.lastFeedStartingSide,
    unit: snap.bottleVolumeDisplayUnit
  )
}

/// Shared subtitle formatter for the most-recent fields on the snapshot.
private func feedSummaryDetailLine(
  bottleVolumeML: Double?,
  totalDuration: TimeInterval?,
  startingSide: BreastSide?,
  unit: BottleVolumeDisplayUnit
) -> String? {
  if let ml = bottleVolumeML, ml > 0 {
    let vol = unit.format(volumeML: ml)
    return "\(vol) · bottle"
  }
  let durationPart: String? = {
    guard let total = totalDuration else { return nil }
    let secs = Int(total.rounded())
    if secs <= 0 { return "<1min" }
    let h = secs / 3600
    let m = (secs % 3600) / 60
    if h > 0, m > 0 { return "\(h)h \(m)min" }
    if h > 0 { return "\(h)h" }
    return "\(m)min"
  }()
  let sidePart = startingSide.map { $0 == .left ? "L" : "R" }
  switch (durationPart, sidePart) {
  case (let d?, let s?): return "\(d) · \(s)"
  case (let d?, nil): return d
  case (nil, let s?): return "\(s)"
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
private func approximateActiveFeedingElapsedSeconds(_ state: FeedingActivityAttributes.ContentState)
  -> TimeInterval
{
  guard state.isActive else { return 0 }
  let now = Date()
  let frozen = state.leftDuration + state.rightDuration
  if state.isPaused {
    return frozen
  }
  return frozen + max(0, now.timeIntervalSince(state.sideStartedAt))
}

/// Rough feed timer for the home widget (aligned with Live Activity math).
private func homeActiveFeedingElapsedLabel(_ state: FeedingActivityAttributes.ContentState)
  -> String
{
  let secs = Int(approximateActiveFeedingElapsedSeconds(state).rounded())
  let m = max(0, secs) / 60
  if m < 1 { return "<1 min" }
  return "~\(m) min"
}

/// Beneath elapsed time (`Feeding • Left`) when nursing; hidden in exclusive bottle mode.
private func widgetActiveBreastSubtitleLine(
  activeState: FeedingActivityAttributes.ContentState?,
  snap: FeedBagWidgetSnapshot
) -> String? {
  guard snap.feedingMixMode != .exclusiveBottle,
    let activeState,
    activeState.isActive
  else { return nil }
  return "Feeding • \(widgetActiveBreastSideWord(activeState.currentSide))"
}

private func widgetActiveBreastSideWord(_ side: BreastSide) -> String {
  switch side {
  case .left: return "Left"
  case .right: return "Right"
  }
}

// MARK: - Timeline

struct FeedBagFeedingEntry: TimelineEntry {
  let date: Date
  let snapshot: FeedBagWidgetSnapshot
}

// Same subsystem/category as `FeedBagDiag` — kept local so widget target always compiles.
private let feedBagWidgetProviderLog = Logger(
  subsystem: "com.Swappfunc.feed-bag",
  category: "WidgetData"
)

struct FeedBagFeedingProvider: TimelineProvider {
  func placeholder(in context: Context) -> FeedBagFeedingEntry {
    FeedBagFeedingEntry(date: Date(), snapshot: .empty)
  }

  func getSnapshot(in context: Context, completion: @escaping (FeedBagFeedingEntry) -> Void) {
    feedBagWidgetProviderLog.info("FeedBagFeedingProvider.getSnapshot")
    completion(FeedBagFeedingEntry(date: Date(), snapshot: FeedBagWidgetSnapshot.load()))
  }

  func getTimeline(
    in context: Context, completion: @escaping (Timeline<FeedBagFeedingEntry>) -> Void
  ) {
    feedBagWidgetProviderLog.info("FeedBagFeedingProvider.getTimeline")
    let now = Date()
    let snap = FeedBagWidgetSnapshot.load()
    let entry = FeedBagFeedingEntry(date: now, snapshot: snap)
    // Frequent refreshes improve “ago” text; archival success also depends on modest view complexity.
    let nextReload =
      Calendar.current.date(byAdding: .minute, value: 5, to: now) ?? now.addingTimeInterval(300)
    completion(Timeline(entries: [entry], policy: .after(nextReload)))
  }
}

// MARK: - Widget

struct FeedBagFeedingWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(
      kind: FeedBagWidgetConfiguration.feedingWidgetKind, provider: FeedBagFeedingProvider()
    ) { entry in
      FeedBagFeedingWidgetEntryView(entry: entry)
    }
    .configurationDisplayName("Last feeding")
        .description(
            "Time since last feed, quick L/R start when you breastfeed, tap to open, and bottle-only mode shows Add a bottle instead of L/R. Add to Home or Lock Screen."
        )
    .supportedFamilies([
      .accessoryInline, .accessoryRectangular, .accessoryCircular,
      .systemSmall, .systemMedium,
    ])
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
    case .systemMedium:
      mediumHomeView
    default:
      smallHomeView
    }
  }

  /// Lock screen inline (above clock): one line — idle shows time ago plus last-feed detail when it fits.
  private var inlineView: some View {
    HStack(spacing: 5) {
      FeedingWidgetLeadIcon(
        snapshot: entry.snapshot,
        reflectIdleBottleLastFeed: !entry.snapshot.hasActiveFeeding
          && entry.snapshot.lastFeedEndedAt != nil,
        frameWidth: 14,
        frameHeight: 14
      )

      if entry.snapshot.hasActiveFeeding,
        let active = FeedBagActivityPersistence.loadActiveFeedingSnapshotForWidgetDisplay(),
        active.isActive
      {
        let elapsed = homeActiveFeedingElapsedLabel(active)
        if entry.snapshot.feedingMixMode != .exclusiveBottle {
          Text("\(elapsed) • \(widgetActiveBreastSideWord(active.currentSide))")
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.65)
        } else {
          Text(elapsed)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.65)
        }
      } else if entry.snapshot.hasActiveFeeding {
        Text("Feeding")
          .font(.caption.weight(.semibold))
      } else if let end = entry.snapshot.lastFeedEndedAt {
        let ago = roundedAgoString(from: end, compact: true)
        let idleLine =
          lastFeedSubtitleFromSnapshot(entry.snapshot).map { "\(ago) · \($0)" } ?? ago
        Text(idleLine)
          .font(.caption.weight(.semibold))
          .foregroundStyle(WidgetAccent.color)
          .lineLimit(1)
          .minimumScaleFactor(0.65)
      } else {
        Text("Ready")
          .font(.caption.weight(.semibold))
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .containerBackground(for: .widget) {
      AccessoryWidgetBackground()
    }
    .widgetURL(
      entry.snapshot.hasActiveFeeding
        ? FeedBagDeepLink.openActiveFeeding : URL(string: "\(FeedBagDeepLink.urlScheme)://"))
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
    .widgetURL(
      entry.snapshot.hasActiveFeeding
        ? FeedBagDeepLink.openActiveFeeding : URL(string: "\(FeedBagDeepLink.urlScheme)://"))
  }

  private var activeFeedingRectangular: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        FeedingWidgetLeadIcon(
          snapshot: entry.snapshot,
          reflectIdleBottleLastFeed: false,
          frameWidth: nil,
          frameHeight: 18
        )
        Text("Feeding")
          .font(.headline.weight(.semibold))
          .lineLimit(1)
        Spacer(minLength: 0)
      }
      if let active = FeedBagActivityPersistence.loadActiveFeedingSnapshotForWidgetDisplay(),
        active.isActive
      {
        Text(homeActiveFeedingElapsedLabel(active))
          .font(.caption.weight(.semibold))
          .foregroundStyle(.primary)
          .lineLimit(1)
        if let breastLine = widgetActiveBreastSubtitleLine(
          activeState: active, snap: entry.snapshot)
        {
          Text(breastLine)
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
        }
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
          FeedingWidgetLeadIcon(
            snapshot: entry.snapshot,
            reflectIdleBottleLastFeed: true,
            frameWidth: nil,
            frameHeight: 34
          )

          VStack(alignment: .leading, spacing: 4) {
            Text(roundedAgoString(from: end))
              .font(.headline.weight(.semibold))
              .foregroundStyle(.primary)
              .lineLimit(1)
              .minimumScaleFactor(0.8)

            if let summary = lastFeedSubtitleFromSnapshot(entry.snapshot) {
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
      if entry.snapshot.feedingMixMode != .exclusiveBottle {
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
      } else {
        bottleModeOpenAppLink(controlSize: .small)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
  }

  private var circularView: some View {
    ZStack {
      if entry.snapshot.hasActiveFeeding {
        circularActiveFeedingContent
      } else if let end = entry.snapshot.lastFeedEndedAt {
        VStack(spacing: 0) {
          FeedingWidgetLeadIcon(
            snapshot: entry.snapshot,
            reflectIdleBottleLastFeed: true,
            frameWidth: nil,
            frameHeight: 16
          )
          Text(roundedAgoString(from: end, compact: true))
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .minimumScaleFactor(0.65)
            .lineLimit(1)
          if let summary = lastFeedSubtitleFromSnapshot(entry.snapshot) {
            Text(summary)
              .font(.system(size: 7, weight: .medium, design: .rounded))
              .foregroundStyle(.secondary)
              .lineLimit(1)
              .minimumScaleFactor(0.55)
          }
        }
      } else {
        FeedingWidgetLeadIcon(
          snapshot: entry.snapshot,
          reflectIdleBottleLastFeed: false,
          frameWidth: nil,
          frameHeight: 28
        )
      }
    }
    .containerBackground(for: .widget) {
      AccessoryWidgetBackground()
    }
    .widgetURL(
      entry.snapshot.hasActiveFeeding
        ? FeedBagDeepLink.openActiveFeeding : URL(string: "\(FeedBagDeepLink.urlScheme)://"))
  }

  @ViewBuilder
  private var circularActiveFeedingContent: some View {
    let active = FeedBagActivityPersistence.loadActiveFeedingSnapshotForWidgetDisplay()
    if let active, active.isActive {
      VStack(spacing: 1) {
        FeedingWidgetLeadIcon(
          snapshot: entry.snapshot,
          reflectIdleBottleLastFeed: false,
          frameWidth: nil,
          frameHeight: 14
        )
        Text(homeActiveFeedingElapsedLabel(active))
          .font(.system(size: 8, weight: .semibold, design: .rounded))
          .lineLimit(1)
          .minimumScaleFactor(0.8)
        if widgetActiveBreastSubtitleLine(activeState: active, snap: entry.snapshot) != nil {
          Text("• \(active.currentSide.shortLabel)")
            .font(.system(size: 7, weight: .semibold, design: .rounded))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
      }
    } else {
      FeedingWidgetLeadIcon(
        snapshot: entry.snapshot,
        reflectIdleBottleLastFeed: false,
        frameWidth: nil,
        frameHeight: 26
      )
    }
  }

  /// Home screen small: icon row + elapsed (and breast line under elapsed when nursing).
  private var smallHomeView: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .center, spacing: 6) {
        FeedingWidgetLeadIcon(
          snapshot: entry.snapshot,
          reflectIdleBottleLastFeed: !entry.snapshot.hasActiveFeeding
            && entry.snapshot.lastFeedEndedAt != nil,
          frameWidth: nil,
          frameHeight: 28
        )

        VStack(alignment: .leading, spacing: 0) {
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
        let activeState = FeedBagActivityPersistence.loadActiveFeedingSnapshotForWidgetDisplay(),
        activeState.isActive
      {
        Text(homeActiveFeedingElapsedLabel(activeState))
          .font(.system(.title3, design: .rounded).weight(.bold))
          .foregroundStyle(WidgetAccent.color)
          .lineLimit(1)
          .minimumScaleFactor(0.3)

        if let breastLine = widgetActiveBreastSubtitleLine(
          activeState: activeState, snap: entry.snapshot)
        {
          Text(breastLine)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .padding(.top, 4)
        }

        Spacer(minLength: 0)

        homeActiveSessionControlRow(state: activeState)
          .padding(.top, 4)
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

        if let line = lastFeedSubtitleFromSnapshot(entry.snapshot) {
          Text(line)
            .font(.footnote.weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(2)
            .minimumScaleFactor(0.85)
            .padding(.top, 4)
        }

        Spacer(minLength: 0)

        homeSmallSideButtons(snap: entry.snapshot)
      } else if !entry.snapshot.hasAnyFeedingHistory {
        Text("No feedings")
          .font(.title3.weight(.semibold))
          .foregroundStyle(.secondary)
          .padding(.top, 8)
        Spacer(minLength: 0)
        homeSmallSideButtons(snap: entry.snapshot)
      } else {
        Text("Ready")
          .font(.title3.weight(.bold))
          .foregroundStyle(WidgetAccent.color)
          .padding(.top, 8)
        Spacer(minLength: 0)
        homeSmallSideButtons(snap: entry.snapshot)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .padding(16)
    .containerBackground(for: .widget) {
      Color.clear
    }
    .widgetURL(
      entry.snapshot.hasActiveFeeding
        ? FeedBagDeepLink.openActiveFeeding : URL(string: "\(FeedBagDeepLink.urlScheme)://"))
  }

  @ViewBuilder
  private func homeSmallSideButtons(snap: FeedBagWidgetSnapshot) -> some View {
    homeSideQuickButtons(snap: snap, controlSize: .mini)
      .padding(.top, 4)
  }

  private func homeActiveSessionControlRow(state: FeedingActivityAttributes.ContentState)
    -> some View
  {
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
    // No top padding here — callers add spacing (small adds `.padding(.top, 4)` after `Spacer`).
  }

  /// L / R (+ optional bottle) quick actions shared by home widgets (no outer padding).
  @ViewBuilder
  private func homeSideQuickButtons(snap: FeedBagWidgetSnapshot, controlSize: ControlSize = .mini)
    -> some View
  {
    let showsLR = snap.feedingMixMode != .exclusiveBottle
    let showsB = snap.feedingMixMode != .exclusiveBreast

    if snap.feedingMixMode == .exclusiveBottle {
      bottleModeOpenAppLink(controlSize: controlSize)
    } else {
      HStack(spacing: 6) {
        if showsLR {
          Button(intent: StartLeftFeedIntent()) {
            Text("L")
              .font(.caption.weight(.bold))
              .frame(maxWidth: .infinity)
              .frame(minHeight: controlSize == .small ? 28 : 24)
          }
          .buttonStyle(.bordered)
          .tint(WidgetAccent.color)
          .controlSize(controlSize)
          .accessibilityLabel("Start left")

          Button(intent: StartRightFeedIntent()) {
            Text("R")
              .font(.caption.weight(.bold))
              .frame(maxWidth: .infinity)
              .frame(minHeight: controlSize == .small ? 28 : 24)
          }
          .buttonStyle(.bordered)
          .tint(WidgetAccent.color)
          .controlSize(controlSize)
          .accessibilityLabel("Start right")
        }

        if showsB {
          Link(destination: FeedBagDeepLink.openAddBottle) {
            Text("B")
              .font(.caption.weight(.bold))
              .frame(maxWidth: .infinity)
              .frame(minHeight: controlSize == .small ? 28 : 24)
          }
          .buttonStyle(.bordered)
          .tint(WidgetAccent.color)
          .controlSize(controlSize)
          .accessibilityLabel("Add bottle")
        }
      }
      .accessibilityElement(children: .contain)
    }
  }

  private enum MediumHomeLayout {
    /// Lines up the milk/bottle glyph column so “Today” and “Last fed” share one header band.
    static let leadSlotWidth: CGFloat = 34
    static let leadSlotHeight: CGFloat = 26
    /// Headline → main metric (elapsed / idle timer).
    static let blockSpacing: CGFloat = 6
    /// Rows beneath the “Today” title.
    static let statsRowSpacing: CGFloat = 7
    /// Space on each side of the vertical rule between halves.
    static let columnGutter: CGFloat = 8
  }

  /// Wider Home Screen widget: “last fed” at left, Today stats at right, plus quick actions at the bottom.
  private var mediumHomeView: some View {
    VStack(alignment: .leading, spacing: MediumHomeLayout.blockSpacing + 2) {
      HStack(alignment: .top, spacing: 8) {
        mediumHomePrimaryColumn
          .frame(maxWidth: .infinity, alignment: .leading)

        if mediumHomeShowsTodaySidebar,
          let digest = entry.snapshot.todayDigest
        {
          mediumHomeSidebarDivider
            .padding(.horizontal, MediumHomeLayout.columnGutter / 2)

          mediumHomeRightColumn(digest: digest)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .safeAreaInset(edge: .bottom, spacing: 12) {
      mediumHomeBottomControls
        .frame(maxWidth: .infinity)
    }
    .padding(16)
    .containerBackground(for: .widget) {
      Color.clear
    }
    .widgetURL(
      entry.snapshot.hasActiveFeeding
        ? FeedBagDeepLink.openActiveFeeding : URL(string: "\(FeedBagDeepLink.urlScheme)://"))
  }

  /// Soft vertical cue between hero “last fed” and the quieter prior-feed strip.
  private var mediumHomeSidebarDivider: some View {
    Rectangle()
      .fill(Color.primary.opacity(0.09))
      .frame(width: 1)
      .frame(maxHeight: .infinity, alignment: .top)
      .padding(.vertical, 1)
  }

  /// Shown whenever we have at least one feeding log in storage (today strip can still show zeros).
  private var mediumHomeShowsTodaySidebar: Bool {
    entry.snapshot.todayDigest != nil
  }

  @ViewBuilder
  private var mediumHomePrimaryColumn: some View {
    let snap = entry.snapshot

    VStack(alignment: .leading, spacing: MediumHomeLayout.blockSpacing) {
      HStack(spacing: 0) {
        FeedingWidgetLeadIcon(
          snapshot: snap,
          reflectIdleBottleLastFeed: !snap.hasActiveFeeding && snap.lastFeedEndedAt != nil,
          frameWidth: nil,
          frameHeight: MediumHomeLayout.leadSlotHeight
        )
        .frame(
          width: MediumHomeLayout.leadSlotWidth, height: MediumHomeLayout.leadSlotHeight,
          alignment: .center)

        Text(mediumHomeHeaderTitle)
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }

      if snap.hasActiveFeeding,
        let activeState = FeedBagActivityPersistence.loadActiveFeedingSnapshotForWidgetDisplay(),
        activeState.isActive
      {
        Text(homeActiveFeedingElapsedLabel(activeState))
          .font(.system(.title2, design: .rounded).weight(.bold))
          .foregroundStyle(WidgetAccent.color)
          .lineLimit(1)
          .minimumScaleFactor(0.5)
        if let breastLine = widgetActiveBreastSubtitleLine(activeState: activeState, snap: snap) {
          Text(breastLine)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
        }
        if activeState.isPaused {
          Text("Paused")
            .font(.footnote.weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        } else if widgetActiveBreastSubtitleLine(activeState: activeState, snap: snap) == nil {
          Text("Feeding…")
            .font(.footnote.weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
      } else if snap.hasActiveFeeding {
        Text("Feeding")
          .font(.title3.weight(.bold))
          .foregroundStyle(WidgetAccent.color)
        Text("Open app")
          .font(.footnote)
          .foregroundStyle(.secondary)
      } else if let end = snap.lastFeedEndedAt {
        Text(homeMainTimerString(from: end))
          .font(
            homeMainTimerIsUnderOneMinute(from: end)
              ? .title3.weight(.semibold)
              : .system(.title2, design: .rounded).weight(.bold)
          )
          .foregroundStyle(WidgetAccent.color)
          .lineLimit(1)
          .minimumScaleFactor(0.5)
        if let line = lastFeedSubtitleFromSnapshot(snap) {
          Text(line)
            .font(.footnote.weight(.medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
      } else if !snap.hasAnyFeedingHistory {
        Text("No feedings")
          .font(.title3.weight(.semibold))
          .foregroundStyle(.secondary)
      } else {
        Text("Ready")
          .font(.title3.weight(.bold))
          .foregroundStyle(WidgetAccent.color)
      }
    }
  }

  private var mediumHomeHeaderTitle: String {
    if entry.snapshot.hasActiveFeeding {
      return "In progress"
    }
    return entry.snapshot.lastFeedEndedAt != nil ? "Last fed" : "Feedings"
  }

  /// Right column aligned with the primary column’s header / rhythm.
  private func mediumHomeRightColumn(digest: FeedBagWidgetTodayDigest) -> some View {
    VStack(alignment: .leading, spacing: MediumHomeLayout.blockSpacing) {
      HStack(spacing: 8) {
//        Color.clear
//          .frame(width: MediumHomeLayout.leadSlotWidth, height: MediumHomeLayout.leadSlotHeight)
        Text("Today")
          .font(.subheadline.weight(.bold))
          .foregroundStyle(Color.primary.opacity(0.88))
          .lineLimit(1)
        Spacer(minLength: 0)
      }

      VStack(alignment: .leading, spacing: MediumHomeLayout.statsRowSpacing) {
        mediumHomeTodayStatRow(metric: digest.feeds)
        mediumHomeTodayStatRow(metric: digest.breastAvg)
        mediumHomeTodayStatRow(metric: digest.nursingTotal)
      }
    }
  }

  /// Bottom bar: idle **L** / **R** / **B** uses ``homeSideQuickButtons`` so all three match width; active session keeps the control row.
  @ViewBuilder
  private var mediumHomeBottomControls: some View {
    let snap = entry.snapshot
    if snap.hasActiveFeeding,
      let activeState = FeedBagActivityPersistence.loadActiveFeedingSnapshotForWidgetDisplay(),
      activeState.isActive
    {
      homeActiveSessionControlRow(state: activeState)
    } else if snap.feedingMixMode == .exclusiveBottle {
      bottleModeOpenAppLink(controlSize: .small)
    } else {
      homeSideQuickButtons(snap: snap, controlSize: .small)
    }
  }

  private func mediumHomeTodayStatRow(metric: FeedBagWidgetTodayDigest.Metric) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 10) {
      Text(metric.label)
        .font(.footnote.weight(.medium))
        .foregroundStyle(.secondary)
        .lineLimit(1)

      Spacer(minLength: 4)

      Text(metric.valueText)
        .font(.footnote.weight(.semibold))
        .foregroundStyle(Color.primary.opacity(0.9))
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel("\(metric.label), \(metric.valueText)")
  }
}
