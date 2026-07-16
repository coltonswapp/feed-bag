//
//  DayNavigatorPaletteView.swift
//  feed-bag
//

import UIKit

/// Shared timing so the day carousel and main list slide read as one gesture.
enum DayChangeSlideTiming {
  static let duration: TimeInterval = 0.28
  static let timingControlPoint1 = CGPoint(x: 0.58, y: 0.0)
  static let timingControlPoint2 = CGPoint(x: 0.22, y: 1.0)
}

/// Compact day picker for `addNavigationBarPalette(_:)` — each control sits on its own
/// liquid glass (iOS 26+) or material pill; the row is centered horizontally.
final class DayNavigatorPaletteView: UIView {

  var onStepDay: ((Int) -> Void)?
  var onCenterTapped: (() -> Void)?

  private let prevButton = UIButton(type: .system)
  private let nextButton = UIButton(type: .system)
  private let centerButton = UIButton(type: .system)

  private let prevGlass = GlassPillWrapper()
  private let centerGlass = GlassPillWrapper()
  private let nextGlass = GlassPillWrapper()

  private let dayTitleCarousel = DayTitleCarouselView()

  /// Last day we painted in the center chip; used to pick slide direction on ±1 changes.
  private var lastDisplayedDay: Date?

  private let stackView: UIStackView = {
    let s = UIStackView()
    s.translatesAutoresizingMaskIntoConstraints = false
    s.axis = .horizontal
    s.alignment = .center
    s.distribution = .fill
    s.spacing = 8
    return s
  }()

  private static let dayFormatter: DateFormatter = {
    let f = DateFormatter()
    f.setLocalizedDateFormatFromTemplate("MMMMd")
    return f
  }()

  private static let sidePillHeight: CGFloat = 44
  private static let centerPillHeight: CGFloat = 52

  /// Matches `NNPrimaryButton` press feedback (scale only; glass has no solid fill to darken).
  private static let buttonPressScale: CGFloat = 0.97
  private static let buttonPressAnimationDuration: TimeInterval = 0.075

  override init(frame: CGRect) {
    super.init(frame: frame)
    setup()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    setup()
  }

  private func setup() {
    translatesAutoresizingMaskIntoConstraints = false
    backgroundColor = .clear

    let chevronConfig = UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)

    func styleChevronButton(_ button: UIButton, systemName: String) {
      var config = UIButton.Configuration.plain()
      config.image = UIImage(systemName: systemName, withConfiguration: chevronConfig)
      config.preferredSymbolConfigurationForImage = chevronConfig
      config.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16)
      button.configuration = config
      button.tintColor = .label
    }

    styleChevronButton(prevButton, systemName: "chevron.left")
    styleChevronButton(nextButton, systemName: "chevron.right")

      prevButton.addAction(UIAction { [weak self] _ in self?.onStepDay?(-1)
          HapticsHelper.superLightHaptic()
      }, for: .touchUpInside)
      nextButton.addAction(UIAction { [weak self] _ in self?.onStepDay?(1)
          HapticsHelper.superLightHaptic()
      }, for: .touchUpInside)
      centerButton.addAction(UIAction { [weak self] _ in self?.onCenterTapped?()
          HapticsHelper.superLightHaptic()
      }, for: .touchUpInside)

    prevGlass.embed(prevButton)
    centerGlass.embed(centerButton)
    nextGlass.embed(nextButton)

    Self.attachPressScaling(prevButton, container: prevGlass)
    Self.attachPressScaling(centerButton, container: centerGlass)
    Self.attachPressScaling(nextButton, container: nextGlass)

    dayTitleCarousel.translatesAutoresizingMaskIntoConstraints = false
    centerButton.addSubview(dayTitleCarousel)
    bringTitleCarouselToFrontIfNeeded()

    stackView.addArrangedSubview(prevGlass)
    stackView.addArrangedSubview(centerGlass)
    stackView.addArrangedSubview(nextGlass)

    prevGlass.setContentHuggingPriority(.required, for: .horizontal)
    nextGlass.setContentHuggingPriority(.required, for: .horizontal)
    centerGlass.setContentHuggingPriority(.defaultLow, for: .horizontal)

    addSubview(stackView)

    NSLayoutConstraint.activate([
      stackView.centerXAnchor.constraint(equalTo: centerXAnchor),
      stackView.topAnchor.constraint(equalTo: topAnchor, constant: 8),
      stackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
      widthAnchor.constraint(equalTo: stackView.widthAnchor),

      prevGlass.heightAnchor.constraint(equalToConstant: Self.sidePillHeight),
      nextGlass.heightAnchor.constraint(equalToConstant: Self.sidePillHeight),
      centerGlass.heightAnchor.constraint(equalToConstant: Self.centerPillHeight),

      dayTitleCarousel.centerXAnchor.constraint(equalTo: centerButton.centerXAnchor),
      dayTitleCarousel.centerYAnchor.constraint(equalTo: centerButton.centerYAnchor),
      dayTitleCarousel.leadingAnchor.constraint(
        greaterThanOrEqualTo: centerButton.leadingAnchor, constant: 28),
      dayTitleCarousel.trailingAnchor.constraint(
        lessThanOrEqualTo: centerButton.trailingAnchor, constant: -28),
    ])
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    bringTitleCarouselToFrontIfNeeded()
  }

  private func bringTitleCarouselToFrontIfNeeded() {
    if dayTitleCarousel.superview === centerButton {
      centerButton.bringSubviewToFront(dayTitleCarousel)
    }
  }

  private static func attachPressScaling(_ button: UIButton, container: UIView) {
    button.addAction(
      UIAction { _ in
        UIView.animate(withDuration: buttonPressAnimationDuration) {
          container.transform = CGAffineTransform(
            scaleX: buttonPressScale,
            y: buttonPressScale
          )
        }
      },
      for: .touchDown
    )
    let release = UIAction { _ in
      UIView.animate(withDuration: buttonPressAnimationDuration) {
        container.transform = .identity
      }
    }
    button.addAction(release, for: .touchDragExit)
    button.addAction(release, for: .touchUpOutside)
    button.addAction(release, for: .touchUpInside)
    button.addAction(release, for: .touchCancel)
  }

  func configure(
    selectedDate: Date,
    earliestDay: Date,
    latestDay: Date,
    calendar: Calendar = .current
  ) {
    let dayStart = calendar.startOfDay(for: selectedDate)
    let earliest = calendar.startOfDay(for: earliestDay)
    let latest = calendar.startOfDay(for: latestDay)

    var centerConfig = UIButton.Configuration.plain()
    centerConfig.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 80, bottom: 0, trailing: 80)
    centerConfig.attributedTitle = nil
    centerConfig.title = " "
    centerConfig.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
      var out = incoming
      out.font = .systemFont(ofSize: 17, weight: .semibold)
      out.foregroundColor = .clear
      return out
    }
    centerButton.configuration = centerConfig

    prevButton.isEnabled = dayStart > earliest
    nextButton.isEnabled = dayStart < latest
    centerButton.isEnabled = true

    let triple = DayTitleCarouselView.Triple.titles(
      center: dayStart,
      earliest: earliest,
      latest: latest,
      calendar: calendar,
      dayFormatter: Self.dayFormatter
    )

    if skipNextSlideAnimation {
      skipNextSlideAnimation = false
      dayTitleCarousel.setStatic(triple: triple)
      lastDisplayedDay = dayStart
      return
    }

    if let previous = lastDisplayedDay,
      !calendar.isDate(previous, inSameDayAs: dayStart),
      let delta = calendar.dateComponents([.day], from: previous, to: dayStart).day,
      abs(delta) == 1
    {
      let direction: DayTitleCarouselView.StepDirection = delta > 0 ? .forward : .back
      dayTitleCarousel.applyWithSlide(
        fromPreviousCenterDay: previous,
        newTriple: triple,
        direction: direction,
        earliest: earliest,
        latest: latest,
        calendar: calendar,
        dayFormatter: Self.dayFormatter
      )
    } else {
      dayTitleCarousel.setStatic(triple: triple)
    }

    lastDisplayedDay = dayStart
  }

  /// Skip the title carousel slide when the day pager already animated (e.g. user swipe).
  func noteDayChangedByUserSwipe() {
    skipNextSlideAnimation = true
  }

  /// Slides the title carousel one day without changing app state — pairs with an arrow-driven page turn.
  func animateOneDayStep(
    by delta: Int,
    from currentDate: Date,
    earliestDay: Date,
    latestDay: Date,
    calendar: Calendar = .current
  ) {
    guard delta != 0 else { return }
    let dayStart = calendar.startOfDay(for: currentDate)
    let earliest = calendar.startOfDay(for: earliestDay)
    let latest = calendar.startOfDay(for: latestDay)
    guard
      let raw = calendar.date(byAdding: .day, value: delta, to: dayStart)
    else { return }
    let newDay = calendar.startOfDay(for: raw)
    guard newDay >= earliest, newDay <= latest else { return }

    let triple = DayTitleCarouselView.Triple.titles(
      center: newDay,
      earliest: earliest,
      latest: latest,
      calendar: calendar,
      dayFormatter: Self.dayFormatter
    )
    let direction: DayTitleCarouselView.StepDirection = delta > 0 ? .forward : .back
    dayTitleCarousel.applyWithSlide(
      fromPreviousCenterDay: dayStart,
      newTriple: triple,
      direction: direction,
      earliest: earliest,
      latest: latest,
      calendar: calendar,
      dayFormatter: Self.dayFormatter
    )
  }

  func setChevronsEnabled(_ enabled: Bool) {
    prevButton.isUserInteractionEnabled = enabled
    nextButton.isUserInteractionEnabled = enabled
  }

  /// Cancels an in-flight title slide and snaps back to `selectedDate`.
  func resync(
    selectedDate: Date,
    earliestDay: Date,
    latestDay: Date,
    calendar: Calendar = .current
  ) {
    dayTitleCarousel.cancelPendingAnimation()
    skipNextSlideAnimation = true
    configure(
      selectedDate: selectedDate,
      earliestDay: earliestDay,
      latestDay: latestDay,
      calendar: calendar
    )
  }

  private var skipNextSlideAnimation = false
}

// MARK: - Day title carousel (prev / current / next slots, clipped)

private final class DayTitleCarouselView: UIView {

  enum StepDirection {
    case forward
    case back
  }

  struct Triple {
    let prev: String
    let center: String
    let next: String

    static func titles(
      center day: Date,
      earliest: Date,
      latest: Date,
      calendar: Calendar,
      dayFormatter: DateFormatter
    ) -> Triple {
      func title(for d: Date) -> String {
        calendar.isDateInToday(d) ? "Today" : dayFormatter.string(from: d)
      }
      let prevStr: String = {
        guard
          let raw = calendar.date(byAdding: .day, value: -1, to: day),
          calendar.startOfDay(for: raw) >= earliest
        else { return "" }
        return title(for: raw)
      }()
      let centerStr = title(for: day)
      let nextStr: String = {
        guard
          let raw = calendar.date(byAdding: .day, value: 1, to: day),
          calendar.startOfDay(for: raw) <= latest
        else { return "" }
        return title(for: raw)
      }()
      return Triple(prev: prevStr, center: centerStr, next: nextStr)
    }
  }

  private let clipsSlot = UIView()
  private let host = UIView()

  private let labelPrev = UILabel()
  private let labelCenter = UILabel()
  private let labelNext = UILabel()

  private var slotWidthConstraint: NSLayoutConstraint!
  private var hostLeadingConstraint: NSLayoutConstraint!

  private var pendingAnimator: UIViewPropertyAnimator?

  /// Extra width beyond the widest title so the label isn’t flush to the clip rect (both sides).
  private static let slotHorizontalPadding: CGFloat = 120

  override init(frame: CGRect) {
    super.init(frame: frame)
    setup()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    setup()
  }

  private func setup() {
    translatesAutoresizingMaskIntoConstraints = false
    clipsSlot.translatesAutoresizingMaskIntoConstraints = false
    host.translatesAutoresizingMaskIntoConstraints = false
    clipsSlot.clipsToBounds = true

    for l in [labelPrev, labelCenter, labelNext] {
      l.translatesAutoresizingMaskIntoConstraints = false
      l.font = .systemFont(ofSize: 17, weight: .semibold)
      l.textColor = .label
      l.textAlignment = .center
      l.lineBreakMode = .byClipping
    }

    addSubview(clipsSlot)
    clipsSlot.addSubview(host)
    host.addSubview(labelPrev)
    host.addSubview(labelCenter)
    host.addSubview(labelNext)

    slotWidthConstraint = clipsSlot.widthAnchor.constraint(equalToConstant: 120)
    hostLeadingConstraint = host.leadingAnchor.constraint(equalTo: clipsSlot.leadingAnchor)

    NSLayoutConstraint.activate([
      clipsSlot.topAnchor.constraint(equalTo: topAnchor),
      clipsSlot.bottomAnchor.constraint(equalTo: bottomAnchor),
      clipsSlot.centerXAnchor.constraint(equalTo: centerXAnchor),
      slotWidthConstraint,
      clipsSlot.heightAnchor.constraint(greaterThanOrEqualToConstant: 22),

      host.topAnchor.constraint(equalTo: clipsSlot.topAnchor),
      host.bottomAnchor.constraint(equalTo: clipsSlot.bottomAnchor),
      hostLeadingConstraint,
      host.widthAnchor.constraint(equalTo: clipsSlot.widthAnchor, multiplier: 3),

      labelPrev.leadingAnchor.constraint(equalTo: host.leadingAnchor),
      labelPrev.topAnchor.constraint(equalTo: host.topAnchor),
      labelPrev.bottomAnchor.constraint(equalTo: host.bottomAnchor),
      labelPrev.widthAnchor.constraint(equalTo: clipsSlot.widthAnchor),

      labelCenter.leadingAnchor.constraint(equalTo: labelPrev.trailingAnchor),
      labelCenter.topAnchor.constraint(equalTo: host.topAnchor),
      labelCenter.bottomAnchor.constraint(equalTo: host.bottomAnchor),
      labelCenter.widthAnchor.constraint(equalTo: clipsSlot.widthAnchor),

      labelNext.leadingAnchor.constraint(equalTo: labelCenter.trailingAnchor),
      labelNext.topAnchor.constraint(equalTo: host.topAnchor),
      labelNext.bottomAnchor.constraint(equalTo: host.bottomAnchor),
      labelNext.trailingAnchor.constraint(equalTo: host.trailingAnchor),
    ])
  }

  func setStatic(triple: Triple) {
    pendingAnimator?.stopAnimation(true)
    pendingAnimator = nil
    host.transform = .identity
    labelPrev.text = triple.prev
    labelCenter.text = triple.center
    labelNext.text = triple.next
    updateSlotWidth(for: triple)
    setNeedsLayout()
    layoutIfNeeded()
    hostLeadingConstraint.constant = -clipsSlot.bounds.width
  }

  func applyWithSlide(
    fromPreviousCenterDay previousDay: Date,
    newTriple: Triple,
    direction: StepDirection,
    earliest: Date,
    latest: Date,
    calendar: Calendar,
    dayFormatter: DateFormatter
  ) {
    pendingAnimator?.stopAnimation(true)
    pendingAnimator = nil
    host.transform = .identity

    let startTriple = Triple.titles(
      center: previousDay,
      earliest: earliest,
      latest: latest,
      calendar: calendar,
      dayFormatter: dayFormatter
    )
    labelPrev.text = startTriple.prev
    labelCenter.text = startTriple.center
    labelNext.text = startTriple.next
    updateSlotWidth(for: startTriple)
    setNeedsLayout()
    layoutIfNeeded()

    let w = clipsSlot.bounds.width
    let delta: CGFloat = direction == .forward ? -w : w
    hostLeadingConstraint.constant = -w
    layoutIfNeeded()

    let animator = UIViewPropertyAnimator(
      duration: DayChangeSlideTiming.duration,
      controlPoint1: DayChangeSlideTiming.timingControlPoint1,
      controlPoint2: DayChangeSlideTiming.timingControlPoint2
    ) {
      self.host.transform = CGAffineTransform(translationX: delta, y: 0)
    }

    animator.addCompletion { position in
      guard position == .end else { return }
      self.host.transform = .identity
      self.labelPrev.text = newTriple.prev
      self.labelCenter.text = newTriple.center
      self.labelNext.text = newTriple.next
      self.updateSlotWidth(for: newTriple)
      self.setNeedsLayout()
      self.layoutIfNeeded()
      self.hostLeadingConstraint.constant = -self.clipsSlot.bounds.width
    }

    pendingAnimator = animator
    animator.startAnimation()
  }

  private func updateSlotWidth(for triple: Triple) {
    let font = UIFont.systemFont(ofSize: 17, weight: .semibold)
    let w = [triple.prev, triple.center, triple.next]
      .map { text in
        (text as NSString).size(withAttributes: [.font: font]).width
      }
      .max() ?? 0
    slotWidthConstraint.constant = max(ceil(w) + Self.slotHorizontalPadding, 64)
  }

  func cancelPendingAnimation() {
    pendingAnimator?.stopAnimation(true)
    pendingAnimator = nil
    host.transform = .identity
  }
}

// MARK: - Week title carousel (same slide timing as `DayTitleCarouselView`)

private final class WeekTitleCarouselView: UIView {

  enum StepDirection {
    case forward
    case back
  }

  struct Triple {
    let prev: String
    let center: String
    let next: String

    static func titles(
      forWeekContaining day: Date,
      earliestWeekStart: Date,
      latestWeekStart: Date,
      calendar: Calendar,
      rangeFormatter: DateIntervalFormatter
    ) -> Triple {
      func rangeString(forWeekContaining ref: Date) -> String {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: ref) else { return " " }
        let endInclusive = interval.end.addingTimeInterval(-1)
        return rangeFormatter.string(from: interval.start, to: endInclusive)
      }

      let selStart =
        calendar.dateInterval(of: .weekOfYear, for: day)?.start ?? calendar.startOfDay(for: day)

      let centerStr = rangeString(forWeekContaining: day)

      let prevStr: String = {
        guard
          let raw = calendar.date(byAdding: .weekOfYear, value: -1, to: selStart),
          let prevStart = calendar.dateInterval(of: .weekOfYear, for: raw)?.start
        else { return "" }
        guard prevStart >= calendar.startOfDay(for: earliestWeekStart) else { return "" }
        return rangeString(forWeekContaining: raw)
      }()

      let nextStr: String = {
        guard
          let raw = calendar.date(byAdding: .weekOfYear, value: 1, to: selStart),
          let nextStart = calendar.dateInterval(of: .weekOfYear, for: raw)?.start
        else { return "" }
        guard nextStart <= calendar.startOfDay(for: latestWeekStart) else { return "" }
        return rangeString(forWeekContaining: raw)
      }()

      return Triple(prev: prevStr, center: centerStr, next: nextStr)
    }
  }

  private let clipsSlot = UIView()
  private let host = UIView()

  private let labelPrev = UILabel()
  private let labelCenter = UILabel()
  private let labelNext = UILabel()

  private var slotWidthConstraint: NSLayoutConstraint!
  private var hostLeadingConstraint: NSLayoutConstraint!

  private var pendingAnimator: UIViewPropertyAnimator?

  /// Inside the clip: extra air so glyphs don’t kiss the edges while the host is sliding.
  private static let slotHorizontalPadding: CGFloat = 48
  /// Keeps the center pill from consuming the whole bar; text wraps to two lines when needed.
  private static let maxSlotWidth: CGFloat = 268
  /// Insets wrapped text inside each slot (larger ⇒ less edge clipping during transforms).
  private static let slotTextHorizontalInset: CGFloat = 22

  weak var layoutAnimationHost: UIView?

  override init(frame: CGRect) {
    super.init(frame: frame)
    setup()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    setup()
  }

  override var intrinsicContentSize: CGSize {
    CGSize(width: slotWidthConstraint.constant, height: UIView.noIntrinsicMetric)
  }

  private func setup() {
    translatesAutoresizingMaskIntoConstraints = false
    clipsSlot.translatesAutoresizingMaskIntoConstraints = false
    host.translatesAutoresizingMaskIntoConstraints = false
    clipsSlot.clipsToBounds = true

    for l in [labelPrev, labelCenter, labelNext] {
      l.translatesAutoresizingMaskIntoConstraints = false
      l.font = .systemFont(ofSize: 17, weight: .semibold)
      l.textColor = .label
      l.textAlignment = .center
      l.lineBreakMode = .byWordWrapping
      l.numberOfLines = 2
      l.adjustsFontSizeToFitWidth = true
      l.minimumScaleFactor = 0.78
    }

    addSubview(clipsSlot)
    clipsSlot.addSubview(host)
    host.addSubview(labelPrev)
    host.addSubview(labelCenter)
    host.addSubview(labelNext)

    // Width on the carousel root (not on `clipsSlot`) so leading/trailing can pin the clip rect
    // without conflicting with a second width constraint.
    slotWidthConstraint = widthAnchor.constraint(equalToConstant: 120)
    hostLeadingConstraint = host.leadingAnchor.constraint(equalTo: clipsSlot.leadingAnchor)

    NSLayoutConstraint.activate([
      slotWidthConstraint,
      clipsSlot.leadingAnchor.constraint(equalTo: leadingAnchor),
      clipsSlot.trailingAnchor.constraint(equalTo: trailingAnchor),
      clipsSlot.topAnchor.constraint(equalTo: topAnchor),
      clipsSlot.bottomAnchor.constraint(equalTo: bottomAnchor),
      clipsSlot.heightAnchor.constraint(greaterThanOrEqualToConstant: 22),

      host.topAnchor.constraint(equalTo: clipsSlot.topAnchor),
      host.bottomAnchor.constraint(equalTo: clipsSlot.bottomAnchor),
      hostLeadingConstraint,
      host.widthAnchor.constraint(equalTo: clipsSlot.widthAnchor, multiplier: 3),

      labelPrev.leadingAnchor.constraint(equalTo: host.leadingAnchor),
      labelPrev.topAnchor.constraint(equalTo: host.topAnchor),
      labelPrev.bottomAnchor.constraint(equalTo: host.bottomAnchor),
      labelPrev.widthAnchor.constraint(equalTo: clipsSlot.widthAnchor),

      labelCenter.leadingAnchor.constraint(equalTo: labelPrev.trailingAnchor),
      labelCenter.topAnchor.constraint(equalTo: host.topAnchor),
      labelCenter.bottomAnchor.constraint(equalTo: host.bottomAnchor),
      labelCenter.widthAnchor.constraint(equalTo: clipsSlot.widthAnchor),

      labelNext.leadingAnchor.constraint(equalTo: labelCenter.trailingAnchor),
      labelNext.topAnchor.constraint(equalTo: host.topAnchor),
      labelNext.bottomAnchor.constraint(equalTo: host.bottomAnchor),
      labelNext.trailingAnchor.constraint(equalTo: host.trailingAnchor),
    ])
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    let inner = max(clipsSlot.bounds.width - Self.slotTextHorizontalInset, 1)
    for l in [labelPrev, labelCenter, labelNext] {
      l.preferredMaxLayoutWidth = inner
    }
  }

  func setStatic(triple: Triple, animatedLayout: Bool) {
    pendingAnimator?.stopAnimation(true)
    pendingAnimator = nil
    clipsSlot.clipsToBounds = true
    host.transform = .identity
    labelPrev.text = triple.prev
    labelCenter.text = triple.center
    labelNext.text = triple.next
    let oldWidth = slotWidthConstraint.constant
    updateSlotWidth(for: [triple])
    setNeedsLayout()
    layoutIfNeeded()
    hostLeadingConstraint.constant = -clipsSlot.bounds.width
    if animatedLayout, abs(oldWidth - slotWidthConstraint.constant) > 0.5 {
      animateLayoutHostIfNeeded()
    }
  }

  func applyWithSlide(
    fromPreviousWeekStart previousWeekStart: Date,
    newTriple: Triple,
    direction: StepDirection,
    earliestWeekStart: Date,
    latestWeekStart: Date,
    calendar: Calendar,
    rangeFormatter: DateIntervalFormatter
  ) {
    pendingAnimator?.stopAnimation(true)
    pendingAnimator = nil
    clipsSlot.clipsToBounds = true
    host.transform = .identity

    let startTriple = Triple.titles(
      forWeekContaining: previousWeekStart,
      earliestWeekStart: earliestWeekStart,
      latestWeekStart: latestWeekStart,
      calendar: calendar,
      rangeFormatter: rangeFormatter
    )
    labelPrev.text = startTriple.prev
    labelCenter.text = startTriple.center
    labelNext.text = startTriple.next
    // Wide enough for both weeks so nothing is tighter than the incoming row during the slide.
    updateSlotWidth(for: [startTriple, newTriple])
    setNeedsLayout()
    layoutIfNeeded()

    let w = clipsSlot.bounds.width
    let delta: CGFloat = direction == .forward ? -w : w
    hostLeadingConstraint.constant = -w
    layoutIfNeeded()

    // `clipsSlot` + transform can clip subpixel glyph edges; relax only while animating.
    clipsSlot.clipsToBounds = false

    let animator = UIViewPropertyAnimator(
      duration: DayChangeSlideTiming.duration,
      controlPoint1: DayChangeSlideTiming.timingControlPoint1,
      controlPoint2: DayChangeSlideTiming.timingControlPoint2
    ) {
      self.host.transform = CGAffineTransform(translationX: delta, y: 0)
    }

    animator.addCompletion { position in
      guard position == .end else { return }
      self.host.transform = .identity
      self.labelPrev.text = newTriple.prev
      self.labelCenter.text = newTriple.center
      self.labelNext.text = newTriple.next
      self.updateSlotWidth(for: [newTriple])
      self.setNeedsLayout()
      self.layoutIfNeeded()
      self.hostLeadingConstraint.constant = -self.clipsSlot.bounds.width
      self.animateLayoutHostIfNeeded {
        self.clipsSlot.clipsToBounds = true
      }
    }

    pendingAnimator = animator
    animator.startAnimation()
  }

  private func animateLayoutHostIfNeeded(completion: (() -> Void)? = nil) {
    guard let hostView = layoutAnimationHost else {
      completion?()
      return
    }
    let timing = UICubicTimingParameters(
      controlPoint1: DayChangeSlideTiming.timingControlPoint1,
      controlPoint2: DayChangeSlideTiming.timingControlPoint2
    )
    let animator = UIViewPropertyAnimator(duration: DayChangeSlideTiming.duration, timingParameters: timing)
    animator.addAnimations {
      hostView.layoutIfNeeded()
    }
    animator.addCompletion { pos in
      guard pos == .end else { return }
      completion?()
    }
    animator.startAnimation()
  }

  private func updateSlotWidth(for triples: [Triple]) {
    let font = UIFont.systemFont(ofSize: 17, weight: .semibold)
    let maxTextWidth = Self.maxSlotWidth - Self.slotHorizontalPadding
    let texts = triples.flatMap { [$0.prev, $0.center, $0.next] }
    let w = texts
      .map { text -> CGFloat in
        let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return 0 }
        let single = ceil((text as NSString).size(withAttributes: [.font: font]).width)
        return min(single, maxTextWidth)
      }
      .max() ?? 0
    let raw = max(w + Self.slotHorizontalPadding, 64)
    slotWidthConstraint.constant = min(raw, Self.maxSlotWidth)
    invalidateIntrinsicContentSize()
  }
}

// MARK: - Week navigator (same layout as day navigator; center shows calendar week range)

/// Week stepping with the same glass chevron layout as `DayNavigatorPaletteView`.
final class WeekNavigatorPaletteView: UIView {

  var onStepWeek: ((Int) -> Void)?
  var onCenterTapped: (() -> Void)?

  private let prevButton = UIButton(type: .system)
  private let nextButton = UIButton(type: .system)
  private let centerButton = UIButton(type: .system)
  private let weekTitleCarousel = WeekTitleCarouselView()

  private let prevGlass = GlassPillWrapper()
  private let centerGlass = GlassPillWrapper()
  private let nextGlass = GlassPillWrapper()

  private let stackView: UIStackView = {
    let s = UIStackView()
    s.translatesAutoresizingMaskIntoConstraints = false
    s.axis = .horizontal
    s.alignment = .center
    s.distribution = .fill
    s.spacing = 8
    return s
  }()

  private static let rangeFormatter: DateIntervalFormatter = {
    let f = DateIntervalFormatter()
    f.dateStyle = .medium
    f.timeStyle = .none
    return f
  }()

  private static let sidePillHeight: CGFloat = 44
  private static let centerPillHeight: CGFloat = 52

  private static let buttonPressScale: CGFloat = 0.97
  private static let buttonPressAnimationDuration: TimeInterval = 0.075

  /// Week start of the last painted center chip; used to pick slide direction on ±1 week changes.
  private var lastDisplayedWeekStart: Date?

  override init(frame: CGRect) {
    super.init(frame: frame)
    setup()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    setup()
  }

  private func setup() {
    translatesAutoresizingMaskIntoConstraints = false
    backgroundColor = .clear

    let chevronConfig = UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)

    func styleChevronButton(_ button: UIButton, systemName: String) {
      var config = UIButton.Configuration.plain()
      config.image = UIImage(systemName: systemName, withConfiguration: chevronConfig)
      config.preferredSymbolConfigurationForImage = chevronConfig
      config.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16)
      button.configuration = config
      button.tintColor = .label
    }

    styleChevronButton(prevButton, systemName: "chevron.left")
    styleChevronButton(nextButton, systemName: "chevron.right")

    prevButton.addAction(UIAction { [weak self] _ in
      self?.onStepWeek?(-1)
      HapticsHelper.superLightHaptic()
    }, for: .touchUpInside)
    nextButton.addAction(UIAction { [weak self] _ in
      self?.onStepWeek?(1)
      HapticsHelper.superLightHaptic()
    }, for: .touchUpInside)
    centerButton.addAction(UIAction { [weak self] _ in
      guard let self, let onCenter = self.onCenterTapped else { return }
      onCenter()
      HapticsHelper.superLightHaptic()
    }, for: .touchUpInside)

    prevGlass.embed(prevButton)
    centerGlass.embed(centerButton)
    nextGlass.embed(nextButton)

    Self.attachPressScaling(prevButton, container: prevGlass)
    Self.attachPressScaling(centerButton, container: centerGlass)
    Self.attachPressScaling(nextButton, container: nextGlass)

    weekTitleCarousel.translatesAutoresizingMaskIntoConstraints = false
    weekTitleCarousel.isUserInteractionEnabled = false
    weekTitleCarousel.layoutAnimationHost = self
    centerButton.addSubview(weekTitleCarousel)

    var centerConfig = UIButton.Configuration.plain()
    // Week labels are wide; keep insets modest so the pill stays proportional to the chevrons.
    // Vertical insets must be large enough that the button fills the full pill height so the
    // entire glass surface is tappable, not just the text line.
    centerConfig.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: 20, bottom: 14, trailing: 20)
    centerConfig.attributedTitle = nil
    centerConfig.title = " "
    centerConfig.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
      var out = incoming
      out.font = .systemFont(ofSize: 17, weight: .semibold)
      out.foregroundColor = .clear
      return out
    }
    centerButton.configuration = centerConfig

    stackView.addArrangedSubview(prevGlass)
    stackView.addArrangedSubview(centerGlass)
    stackView.addArrangedSubview(nextGlass)

    prevGlass.setContentHuggingPriority(.required, for: .horizontal)
    nextGlass.setContentHuggingPriority(.required, for: .horizontal)
    centerGlass.setContentHuggingPriority(.defaultLow, for: .horizontal)

    addSubview(stackView)

    NSLayoutConstraint.activate([
      stackView.centerXAnchor.constraint(equalTo: centerXAnchor),
      stackView.topAnchor.constraint(equalTo: topAnchor, constant: 8),
      stackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
      widthAnchor.constraint(equalTo: stackView.widthAnchor),

      prevGlass.heightAnchor.constraint(equalToConstant: Self.sidePillHeight),
      nextGlass.heightAnchor.constraint(equalToConstant: Self.sidePillHeight),
      centerGlass.heightAnchor.constraint(equalToConstant: Self.centerPillHeight),

      weekTitleCarousel.centerXAnchor.constraint(equalTo: centerButton.centerXAnchor),
      weekTitleCarousel.centerYAnchor.constraint(equalTo: centerButton.centerYAnchor),
      weekTitleCarousel.leadingAnchor.constraint(
        greaterThanOrEqualTo: centerButton.leadingAnchor, constant: 18),
      weekTitleCarousel.trailingAnchor.constraint(
        lessThanOrEqualTo: centerButton.trailingAnchor, constant: -18),
    ])
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    if weekTitleCarousel.superview === centerButton {
      centerButton.bringSubviewToFront(weekTitleCarousel)
    }
  }

  private static func attachPressScaling(_ button: UIButton, container: UIView) {
    button.addAction(
      UIAction { _ in
        UIView.animate(withDuration: buttonPressAnimationDuration) {
          container.transform = CGAffineTransform(
            scaleX: buttonPressScale,
            y: buttonPressScale
          )
        }
      },
      for: .touchDown
    )
    let release = UIAction { _ in
      UIView.animate(withDuration: buttonPressAnimationDuration) {
        container.transform = .identity
      }
    }
    button.addAction(release, for: .touchDragExit)
    button.addAction(release, for: .touchUpOutside)
    button.addAction(release, for: .touchUpInside)
    button.addAction(release, for: .touchCancel)
  }

  /// `selectedWeekContaining` is any day in the week to display. Navigation is bounded by calendar weeks that overlap `earliestDay` … `latestDay` (typically first log day through today).
  func configure(
    selectedWeekContaining: Date,
    earliestDay: Date,
    latestDay: Date,
    calendar: Calendar = .current
  ) {
    let weekStart: (Date) -> Date = { d in
      calendar.dateInterval(of: .weekOfYear, for: d)?.start
        ?? calendar.startOfDay(for: d)
    }

    let sel = weekStart(selectedWeekContaining)
    let earliest = weekStart(earliestDay)
    let latest = weekStart(latestDay)

    prevButton.isEnabled = sel > earliest
    nextButton.isEnabled = sel < latest
    centerButton.isUserInteractionEnabled = onCenterTapped != nil

    let triple = WeekTitleCarouselView.Triple.titles(
      forWeekContaining: selectedWeekContaining,
      earliestWeekStart: earliest,
      latestWeekStart: latest,
      calendar: calendar,
      rangeFormatter: Self.rangeFormatter
    )

    if let previous = lastDisplayedWeekStart,
      !calendar.isDate(previous, equalTo: sel, toGranularity: .weekOfYear),
      let days = calendar.dateComponents([.day], from: previous, to: sel).day,
      abs(days) == 7
    {
      let direction: WeekTitleCarouselView.StepDirection = sel > previous ? .forward : .back
      weekTitleCarousel.applyWithSlide(
        fromPreviousWeekStart: previous,
        newTriple: triple,
        direction: direction,
        earliestWeekStart: earliest,
        latestWeekStart: latest,
        calendar: calendar,
        rangeFormatter: Self.rangeFormatter
      )
    } else {
      let animatedLayout = lastDisplayedWeekStart != nil
      weekTitleCarousel.setStatic(triple: triple, animatedLayout: animatedLayout)
    }

    lastDisplayedWeekStart = sel
  }
}

// MARK: - Glass pill

fileprivate final class GlassPillWrapper: UIVisualEffectView {

  override init(effect: UIVisualEffect?) {
    super.init(effect: effect)
    commonInit()
  }

  convenience init() {
    if #available(iOS 26.0, *) {
      let glass = UIGlassEffect(style: .regular)
      // Let UIButton receive taps; interactive glass can steal / reshape hit regions.
      glass.isInteractive = false
      self.init(effect: glass)
    } else {
      self.init(effect: UIBlurEffect(style: .systemChromeMaterial))
    }
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    commonInit()
  }

  private func commonInit() {
    clipsToBounds = true
    layer.cornerCurve = .continuous
    translatesAutoresizingMaskIntoConstraints = false
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    layer.cornerRadius = bounds.height / 2
  }

  func embed(_ button: UIButton) {
    button.translatesAutoresizingMaskIntoConstraints = false
    contentView.addSubview(button)
    NSLayoutConstraint.activate([
      button.topAnchor.constraint(equalTo: contentView.topAnchor),
      button.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
      button.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
      button.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
    ])
  }
}
