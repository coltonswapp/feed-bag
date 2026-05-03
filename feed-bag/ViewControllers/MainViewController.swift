//
//  MainViewController.swift
//  feed-bag
//

import UIKit

final class MainViewController: UIViewController {
  private let logStore = LogStore.shared
  private let dayNavigatorView = DayNavigatorPaletteView()

  private let dayPagingScrollView: UIScrollView = {
    let s = UIScrollView()
    s.translatesAutoresizingMaskIntoConstraints = false
    s.isPagingEnabled = true
    s.isScrollEnabled = false
    s.showsHorizontalScrollIndicator = false
    s.showsVerticalScrollIndicator = false
    s.bounces = false
    s.contentInsetAdjustmentBehavior = .never
    s.clipsToBounds = false
    return s
  }()

  private let pagingContentView: UIView = {
    let v = UIView()
    v.translatesAutoresizingMaskIntoConstraints = false
    return v
  }()

  private var pageCollectionViews: [UICollectionView] = []
  private var pageHeroBackdrops: [ScrollingHeroBackdropView] = []
  /// Slot 0 = day before center, 1 = `selectedDate`, 2 = day after; `nil` = out of allowed range (empty page).
  private var pageDates: [Date?] = [nil, nil, nil]

  private var pagingOffsetAnimator: UIViewPropertyAnimator?
  private var isPageTurnAnimating = false

  private let startFeedingButton: NNPrimaryButton = {
    let b = NNPrimaryButton(
      title: "Start feeding",
      backgroundColor: UIColor.tintColor.withAlphaComponent(1.0),
      foregroundColor: .white
    )
    b.isOpaque = false
    b.translatesAutoresizingMaskIntoConstraints = false
    return b
  }()

  private let logButton: NNPrimaryButton = {
    let b = NNPrimaryButton(
      title: "Log",
      image: UIImage(systemName: "plus"),
      backgroundColor: UIColor.tertiarySystemGroupedBackground.withAlphaComponent(1.0),
      foregroundColor: .label
    )
    b.isOpaque = false
    b.translatesAutoresizingMaskIntoConstraints = false
    return b
  }()

  private let activeFeedingBanner = ActiveFeedingBannerView()

  private let actionView: UIStackView = {
    let s = UIStackView()
    s.translatesAutoresizingMaskIntoConstraints = false
    s.axis = .horizontal
    s.spacing = 10
    s.distribution = .fill
    return s
  }()

  private lazy var navBarBlurView: UIVisualEffectView = {
    let v = UIVisualEffectView()
    v.translatesAutoresizingMaskIntoConstraints = false
    v.alpha = 1
    if let mask = UIImage(named: "testBG3")?.flippedVertically(),
       let effect = UIBlurEffect.variableBlurEffect(radius: 16, maskImage: mask) {
      v.effect = effect
    } else {
      v.effect = UIBlurEffect(style: .systemChromeMaterial)
    }
    return v
  }()

  /// Frosted strip behind the bottom action bar; mask fades blur upward into the list.
  private lazy var actionBarBlurView: UIVisualEffectView = {
    let v = UIVisualEffectView()
    v.translatesAutoresizingMaskIntoConstraints = false
    v.alpha = 1
    v.isUserInteractionEnabled = false
    if let mask = UIImage(named: "testBG3"),
       let effect = UIBlurEffect.variableBlurEffect(radius: 16, maskImage: mask) {
      v.effect = effect
    } else {
      v.effect = UIBlurEffect(style: .systemChromeMaterial)
    }
    return v
  }()

  private var logButtonWidthConstraint: NSLayoutConstraint?

  /// Set before `selectedDate` when changing day via navigator so `reloadList()` can match slide direction (+1 next, −1 previous).
  private var pendingDayStepDelta: Int?

  private var selectedDate: Date = Calendar.current.startOfDay(for: Date()) {
    didSet {
      refreshDayNavigator()
      reloadList()
    }
  }

  override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
    super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .systemGroupedBackground

    title = "BabyLog"
    navigationItem.largeTitleDisplayMode = .never

    navigationItem.rightBarButtonItem = UIBarButtonItem(
      image: UIImage(systemName: "gearshape"),
      style: .plain,
      target: self,
      action: #selector(settingsTapped)
    )

    dayNavigatorView.onStepDay = { [weak self] delta in
      guard let self else { return }
      let cal = Calendar.current
      guard let next = cal.date(byAdding: .day, value: delta, to: self.selectedDate) else {
        self.pendingDayStepDelta = nil
        return
      }
      self.pendingDayStepDelta = delta
      self.selectedDate = cal.startOfDay(for: next)
      AppHaptics.superLight()
    }
    dayNavigatorView.onCenterTapped = { [weak self] in self?.presentDayJumpSheet() }
    refreshDayNavigator()

    configureCollectionView()

    NotificationCenter.default.addObserver(
      self, selector: #selector(logsChanged), name: .logsDidChange, object: nil)
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(applicationDidBecomeActiveNotification),
      name: UIApplication.didBecomeActiveNotification,
      object: nil
    )
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(appAccentColorDidChangeNotification),
      name: .appAccentColorDidChange,
      object: nil
    )

    reloadList()
  }

  deinit {
    NotificationCenter.default.removeObserver(self, name: .logsDidChange, object: nil)
    NotificationCenter.default.removeObserver(
      self, name: UIApplication.didBecomeActiveNotification, object: nil)
    NotificationCenter.default.removeObserver(self, name: .appAccentColorDidChange, object: nil)
  }

  @objc private func appAccentColorDidChangeNotification() {
    applyChromeAccentFromSettings()
  }

  /// Window tint, hero gradient, and controls that snapshot accent at init.
  private func applyChromeAccentFromSettings() {
    let accent = UserSettings.accentColor.uiColor
    view.window?.tintColor = accent
    startFeedingButton.replaceAccentBackground(accent)
    activeFeedingBanner.syncAccentFill()
    for backdrop in pageHeroBackdrops {
      backdrop.refreshHeroGradient()
    }
    pageCollectionViews.forEach { $0.reloadData() }
  }

  // MARK: - Layout

  private func createLayout(forPageIndex pageIndex: Int) -> UICollectionViewCompositionalLayout {
    UICollectionViewCompositionalLayout { [weak self] sectionIndex, _ in
      guard let self else { return nil }
      let kinds = self.dayListSections(forPageIndex: pageIndex)
      guard sectionIndex < kinds.count else { return nil }
      switch kinds[sectionIndex] {
      case .empty:
        let section = Self.makeEstimatedSection(
          estimatedHeight: 56, insets: .init(top: 8, leading: 16, bottom: 12, trailing: 16))
        section.interGroupSpacing = 8
        return section

      case .dashboard:
        let section = Self.makeEstimatedSection(
          estimatedHeight: 104,
          insets: .init(top: 8, leading: 16, bottom: 4, trailing: 16))
        section.interGroupSpacing = 8
        if self.shouldShowDayLogHeader(forPageIndex: pageIndex) {
          let header = NSCollectionLayoutBoundarySupplementaryItem(
            layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(36)),
            elementKind: UICollectionView.elementKindSectionHeader,
            alignment: .top
          )
          section.boundarySupplementaryItems = [header]
        }
        return section

      case .morningLogs:
        let section = Self.makeEstimatedSection(
          estimatedHeight: 56,
          insets: .init(top: 4, leading: 16, bottom: 4, trailing: 16))
        section.interGroupSpacing = 8
        let header = NSCollectionLayoutBoundarySupplementaryItem(
          layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(36)),
          elementKind: UICollectionView.elementKindSectionHeader,
          alignment: .top
        )
        section.boundarySupplementaryItems = [header]
        return section

      case .afternoonLogs:
        let section = Self.makeEstimatedSection(
          estimatedHeight: 56,
          insets: .init(top: 4, leading: 16, bottom: 12, trailing: 16))
        section.interGroupSpacing = 8
        let header = NSCollectionLayoutBoundarySupplementaryItem(
          layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(36)),
          elementKind: UICollectionView.elementKindSectionHeader,
          alignment: .top
        )
        section.boundarySupplementaryItems = [header]
        return section
      }
    }
  }

  private static func makeEstimatedSection(
    estimatedHeight: CGFloat, insets: NSDirectionalEdgeInsets
  ) -> NSCollectionLayoutSection {
    let item = NSCollectionLayoutItem(
      layoutSize: .init(
        widthDimension: .fractionalWidth(1), heightDimension: .estimated(estimatedHeight)))
    let group = NSCollectionLayoutGroup.vertical(
      layoutSize: .init(
        widthDimension: .fractionalWidth(1), heightDimension: .estimated(estimatedHeight)),
      subitems: [item])
    let section = NSCollectionLayoutSection(group: group)
    section.contentInsets = insets
    return section
  }

  private static let buttonHeight: CGFloat = 55
  private static let buttonBottomPadding: CGFloat = 12
  private static let buttonHorizontalPadding: CGFloat = 16
  /// Extra scroll padding below the last cell (above the action bar + blur).
  private static let collectionViewBottomInsetExtra: CGFloat = 32
  /// How far the blur view extends **above** the action bar (smaller = shorter strip).
  private static let actionBarBlurTopOutset: CGFloat = 28

  /// Padding from the safe-area top (below the nav bar) to the day navigator strip.
  private static let dayNavigatorTopOffset: CGFloat = 0
  private static let dayNavigatorHeight: CGFloat = 68
  private static let dayNavigatorListGap: CGFloat = 8
  /// Extra hero height above nominal top so top rubber-band doesn’t reveal empty space.
  private static let heroBackdropOverscrollBleed: CGFloat = 120

  private func configureCollectionView() {
    view.addSubview(navBarBlurView)
    NSLayoutConstraint.activate([
      navBarBlurView.topAnchor.constraint(equalTo: view.topAnchor),
      navBarBlurView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      navBarBlurView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      navBarBlurView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
    ])

    view.addSubview(dayPagingScrollView)
    dayPagingScrollView.addSubview(pagingContentView)

    for pageIndex in 0..<3 {
      let cv = UICollectionView(
        frame: .zero, collectionViewLayout: createLayout(forPageIndex: pageIndex))
      cv.translatesAutoresizingMaskIntoConstraints = false
      cv.backgroundColor = .clear
      cv.dataSource = self
      cv.delegate = self
      cv.alwaysBounceVertical = true
      cv.keyboardDismissMode = .onDrag
      cv.contentInsetAdjustmentBehavior = .never
      cv.tag = pageIndex
      cv.clipsToBounds = false

      cv.register(LogCell.self, forCellWithReuseIdentifier: LogCell.reuseId)
      cv.register(DaySummaryCell.self, forCellWithReuseIdentifier: DaySummaryCell.reuseId)
      cv.register(EmptyStateCell.self, forCellWithReuseIdentifier: EmptyStateCell.reuseId)
      cv.register(
        DaySectionHeaderView.self,
        forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
        withReuseIdentifier: DaySectionHeaderView.reuseId
      )

      let heroBackdrop = ScrollingHeroBackdropView()
      cv.insertSubview(heroBackdrop, at: 0)

      pagingContentView.addSubview(cv)
      pageCollectionViews.append(cv)
      pageHeroBackdrops.append(heroBackdrop)
    }

    let guide = dayPagingScrollView.frameLayoutGuide
    let content = dayPagingScrollView.contentLayoutGuide

    NSLayoutConstraint.activate([
      pagingContentView.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      pagingContentView.topAnchor.constraint(equalTo: content.topAnchor),
      pagingContentView.trailingAnchor.constraint(equalTo: content.trailingAnchor),
      pagingContentView.bottomAnchor.constraint(equalTo: content.bottomAnchor),
      pagingContentView.heightAnchor.constraint(equalTo: guide.heightAnchor),
      pagingContentView.widthAnchor.constraint(equalTo: guide.widthAnchor, multiplier: 3),

      pageCollectionViews[0].leadingAnchor.constraint(equalTo: pagingContentView.leadingAnchor),
      pageCollectionViews[0].topAnchor.constraint(equalTo: pagingContentView.topAnchor),
      pageCollectionViews[0].bottomAnchor.constraint(equalTo: pagingContentView.bottomAnchor),
      pageCollectionViews[0].widthAnchor.constraint(equalTo: guide.widthAnchor),

      pageCollectionViews[1].leadingAnchor.constraint(
        equalTo: pageCollectionViews[0].trailingAnchor),
      pageCollectionViews[1].topAnchor.constraint(equalTo: pagingContentView.topAnchor),
      pageCollectionViews[1].bottomAnchor.constraint(equalTo: pagingContentView.bottomAnchor),
      pageCollectionViews[1].widthAnchor.constraint(equalTo: guide.widthAnchor),

      pageCollectionViews[2].leadingAnchor.constraint(
        equalTo: pageCollectionViews[1].trailingAnchor),
      pageCollectionViews[2].topAnchor.constraint(equalTo: pagingContentView.topAnchor),
      pageCollectionViews[2].trailingAnchor.constraint(equalTo: pagingContentView.trailingAnchor),
      pageCollectionViews[2].bottomAnchor.constraint(equalTo: pagingContentView.bottomAnchor),
      pageCollectionViews[2].widthAnchor.constraint(equalTo: guide.widthAnchor),
    ])

    view.insertSubview(dayNavigatorView, aboveSubview: dayPagingScrollView)
    view.bringSubviewToFront(navBarBlurView)
    view.addSubview(actionView)
    view.insertSubview(actionBarBlurView, belowSubview: actionView)

    NSLayoutConstraint.activate([
      dayNavigatorView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      dayNavigatorView.topAnchor.constraint(
        equalTo: view.safeAreaLayoutGuide.topAnchor, constant: Self.dayNavigatorTopOffset),
      dayNavigatorView.heightAnchor.constraint(equalToConstant: Self.dayNavigatorHeight),

      dayPagingScrollView.topAnchor.constraint(equalTo: view.topAnchor),
      dayPagingScrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      dayPagingScrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      dayPagingScrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

      actionBarBlurView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      actionBarBlurView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      actionBarBlurView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
      actionBarBlurView.topAnchor.constraint(
        equalTo: actionView.topAnchor, constant: -Self.actionBarBlurTopOutset),

      actionView.leadingAnchor.constraint(
        equalTo: view.leadingAnchor, constant: Self.buttonHorizontalPadding),
      actionView.trailingAnchor.constraint(
        equalTo: view.trailingAnchor, constant: -Self.buttonHorizontalPadding),
      actionView.bottomAnchor.constraint(
        equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -Self.buttonBottomPadding),
      actionView.heightAnchor.constraint(equalToConstant: Self.buttonHeight),
    ])

    startFeedingButton.addAction(
      UIAction { [weak self] _ in
        self?.presentFeeding(startingSide: nil)
      }, for: .touchUpInside)

    logButton.addAction(
      UIAction { [weak self] _ in
        self?.logTapped()
      }, for: .touchUpInside)

    activeFeedingBanner.onTap = { [weak self] in
      self?.presentFeeding(startingSide: nil)
    }

    configureScrollEdgeEffects()
  }

  /// Scroll edge (“liquid glass”) effects attach to each `UIScrollView`. The day pager fills the
  /// screen and would otherwise claim top/bottom effects; hide those on the pager. Day lists use
  /// a soft top edge; the **bottom** edge is hidden so the only bottom frost is `actionBarBlurView`
  /// (tuning `actionBarBlurTopOutset` otherwise had almost no visible effect next to `.soft`).
  private func configureScrollEdgeEffects() {
    for edge in [
      dayPagingScrollView.topEdgeEffect, dayPagingScrollView.bottomEdgeEffect,
      dayPagingScrollView.leftEdgeEffect, dayPagingScrollView.rightEdgeEffect,
    ] {
      edge.isHidden = true
    }
    for cv in pageCollectionViews {
      cv.topEdgeEffect.isHidden = false
      cv.topEdgeEffect.style = .soft
      cv.bottomEdgeEffect.isHidden = true
      cv.leftEdgeEffect.isHidden = true
      cv.rightEdgeEffect.isHidden = true
    }
  }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    applyChromeAccentFromSettings()
    if let bar = navigationController?.navigationBar {
      let transparent = UINavigationBarAppearance()
      transparent.configureWithTransparentBackground()
      bar.standardAppearance = transparent
      bar.scrollEdgeAppearance = transparent
      bar.compactAppearance = transparent
      bar.compactScrollEdgeAppearance = transparent
      bar.prefersLargeTitles = false
      bar.isTranslucent = true
    }
    reloadList()
    refreshBottomBar()
    Task { @MainActor in
      await LiveActivityManager.shared.refreshIdleIfNeeded()
      guard self.viewIfLoaded?.window != nil else { return }
      self.reloadList()
      self.refreshBottomBar()
    }
  }

  @objc private func applicationDidBecomeActiveNotification() {
    Task { @MainActor in
      LogStore.shared.reloadFromDisk()
      await LiveActivityManager.shared.refreshIdleIfNeeded()
      guard self.viewIfLoaded?.window != nil else { return }
      self.reloadList()
      self.refreshBottomBar()
    }
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    activeFeedingBanner.stopUpdates()
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    let topInset =
      view.safeAreaInsets.top + Self.dayNavigatorTopOffset + Self.dayNavigatorHeight
      + Self.dayNavigatorListGap
    let bottomInset =
      Self.buttonHeight + Self.buttonBottomPadding + view.safeAreaInsets.bottom
      + Self.collectionViewBottomInsetExtra
    for cv in pageCollectionViews {
      cv.contentInset.top = topInset
      cv.verticalScrollIndicatorInsets.top = topInset
      cv.contentInset.bottom = bottomInset
      cv.verticalScrollIndicatorInsets.bottom = bottomInset
    }

    updateHeroBackdropLayoutIfNeeded()

    let w = dayPagingScrollView.bounds.width
    guard w > 0, pagingOffsetAnimator?.isRunning != true, !isPageTurnAnimating else { return }
    let page = max(0, min(2, Int(round(dayPagingScrollView.contentOffset.x / w))))
    dayPagingScrollView.contentOffset = CGPoint(x: CGFloat(page) * w, y: 0)
  }

  /// Hero is a plain subview in content coordinates; extends through top/bottom `contentInset`.
  /// UIScrollView moves it with `contentOffset`; we resize when `contentSize` / insets change.
  private func updateHeroBackdropLayoutIfNeeded() {
    for cv in pageCollectionViews {
      updateHeroBackdropLayout(for: cv)
    }
  }

  private func updateHeroBackdropLayout(for cv: UICollectionView) {
    guard let idx = pageCollectionViews.firstIndex(of: cv),
      idx < pageHeroBackdrops.count
    else { return }
    let backdrop = pageHeroBackdrops[idx]
    let top = cv.contentInset.top
    let bottom = cv.contentInset.bottom
    let w = cv.bounds.width
    guard w > 0 else { return }
    let pad = Self.heroBackdropOverscrollBleed
    let bodyHeight = cv.contentSize.height
    let totalHeight = bodyHeight + top + bottom
    let minHeight = cv.bounds.height + top + bottom
    let baseHeight = max(totalHeight, minHeight)
    backdrop.frame = CGRect(x: 0, y: -top - pad, width: w, height: baseHeight + pad)
    cv.sendSubviewToBack(backdrop)
  }

  private func applyPageDates(center: Date) {
    let cal = Calendar.current
    let range = logStore.calendarDateRange()
    let earliest = cal.startOfDay(for: range.start)
    let latest = cal.startOfDay(for: Date())
    let c = cal.startOfDay(for: center)
    let rawLeft =
      cal.date(byAdding: .day, value: -1, to: c).map { cal.startOfDay(for: $0) }
    let rawRight =
      cal.date(byAdding: .day, value: 1, to: c).map { cal.startOfDay(for: $0) }
    pageDates[0] = rawLeft.flatMap { $0 >= earliest && $0 <= latest ? $0 : nil }
    pageDates[1] = c
    pageDates[2] = rawRight.flatMap { $0 >= earliest && $0 <= latest ? $0 : nil }
  }

  private func reloadAllPages() {
    for cv in pageCollectionViews {
      cv.reloadData()
      cv.collectionViewLayout.invalidateLayout()
    }
  }

  // MARK: - Data

  @objc private func logsChanged() {
    refreshDayNavigator()
    reloadList()
    refreshBottomBar()
  }

  private func refreshDayNavigator() {
    let range = logStore.calendarDateRange()
    let cal = Calendar.current
    dayNavigatorView.configure(
      selectedDate: selectedDate,
      earliestDay: cal.startOfDay(for: range.start),
      latestDay: cal.startOfDay(for: Date())
    )
  }

  private func reloadList() {
    let delta = pendingDayStepDelta
    pendingDayStepDelta = nil
    let w = dayPagingScrollView.bounds.width
    let cal = Calendar.current

    if let d = delta, d != 0, dayPagingScrollView.window != nil, w > 0,
      let oldCenter = cal.date(byAdding: .day, value: -d, to: selectedDate).map({
        cal.startOfDay(for: $0)
      })
    {
      pagingOffsetAnimator?.stopAnimation(true)
      pagingOffsetAnimator = nil

      applyPageDates(center: oldCenter)
      reloadAllPages()
      dayPagingScrollView.setContentOffset(CGPoint(x: w, y: 0), animated: false)
      view.layoutIfNeeded()

      let targetX: CGFloat = d > 0 ? w * 2 : 0
      isPageTurnAnimating = true
      let animator = UIViewPropertyAnimator(
        duration: DayChangeSlideTiming.duration,
        controlPoint1: DayChangeSlideTiming.timingControlPoint1,
        controlPoint2: DayChangeSlideTiming.timingControlPoint2
      ) { [weak self] in
        self?.dayPagingScrollView.contentOffset = CGPoint(x: targetX, y: 0)
      }
      animator.addCompletion { [weak self] position in
        guard let self, position == .end else { return }
        self.isPageTurnAnimating = false
        self.pagingOffsetAnimator = nil
        self.applyPageDates(center: self.selectedDate)
        self.reloadAllPages()
        self.dayPagingScrollView.setContentOffset(CGPoint(x: w, y: 0), animated: false)
      }
      pagingOffsetAnimator = animator
      animator.startAnimation()
    } else {
      applyPageDates(center: selectedDate)
      reloadAllPages()
      if w > 0, !isPageTurnAnimating {
        dayPagingScrollView.setContentOffset(CGPoint(x: w, y: 0), animated: false)
      }
    }
  }

  // MARK: - Helpers

  private func sectionTitle(for day: Date) -> String {
    let cal = Calendar.current
    if cal.isDateInToday(day) { return "Today" }
    if cal.isDateInYesterday(day) { return "Yesterday" }
    let f = DateFormatter()
    f.dateFormat = "MMM d"
    return f.string(from: day)
  }

  private func logs(forPageIndex pageIndex: Int) -> [BabyLog] {
    guard let d = pageDates[pageIndex] else { return [] }
    return logStore.logs(for: d)
  }

  private func showsInProgressFeedRow(for day: Date?) -> Bool {
    guard let day, Calendar.current.isDateInToday(day) else { return false }
    return LiveActivityManager.shared.activeSessionContentStateIfActive() != nil
  }

  /// Before noon on the calendar day → “Morning”; noon onward → “Afternoon & evening”.
  private func isMorningHour(_ date: Date) -> Bool {
    Calendar.current.component(.hour, from: date) < 12
  }

  private func logsInMorning(_ logs: [BabyLog]) -> [BabyLog] {
    logs.filter { isMorningHour($0.startDate) }
  }

  private func logsInAfternoon(_ logs: [BabyLog]) -> [BabyLog] {
    logs.filter { !isMorningHour($0.startDate) }
  }

  private func inProgressSessionIsMorning(forPageIndex pageIndex: Int) -> Bool {
    guard let state = LiveActivityManager.shared.activeSessionContentStateIfActive() else {
      return false
    }
    return isMorningHour(state.feedingStartTime)
  }

  private enum DayListSectionKind {
    case empty
    case dashboard
    case morningLogs
    case afternoonLogs
  }

  /// Section 0 is always the dashboard when the day has data; following sections are afternoon & evening (later in the day) then morning.
  private func dayListSections(forPageIndex pageIndex: Int) -> [DayListSectionKind] {
    let pageLogs = logs(forPageIndex: pageIndex)
    let inProgress = showsInProgressFeedRow(for: pageDates[pageIndex])
    if pageLogs.isEmpty, !inProgress { return [.empty] }

    let morning = logsInMorning(pageLogs)
    let afternoon = logsInAfternoon(pageLogs)
    let ipMorning = inProgress && inProgressSessionIsMorning(forPageIndex: pageIndex)
    let ipAfternoon = inProgress && !inProgressSessionIsMorning(forPageIndex: pageIndex)

    let showMorning = !morning.isEmpty || ipMorning
    let isTodayPage = pageDates[pageIndex].map { Calendar.current.isDateInToday($0) } ?? false
    let suppressAfternoonUntilNoon =
      isTodayPage && isMorningHour(Date()) && afternoon.isEmpty && !ipAfternoon
    let showAfternoon = (!afternoon.isEmpty || ipAfternoon) && !suppressAfternoonUntilNoon

    var out: [DayListSectionKind] = [.dashboard]
    if showAfternoon { out.append(.afternoonLogs) }
    if showMorning { out.append(.morningLogs) }
    return out
  }

  private func shouldShowDayLogHeader(forPageIndex pageIndex: Int) -> Bool {
    !logs(forPageIndex: pageIndex).isEmpty
      || showsInProgressFeedRow(for: pageDates[pageIndex])
  }

  private func emptyStateSubtitle(for day: Date?, pageIndex: Int) -> String {
    guard let day else {
      return pageIndex == 0
        ? "Nothing logged before the first day in your history."
        : "Nothing logged after today."
    }
    let cal = Calendar.current
    let dayPhrase: String
    if cal.isDateInToday(day) {
      dayPhrase = "today"
    } else if cal.isDateInYesterday(day) {
      dayPhrase = "yesterday"
    } else {
      let f = DateFormatter()
      f.dateFormat = "EEEE, MMM d"
      dayPhrase = f.string(from: day)
    }
    return "Nothing logged for \(dayPhrase). Tap Start feeding or Log to get started."
  }

  // MARK: - Actions

  private func logTapped() {
    let sheet = UIAlertController(title: nil, message: nil, preferredStyle: .actionSheet)
    sheet.addAction(
      UIAlertAction(title: "Log feeding", style: .default) { [weak self] _ in
        self?.presentFeeding(startingSide: nil)
      })
    sheet.addAction(
      UIAlertAction(title: "Quick add feeding…", style: .default) { [weak self] _ in
        self?.presentQuickAddFeeding()
      })
    sheet.addAction(
      UIAlertAction(title: "Log diaper", style: .default) { [weak self] _ in
        self?.presentDiaper()
      })
    sheet.addAction(
      UIAlertAction(title: "Log bath", style: .default) { [weak self] _ in
        self?.presentBath()
      })
    sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
    if let pop = sheet.popoverPresentationController {
      pop.sourceView = logButton
      pop.sourceRect = logButton.bounds
    }
    present(sheet, animated: true)
  }

  @objc private func settingsTapped() {
    let nav = UINavigationController(rootViewController: SettingsViewController())
    nav.modalPresentationStyle = .pageSheet
    if let sheet = nav.sheetPresentationController {
      sheet.detents = [.medium(), .large()]
    }
    present(nav, animated: true)
  }

  private func refreshBottomBar() {
    let state = LiveActivityManager.shared.activeSessionContentStateIfActive()
    let isFeeding = state != nil
    let primaryView: UIView = isFeeding ? activeFeedingBanner : startFeedingButton

    if actionView.arrangedSubviews.first === primaryView {
      if isFeeding, let state {
        activeFeedingBanner.configure(with: state)
      }
      return
    }

    activeFeedingBanner.stopUpdates()
    logButtonWidthConstraint?.isActive = false
    actionView.arrangedSubviews.forEach { $0.removeFromSuperview() }
    actionView.addArrangedSubview(primaryView)
    actionView.addArrangedSubview(logButton)

    logButtonWidthConstraint = logButton.widthAnchor.constraint(
      equalTo: actionView.widthAnchor, multiplier: 1.0 / 4.0, constant: -10 * 2.0 / 4.0)
    logButtonWidthConstraint?.isActive = true

    if let state {
      activeFeedingBanner.configure(with: state)
    }
  }

  private func presentQuickAddFeeding() {
    if LiveActivityManager.shared.activeSessionContentStateIfActive() != nil {
      let alert = UIAlertController(
        title: "Feeding in progress",
        message:
          "End or continue your current feeding before adding a past session.",
        preferredStyle: .alert)
      alert.addAction(UIAlertAction(title: "OK", style: .default))
      present(alert, animated: true)
      return
    }
    let vc = QuickAddPastFeedingViewController()
    vc.onSave = { [weak self] side, duration in
      guard let self else { return }
      let end = Date()
      let start = end.addingTimeInterval(-duration)
      let left: TimeInterval = side == .left ? duration : 0
      let right: TimeInterval = side == .right ? duration : 0
      let detail = FeedingDetail(
        startTime: start,
        endTime: end,
        leftBreastDuration: left,
        rightBreastDuration: right,
        startingSide: side,
        currentSide: side
      )
      let log = BabyLog(
        type: .feeding,
        startDate: start,
        endDate: end,
        notes: nil,
        feedingDetail: detail,
        diaperDetail: nil
      )
      self.logStore.add(log)
      Task { @MainActor in
        await LiveActivityManager.shared.refreshIdleIfNeeded()
      }
    }
    let nav = UINavigationController(rootViewController: vc)
    nav.modalPresentationStyle = .pageSheet
    if let sheet = nav.sheetPresentationController {
      sheet.detents = [.medium()]
      sheet.prefersGrabberVisible = true
    }
    present(nav, animated: true)
  }

  private func presentFeeding(startingSide: BreastSide?) {
    let vc: FeedingDetailViewController
    if let activeState = LiveActivityManager.shared.activeSessionContentStateIfActive() {
      vc = FeedingDetailViewController(restoredFrom: activeState)
    } else {
      vc = FeedingDetailViewController(initialSide: startingSide)
    }
    vc.delegate = self
    let nav = UINavigationController(rootViewController: vc)
    nav.modalPresentationStyle = .pageSheet
    if let sheet = nav.sheetPresentationController {
      sheet.detents = [.medium()]
      sheet.prefersGrabberVisible = true
      sheet.prefersEdgeAttachedInCompactHeight = true
    }
    present(nav, animated: true)
  }

  private var feedingDeepLinkPresentationInFlight = false

  /// Called when the user opens the app from the active-feeding Live Activity / lock screen tap (`feedbag://active-feeding`).
  func presentActiveFeedingFromLiveActivityDeepLink() {
    Task { @MainActor in
      guard !self.feedingDeepLinkPresentationInFlight else { return }
      self.feedingDeepLinkPresentationInFlight = true
      defer { self.feedingDeepLinkPresentationInFlight = false }
      await LiveActivityManager.shared.refreshIdleIfNeeded()
      if let presented = self.presentedViewController as? UINavigationController,
         presented.viewControllers.first is FeedingDetailViewController {
        return
      }
      guard LiveActivityManager.shared.activeSessionContentStateIfActive() != nil else { return }
      guard self.presentedViewController == nil else { return }
      self.presentFeeding(startingSide: nil)
    }
  }

  private func presentDiaper() {
    let vc = DiaperLogViewController()
    let nav = UINavigationController(rootViewController: vc)
    nav.modalPresentationStyle = .pageSheet
    if let sheet = nav.sheetPresentationController {
      sheet.detents = [.medium(), .large()]
    }
    present(nav, animated: true)
  }

  private func presentBath() {
    let vc = BathLogViewController()
    let nav = UINavigationController(rootViewController: vc)
    nav.modalPresentationStyle = .pageSheet
    if let sheet = nav.sheetPresentationController {
      sheet.detents = [.medium(), .large()]
    }
    present(nav, animated: true)
  }

  private func openDetail(for log: BabyLog) {
    let detail = LogDetailViewController(log: log) { [weak self] updated in
      self?.logStore.update(updated)
    } onDelete: { [weak self] in
      self?.logStore.delete(id: log.id)
    }
    let nav = UINavigationController(rootViewController: detail)
    nav.modalPresentationStyle = .pageSheet
    present(nav, animated: true)
  }

  private func presentDayJumpSheet() {
    let cal = Calendar.current
    let range = logStore.calendarDateRange()
    let earliest = cal.startOfDay(for: range.start)
    let latest = cal.startOfDay(for: Date())
    let content = DayJumpSheetViewController(
      initialDate: selectedDate,
      minimumDate: earliest,
      maximumDate: latest,
      loggedDayStarts: Self.dayStartsWithAtLeastOneLog(in: logStore)
    )
    content.onDone = { [weak self] picked in
      self?.applyPickedNavigatorDay(picked)
    }
    let nav = UINavigationController(rootViewController: content)
    nav.modalPresentationStyle = .pageSheet
    if let sheet = nav.sheetPresentationController {
      sheet.detents = [.medium()]
      sheet.prefersGrabberVisible = true
      sheet.prefersEdgeAttachedInCompactHeight = true
    }
    present(nav, animated: true)
    AppHaptics.superLight()
  }

  private func applyPickedNavigatorDay(_ date: Date) {
    let cal = Calendar.current
    let newDay = cal.startOfDay(for: date)
    let oldDay = cal.startOfDay(for: selectedDate)
    if let days = cal.dateComponents([.day], from: oldDay, to: newDay).day, days != 0 {
      pendingDayStepDelta = abs(days) == 1 ? (days > 0 ? 1 : -1) : nil
    } else {
      pendingDayStepDelta = nil
    }
    selectedDate = newDay
  }

  /// Calendar day starts (normalized) where there is at least one persisted log.
  private static func dayStartsWithAtLeastOneLog(in store: LogStore) -> Set<Date> {
    let cal = Calendar.current
    var counts: [Date: Int] = [:]
    for log in store.allLogs() {
      let d = cal.startOfDay(for: log.startDate)
      counts[d, default: 0] += 1
    }
    return Set(counts.filter { $0.value > 0 }.map(\.key))
  }
}

// MARK: - Scrolling hero gradient (subview in `UICollectionView` content coords)

private final class ScrollingHeroBackdropView: UIView {

  private static let heroGradientHeight: CGFloat = 380

  private let gradient = SubtleGreenGradientBackgroundView()
  private let lowerFill: UIView = {
    let v = UIView()
    v.isUserInteractionEnabled = false
    return v
  }()

  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = .clear
    isUserInteractionEnabled = false
    addSubview(lowerFill)
    addSubview(gradient)
    refreshLowerFillColor()
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    let w = bounds.width
    let h = bounds.height
    let heroH = min(Self.heroGradientHeight, h)
    gradient.frame = CGRect(x: 0, y: 0, width: w, height: heroH)
    lowerFill.frame = CGRect(x: 0, y: heroH, width: w, height: max(0, h - heroH))
  }

  override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
    super.traitCollectionDidChange(previousTraitCollection)
    if traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection) {
      refreshLowerFillColor()
    }
  }

  private func refreshLowerFillColor() {
    lowerFill.backgroundColor = UIColor.systemGroupedBackground.resolvedColor(with: traitCollection)
  }

  func refreshHeroGradient() {
    gradient.redrawFromSettings()
  }
}

private final class SubtleGreenGradientBackgroundView: UIView {

  override class var layerClass: AnyClass { CAGradientLayer.self }

  private var gradientLayer: CAGradientLayer {
    layer as! CAGradientLayer
  }

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    gradientLayer.startPoint = CGPoint(x: 0.5, y: 0)
    gradientLayer.endPoint = CGPoint(x: 0.5, y: 1)
    refreshGradient()
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  private func refreshGradient() {
    let tc = traitCollection
    let base = UIColor.systemGroupedBackground.resolvedColor(with: tc)
    let palette = UserSettings.accentColor
    let accent = palette.gradientAccentResolved(with: tc)

    if tc.userInterfaceStyle == .dark {
      let top = palette.gradientDarkTopResolved(with: tc)
      gradientLayer.colors = [top.cgColor, accent.cgColor, base.cgColor]
      gradientLayer.locations = [0, 0.4, 1]
    } else {
      gradientLayer.colors = [base.cgColor, accent.cgColor, base.cgColor]
      gradientLayer.locations = [0, 0.38, 1]
    }
  }

  func redrawFromSettings() {
    refreshGradient()
  }

  override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
    super.traitCollectionDidChange(previousTraitCollection)
    if traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection) {
      refreshGradient()
    }
  }
}

private final class DayJumpSheetViewController: UIViewController, UICalendarViewDelegate,
  UICalendarSelectionSingleDateDelegate
{

  private let calendarView = UICalendarView()

  private let initialDate: Date
  private let minimumDate: Date
  private let maximumDate: Date
  /// `Calendar.current.startOfDay` for days with at least one log (decoration dot).
  private let loggedDayStarts: Set<Date>

  /// Avoids treating initial calendar layout as a user selection.
  private var acceptsPickerCommits = false

  var onDone: ((Date) -> Void)?

  init(
    initialDate: Date, minimumDate: Date, maximumDate: Date, loggedDayStarts: Set<Date>
  ) {
    self.initialDate = initialDate
    self.minimumDate = minimumDate
    self.maximumDate = maximumDate
    self.loggedDayStarts = loggedDayStarts
    super.init(nibName: nil, bundle: nil)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .systemBackground
    navigationItem.title = "Select Date"

    navigationItem.rightBarButtonItem = UIBarButtonItem(
      systemItem: .cancel,
      primaryAction: UIAction { [weak self] _ in
        self?.dismiss(animated: true)
      }
    )

    let cal = Calendar.current
    calendarView.calendar = cal
    calendarView.locale = Locale.current
    calendarView.delegate = self
    calendarView.fontDesign = .rounded
    calendarView.tintColor = view.tintColor

    let minD = cal.startOfDay(for: minimumDate)
    let maxD = cal.startOfDay(for: maximumDate)
    if let endExclusive = cal.date(byAdding: .day, value: 1, to: maxD) {
      calendarView.availableDateRange = DateInterval(start: minD, end: endExclusive)
    }

    let selection = UICalendarSelectionSingleDate(delegate: self)
    calendarView.selectionBehavior = selection

    let raw = cal.startOfDay(for: initialDate)
    let clamped = min(max(raw, minD), maxD)
    selection.selectedDate = cal.dateComponents([.year, .month, .day], from: clamped)

    calendarView.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(calendarView)
    NSLayoutConstraint.activate([
      calendarView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
      calendarView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
      calendarView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
    ])
  }

  func calendarView(
    _ calendarView: UICalendarView, decorationFor dateComponents: DateComponents
  ) -> UICalendarView.Decoration? {
    let cal = calendarView.calendar ?? .current
    guard let date = cal.date(from: dateComponents) else { return nil }
    let dayStart = cal.startOfDay(for: date)
    guard loggedDayStarts.contains(dayStart) else { return nil }
    return .default(color: calendarView.tintColor, size: .small)
  }

  func dateSelection(
    _ selection: UICalendarSelectionSingleDate, didSelectDate dateComponents: DateComponents?
  ) {
    let cal = calendarView.calendar ?? .current
    guard acceptsPickerCommits, let dateComponents,
      let date = cal.date(from: dateComponents)
    else { return }
    onDone?(date)
    dismiss(animated: true)
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    DispatchQueue.main.async { [weak self] in
      self?.acceptsPickerCommits = true
    }
  }
}

// MARK: - FeedingDetailViewControllerDelegate

extension MainViewController: FeedingDetailViewControllerDelegate {
  func feedingDetailDidStartSession(_ controller: FeedingDetailViewController) {
    reloadList()
    refreshBottomBar()
  }

  func feedingDetailDidEndSession(_ controller: FeedingDetailViewController) {
    reloadList()
    refreshBottomBar()
  }
}

// MARK: - UICollectionViewDataSource

extension MainViewController: UICollectionViewDataSource {
  func numberOfSections(in collectionView: UICollectionView) -> Int {
    dayListSections(forPageIndex: collectionView.tag).count
  }

  func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int)
    -> Int
  {
    let pageIndex = collectionView.tag
    let pageLogs = logs(forPageIndex: pageIndex)
    let inProgress = showsInProgressFeedRow(for: pageDates[pageIndex])
    let kinds = dayListSections(forPageIndex: pageIndex)
    guard section < kinds.count else { return 0 }
    switch kinds[section] {
    case .empty:
      return 1
    case .dashboard:
      return 1
    case .morningLogs:
      let morning = logsInMorning(pageLogs)
      let ip =
        inProgress && inProgressSessionIsMorning(forPageIndex: pageIndex)
      return morning.count + (ip ? 1 : 0)
    case .afternoonLogs:
      let afternoon = logsInAfternoon(pageLogs)
      let ip =
        inProgress && !inProgressSessionIsMorning(forPageIndex: pageIndex)
      return afternoon.count + (ip ? 1 : 0)
    }
  }

  func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath)
    -> UICollectionViewCell
  {
    let pageIndex = collectionView.tag
    let pageLogs = logs(forPageIndex: pageIndex)
    let inProgress = showsInProgressFeedRow(for: pageDates[pageIndex])
    let kinds = dayListSections(forPageIndex: pageIndex)
    guard indexPath.section < kinds.count else {
      assertionFailure("Unexpected section")
      return collectionView.dequeueReusableCell(withReuseIdentifier: LogCell.reuseId, for: indexPath)
        as! LogCell
    }

    switch kinds[indexPath.section] {
    case .empty:
      let cell =
        collectionView.dequeueReusableCell(
          withReuseIdentifier: EmptyStateCell.reuseId, for: indexPath) as! EmptyStateCell
      cell.configure(
        icon: UIImage(systemName: "tray"),
        title: "No logs yet",
        subtitle: emptyStateSubtitle(for: pageDates[pageIndex], pageIndex: pageIndex)
      )
      return cell

    case .dashboard:
      let cell =
        collectionView.dequeueReusableCell(
          withReuseIdentifier: DaySummaryCell.reuseId, for: indexPath) as! DaySummaryCell
      cell.configure(summary: DayLogSummary.make(from: pageLogs))
      return cell

    case .morningLogs:
      let morning = logsInMorning(pageLogs)
      let ip =
        inProgress && inProgressSessionIsMorning(forPageIndex: pageIndex)
      return logCell(
        collectionView: collectionView,
        indexPath: indexPath,
        bucket: morning,
        inProgressFirst: ip
      )

    case .afternoonLogs:
      let afternoon = logsInAfternoon(pageLogs)
      let ip =
        inProgress && !inProgressSessionIsMorning(forPageIndex: pageIndex)
      return logCell(
        collectionView: collectionView,
        indexPath: indexPath,
        bucket: afternoon,
        inProgressFirst: ip
      )
    }
  }

  private func logCell(
    collectionView: UICollectionView,
    indexPath: IndexPath,
    bucket: [BabyLog],
    inProgressFirst: Bool
  ) -> UICollectionViewCell {
    let cell =
      collectionView.dequeueReusableCell(withReuseIdentifier: LogCell.reuseId, for: indexPath)
      as! LogCell
    if inProgressFirst, indexPath.item == 0,
      let state = LiveActivityManager.shared.activeSessionContentStateIfActive()
    {
      cell.configureInProgressFeed(
        sessionStart: state.feedingStartTime, currentSide: state.currentSide,
        startingSide: state.startingSide)
      return cell
    }
    let logIndex = indexPath.item - (inProgressFirst ? 1 : 0)
    cell.configure(log: bucket[logIndex], showNotePreview: true)
    return cell
  }

  func collectionView(
    _ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
    at indexPath: IndexPath
  ) -> UICollectionReusableView {
    let pageIndex = collectionView.tag
    let pageLogs = logs(forPageIndex: pageIndex)
    let inProgress = showsInProgressFeedRow(for: pageDates[pageIndex])
    let day = pageDates[pageIndex] ?? selectedDate
    let kinds = dayListSections(forPageIndex: pageIndex)
    guard indexPath.section < kinds.count else {
      assertionFailure("Unexpected section")
      return collectionView.dequeueReusableSupplementaryView(
        ofKind: kind,
        withReuseIdentifier: DaySectionHeaderView.reuseId,
        for: indexPath
      ) as! DaySectionHeaderView
    }

    let header =
      collectionView.dequeueReusableSupplementaryView(
        ofKind: kind,
        withReuseIdentifier: DaySectionHeaderView.reuseId,
        for: indexPath
      ) as! DaySectionHeaderView

    switch kinds[indexPath.section] {
    case .empty:
      header.configure(title: "", count: nil)
    case .dashboard:
      header.configure(
        title: sectionTitle(for: day),
        count: pageLogs.count + (inProgress ? 1 : 0)
      )
    case .morningLogs:
      let morning = logsInMorning(pageLogs)
      let ip =
        inProgress && inProgressSessionIsMorning(forPageIndex: pageIndex)
      let n = morning.count + (ip ? 1 : 0)
      header.configure(title: "Morning", count: n)
    case .afternoonLogs:
      let afternoon = logsInAfternoon(pageLogs)
      let ip =
        inProgress && !inProgressSessionIsMorning(forPageIndex: pageIndex)
      let n = afternoon.count + (ip ? 1 : 0)
      header.configure(title: "Afternoon & evening", count: n)
    }
    return header
  }
}

// MARK: - UICollectionViewDelegate

extension MainViewController: UICollectionViewDelegate {
  func scrollViewDidScroll(_ scrollView: UIScrollView) {
    guard let cv = scrollView as? UICollectionView else { return }
    updateHeroBackdropLayout(for: cv)
  }

  func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
    collectionView.deselectItem(at: indexPath, animated: true)
    let pageIndex = collectionView.tag
    let pageLogs = logs(forPageIndex: pageIndex)
    let inProgress = showsInProgressFeedRow(for: pageDates[pageIndex])
    let kinds = dayListSections(forPageIndex: pageIndex)
    guard indexPath.section < kinds.count else { return }

    switch kinds[indexPath.section] {
    case .empty:
      return
    case .dashboard:
      guard let day = pageDates[pageIndex] else { return }
      let vc = DashboardViewController(day: day)
      navigationController?.pushViewController(vc, animated: true)
      AppHaptics.light()
    case .morningLogs:
      let morning = logsInMorning(pageLogs)
      let ip =
        inProgress && inProgressSessionIsMorning(forPageIndex: pageIndex)
      guard !morning.isEmpty || ip else { return }
      if ip, indexPath.item == 0 {
        presentFeeding(startingSide: nil)
        AppHaptics.light()
        return
      }
      let logIndex = indexPath.item - (ip ? 1 : 0)
      openDetail(for: morning[logIndex])
      AppHaptics.light()
    case .afternoonLogs:
      let afternoon = logsInAfternoon(pageLogs)
      let ip =
        inProgress && !inProgressSessionIsMorning(forPageIndex: pageIndex)
      guard !afternoon.isEmpty || ip else { return }
      if ip, indexPath.item == 0 {
        presentFeeding(startingSide: nil)
        AppHaptics.light()
        return
      }
      let logIndex = indexPath.item - (ip ? 1 : 0)
      openDetail(for: afternoon[logIndex])
      AppHaptics.light()
    }
  }
}

// MARK: - Inline Cells

private final class EmptyStateCell: UICollectionViewCell {
  static let reuseId = "EmptyStateCell"

  private let iconImageView: UIImageView = {
    let iv = UIImageView()
    iv.translatesAutoresizingMaskIntoConstraints = false
    iv.contentMode = .scaleAspectFit
    iv.tintColor = .secondaryLabel
    return iv
  }()

  private let titleLabel: UILabel = {
    let l = UILabel()
    l.translatesAutoresizingMaskIntoConstraints = false
    l.font = .h3
    l.textColor = .label
    l.textAlignment = .center
    l.numberOfLines = 0
    return l
  }()

  private let subtitleLabel: UILabel = {
    let l = UILabel()
    l.translatesAutoresizingMaskIntoConstraints = false
    l.font = .bodyM
    l.textColor = .secondaryLabel
    l.textAlignment = .center
    l.numberOfLines = 0
    return l
  }()

  private lazy var stack: UIStackView = {
    let s = UIStackView(arrangedSubviews: [iconImageView, titleLabel, subtitleLabel])
    s.translatesAutoresizingMaskIntoConstraints = false
    s.axis = .vertical
    s.alignment = .center
    s.spacing = 8
    s.setCustomSpacing(16, after: iconImageView)
    return s
  }()

  override init(frame: CGRect) {
    super.init(frame: frame)
    contentView.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 48),
      stack.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -48),
      stack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 24),
      stack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -24),
      iconImageView.heightAnchor.constraint(equalToConstant: 48),
      iconImageView.widthAnchor.constraint(equalToConstant: 48),
    ])
  }

  required init?(coder: NSCoder) { fatalError() }

  func configure(icon: UIImage?, title: String, subtitle: String) {
    iconImageView.image = icon?.withConfiguration(
      UIImage.SymbolConfiguration(pointSize: 36, weight: .regular)
    )
    titleLabel.text = title
    subtitleLabel.text = subtitle
  }
}
