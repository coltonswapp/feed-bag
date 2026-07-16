//
//  MainViewController.swift
//  feed-bag
//

import UIKit

final class MainViewController: UIViewController {
  private let logStore = LogStore.shared
  private let dayNavigatorView = DayNavigatorPaletteView()

  private let dayPageViewController = UIPageViewController(
    transitionStyle: .scroll,
    navigationOrientation: .horizontal
  )

  private var isDayPageTurnAnimating = false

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

  /// When set, `selectedDate` is applied after an arrow-driven page turn completes.
  private var pendingSelectedDateAfterPageTurn: Date?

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
      guard let self, self.stepDay(by: delta) else { return }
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
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(feedingPreferencesDidChangeNotification),
      name: .feedBagFeedingPreferencesDidChange,
      object: nil
    )
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(logListStyleDidChangeNotification),
      name: .logListStyleDidChange,
      object: nil
    )

    reloadList()
  }

  deinit {
    NotificationCenter.default.removeObserver(self, name: .logsDidChange, object: nil)
    NotificationCenter.default.removeObserver(
      self, name: UIApplication.didBecomeActiveNotification, object: nil)
    NotificationCenter.default.removeObserver(self, name: .appAccentColorDidChange, object: nil)
    NotificationCenter.default.removeObserver(
      self, name: .feedBagFeedingPreferencesDidChange, object: nil)
    NotificationCenter.default.removeObserver(self, name: .logListStyleDidChange, object: nil)
  }

  @objc private func logListStyleDidChangeNotification() {
    guard let page = currentDayPage else { return }
    page.collectionView.setCollectionViewLayout(createLayout(for: page.day), animated: true)
    page.collectionView.reloadData()
  }

  @objc private func feedingPreferencesDidChangeNotification() {
    reloadAllPages()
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
    currentDayPage?.heroBackdrop.refreshHeroGradient()
    currentDayPage?.collectionView.reloadData()
  }

  // MARK: - Layout

  private func createLayout(for day: Date) -> UICollectionViewCompositionalLayout {
    UICollectionViewCompositionalLayout { [weak self] sectionIndex, layoutEnvironment in
      guard let self else { return nil }
      let kinds = self.dayListSections(for: day)
      guard sectionIndex < kinds.count else { return nil }
      switch kinds[sectionIndex] {
      case .empty:
        let section = Self.makeEstimatedSection(
          estimatedHeight: 56, insets: .init(top: 8, leading: Self.logSectionHorizontalInset, bottom: 12, trailing: Self.logSectionHorizontalInset))
        section.interGroupSpacing = 8
        return section

      case .dashboard:
        let section = Self.makeEstimatedSection(
          estimatedHeight: 104,
          insets: .init(top: 8, leading: Self.logSectionHorizontalInset, bottom: 4, trailing: Self.logSectionHorizontalInset))
        section.interGroupSpacing = 8
        if self.shouldShowDayLogHeader(for: day) {
          let header = NSCollectionLayoutBoundarySupplementaryItem(
            layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(36)),
            elementKind: UICollectionView.elementKindSectionHeader,
            alignment: .top
          )
          section.boundarySupplementaryItems = [header]
        }
        return section

      case .morningLogs, .afternoonLogs:
        let bottomInset: CGFloat = kinds[sectionIndex] == .afternoonLogs ? 12 : 4
        switch UserSettings.logListStyle {
        case .grouped, .compact:
          var listConfiguration = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
          listConfiguration.backgroundColor = .clear
          listConfiguration.headerMode = .supplementary
          listConfiguration.showsSeparators = true
          let section = NSCollectionLayoutSection.list(
            using: listConfiguration, layoutEnvironment: layoutEnvironment)
          section.contentInsets = NSDirectionalEdgeInsets(
            top: 4,
            leading: Self.listGroupedSectionHorizontalInset,
            bottom: bottomInset,
            trailing: Self.listGroupedSectionHorizontalInset)
          let header = NSCollectionLayoutBoundarySupplementaryItem(
            layoutSize: .init(widthDimension: .fractionalWidth(1), heightDimension: .absolute(36)),
            elementKind: UICollectionView.elementKindSectionHeader,
            alignment: .top
          )
          section.boundarySupplementaryItems = [header]
          return section

        case .cards:
          let section = Self.makeFixedHeightSection(
            height: LogCell.preferredRowHeight(for: .cards),
            insets: .init(
              top: 4, leading: Self.logSectionHorizontalInset, bottom: bottomInset,
              trailing: Self.logSectionHorizontalInset))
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
  }

  /// Horizontal inset for spaced card rows and the dashboard.
  private static let logSectionHorizontalInset: CGFloat = 16

  /// Standard insetGrouped section margin (matches Settings on iPhone).
  private static let listGroupedSectionHorizontalInset: CGFloat = 20

  private static func makeFixedHeightSection(
    height: CGFloat, insets: NSDirectionalEdgeInsets
  ) -> NSCollectionLayoutSection {
    let item = NSCollectionLayoutItem(
      layoutSize: .init(
        widthDimension: .fractionalWidth(1), heightDimension: .absolute(height)))
    let group = NSCollectionLayoutGroup.vertical(
      layoutSize: .init(
        widthDimension: .fractionalWidth(1), heightDimension: .absolute(height)),
      subitems: [item])
    let section = NSCollectionLayoutSection(group: group)
    section.contentInsets = insets
    return section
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

  private var currentDayPage: DayPageViewController? {
    dayPageViewController.viewControllers?.first as? DayPageViewController
  }

  private func configureCollectionView() {
    view.addSubview(navBarBlurView)
    NSLayoutConstraint.activate([
      navBarBlurView.topAnchor.constraint(equalTo: view.topAnchor),
      navBarBlurView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      navBarBlurView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      navBarBlurView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
    ])

    addChild(dayPageViewController)
    dayPageViewController.view.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(dayPageViewController.view)
    dayPageViewController.didMove(toParent: self)
    dayPageViewController.dataSource = self
    dayPageViewController.delegate = self

    view.insertSubview(dayNavigatorView, aboveSubview: dayPageViewController.view)
    view.bringSubviewToFront(navBarBlurView)
    view.addSubview(actionView)
    view.insertSubview(actionBarBlurView, belowSubview: actionView)

    NSLayoutConstraint.activate([
      dayNavigatorView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      dayNavigatorView.topAnchor.constraint(
        equalTo: view.safeAreaLayoutGuide.topAnchor, constant: Self.dayNavigatorTopOffset),
      dayNavigatorView.heightAnchor.constraint(equalToConstant: Self.dayNavigatorHeight),

      dayPageViewController.view.topAnchor.constraint(equalTo: view.topAnchor),
      dayPageViewController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      dayPageViewController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      dayPageViewController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),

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

  private func makeDayPageViewController(for day: Date) -> DayPageViewController {
    let dayStart = Calendar.current.startOfDay(for: day)
    let page = DayPageViewController(day: dayStart, layout: createLayout(for: dayStart))
    configureDayPageCollectionView(page.collectionView)
    page.configureScrollEdgeEffects()
    return page
  }

  private func configureDayPageCollectionView(_ cv: UICollectionView) {
    cv.dataSource = self
    cv.delegate = self
    cv.register(LogCell.self, forCellWithReuseIdentifier: LogCell.reuseId)
    cv.register(DaySummaryCell.self, forCellWithReuseIdentifier: DaySummaryCell.reuseId)
    cv.register(EmptyStateCell.self, forCellWithReuseIdentifier: EmptyStateCell.reuseId)
    cv.register(
      DaySectionHeaderView.self,
      forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
      withReuseIdentifier: DaySectionHeaderView.reuseId
    )
  }

  /// Scroll edge (“liquid glass”) effects attach to each `UIScrollView`. The day pager fills the
  /// screen and would otherwise claim top/bottom effects; hide those on the pager. Day lists use
  /// a soft top edge; the **bottom** edge is hidden so the only bottom frost is `actionBarBlurView`.
  private func configureScrollEdgeEffects() {
    if let pagerScrollView = dayPageViewController.view.subviews.compactMap({ $0 as? UIScrollView }).first {
      for edge in [
        pagerScrollView.topEdgeEffect, pagerScrollView.bottomEdgeEffect,
        pagerScrollView.leftEdgeEffect, pagerScrollView.rightEdgeEffect,
      ] {
        edge.isHidden = true
      }
    }
    currentDayPage?.configureScrollEdgeEffects()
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
      FeedBagWidgetConfiguration.reloadFeedingWidgetTimelines()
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
    currentDayPage?.applyListContentInsets(top: topInset, bottom: bottomInset)
  }

  private func allowedDayRange() -> (earliest: Date, latest: Date) {
    let cal = Calendar.current
    let range = logStore.calendarDateRange()
    return (cal.startOfDay(for: range.start), cal.startOfDay(for: Date()))
  }

  private func reloadAllPages() {
    currentDayPage?.collectionView.reloadData()
    currentDayPage?.collectionView.collectionViewLayout.invalidateLayout()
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
    guard !isDayPageTurnAnimating else { return }
    let cal = Calendar.current
    let targetDay = cal.startOfDay(for: selectedDate)

    if let page = currentDayPage, page.day == targetDay {
      page.collectionView.reloadData()
      page.collectionView.collectionViewLayout.invalidateLayout()
      return
    }

    let newPage = makeDayPageViewController(for: targetDay)
    applyListContentInsetsToCurrentPage(newPage)
    dayPageViewController.setViewControllers([newPage], direction: .forward, animated: false)
  }

  /// Chevron ±1 day — uses the same animated `UIPageViewController` transition as finger swipes.
  @discardableResult
  private func stepDay(by delta: Int) -> Bool {
    guard delta != 0 else { return false }
    reconcilePageTurnState()
    guard !isDayPageTurnAnimating else { return false }
    guard let current = currentDayPage else { return false }

    let targetPage: DayPageViewController?
    let direction: UIPageViewController.NavigationDirection
    if delta > 0 {
      targetPage =
        pageViewController(dayPageViewController, viewControllerAfter: current) as? DayPageViewController
      direction = .forward
    } else {
      targetPage =
        pageViewController(dayPageViewController, viewControllerBefore: current) as? DayPageViewController
      direction = .reverse
    }
    guard let targetPage else { return false }

    applyListContentInsetsToCurrentPage(targetPage)
    targetPage.loadViewIfNeeded()

    guard dayPageViewController.view.window != nil else {
      dayPageViewController.setViewControllers([targetPage], direction: direction, animated: false)
      selectedDate = targetPage.day
      return true
    }

    let range = allowedDayRange()
    isDayPageTurnAnimating = true
    pendingSelectedDateAfterPageTurn = targetPage.day
    dayNavigatorView.setChevronsEnabled(false)
    dayNavigatorView.animateOneDayStep(
      by: delta,
      from: selectedDate,
      earliestDay: range.earliest,
      latestDay: range.latest
    )
    dayPageViewController.setViewControllers([targetPage], direction: direction, animated: true)
    return true
  }

  /// Recovers when a page turn finished visually but delegate state was not committed.
  private func reconcilePageTurnState() {
    guard isDayPageTurnAnimating else { return }
    guard let page = currentDayPage,
      let pending = pendingSelectedDateAfterPageTurn,
      page.day == pending
    else { return }
    commitPageTurn(selectedDate: pending)
  }

  private func commitPageTurn(selectedDate day: Date) {
    isDayPageTurnAnimating = false
    pendingSelectedDateAfterPageTurn = nil
    dayNavigatorView.setChevronsEnabled(true)
    guard day != selectedDate else { return }
    dayNavigatorView.noteDayChangedByUserSwipe()
    selectedDate = day
  }

  private func abortPageTurn() {
    isDayPageTurnAnimating = false
    pendingSelectedDateAfterPageTurn = nil
    dayNavigatorView.setChevronsEnabled(true)
    let range = allowedDayRange()
    dayNavigatorView.resync(
      selectedDate: selectedDate,
      earliestDay: range.earliest,
      latestDay: range.latest
    )
  }

  private func applyListContentInsetsToCurrentPage(_ page: DayPageViewController) {
    let topInset =
      view.safeAreaInsets.top + Self.dayNavigatorTopOffset + Self.dayNavigatorHeight
      + Self.dayNavigatorListGap
    let bottomInset =
      Self.buttonHeight + Self.buttonBottomPadding + view.safeAreaInsets.bottom
      + Self.collectionViewBottomInsetExtra
    page.applyListContentInsets(top: topInset, bottom: bottomInset)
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

  private func dayPageViewController(containing collectionView: UICollectionView) -> DayPageViewController? {
    var responder: UIResponder? = collectionView
    while let current = responder {
      if let page = current as? DayPageViewController { return page }
      responder = current.next
    }
    return nil
  }

  private func day(for collectionView: UICollectionView) -> Date {
    dayPageViewController(containing: collectionView)?.day ?? selectedDate
  }

  private func logs(for day: Date) -> [BabyLog] {
    logStore.logs(for: day)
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

  private func inProgressSessionIsMorning() -> Bool {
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
  private func dayListSections(for day: Date) -> [DayListSectionKind] {
    let pageLogs = logs(for: day)
    let inProgress = showsInProgressFeedRow(for: day)
    if pageLogs.isEmpty, !inProgress { return [.empty] }

    let morning = logsInMorning(pageLogs)
    let afternoon = logsInAfternoon(pageLogs)
    let ipMorning = inProgress && inProgressSessionIsMorning()
    let ipAfternoon = inProgress && !inProgressSessionIsMorning()

    let showMorning = !morning.isEmpty || ipMorning
    let isTodayPage = Calendar.current.isDateInToday(day)
    let suppressAfternoonUntilNoon =
      isTodayPage && isMorningHour(Date()) && afternoon.isEmpty && !ipAfternoon
    let showAfternoon = (!afternoon.isEmpty || ipAfternoon) && !suppressAfternoonUntilNoon

    var out: [DayListSectionKind] = [.dashboard]
    if showAfternoon { out.append(.afternoonLogs) }
    if showMorning { out.append(.morningLogs) }
    return out
  }

  private func shouldShowDayLogHeader(for day: Date) -> Bool {
    !logs(for: day).isEmpty || showsInProgressFeedRow(for: day)
  }

  private func emptyStateSubtitle(for day: Date) -> String {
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
      UIAlertAction(title: "Quick add bottle…", style: .default) { [weak self] _ in
        self?.presentQuickAddBottle()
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

  private func presentQuickAddBottle() {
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
    let bottle = BottleFeedingEntryViewController()
    bottle.onSave = { [weak self] log in
      guard let self else { return }
      self.logStore.add(log)
      Task { @MainActor in
        await LiveActivityManager.shared.refreshIdleIfNeeded()
      }
      self.dismiss(animated: true)
    }
    let nav = UINavigationController(rootViewController: bottle)
    nav.modalPresentationStyle = .pageSheet
    if let sheet = nav.sheetPresentationController {
      sheet.detents = [.medium(), .large()]
      sheet.prefersGrabberVisible = true
    }
    present(nav, animated: true)
  }

  private func presentFeeding(startingSide: BreastSide?) {
    let activeState = LiveActivityManager.shared.activeSessionContentStateIfActive()
    let breastVC: FeedingDetailViewController
    if let activeState {
      breastVC = FeedingDetailViewController(restoredFrom: activeState)
    } else {
      breastVC = FeedingDetailViewController(initialSide: startingSide)
    }
    let bottleVC = BottleFeedingEntryViewController()
    bottleVC.onSave = { [weak self] log in
      guard let self else { return }
      self.logStore.add(log)
      Task { @MainActor in
        await LiveActivityManager.shared.refreshIdleIfNeeded()
      }
      self.dismiss(animated: true)
    }
    let shell = FeedingEntryContainerViewController(
      breast: breastVC,
      bottle: bottleVC,
      preferBreastPageFirst: activeState != nil)
    shell.breastDelegate = self

    let nav = UINavigationController(rootViewController: shell)
    nav.modalPresentationStyle = .pageSheet
    if let sheet = nav.sheetPresentationController {
      sheet.detents = [.medium(), .large()]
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
        presented.viewControllers.first is FeedingEntryContainerViewController
      {
        return
      }
      guard LiveActivityManager.shared.activeSessionContentStateIfActive() != nil else { return }
      guard self.presentedViewController == nil else { return }
      self.presentFeeding(startingSide: nil)
    }
  }

  /// Called when the user taps the home widget "B" quick-add button (`feedbag://add-bottle`).
  func presentAddBottleFromWidgetDeepLink() {
    Task { @MainActor in
      // Don't stomp an in-progress feeding flow already on screen.
      if let presented = self.presentedViewController as? UINavigationController,
        presented.viewControllers.first is BottleFeedingEntryViewController
          || presented.viewControllers.first is FeedingEntryContainerViewController
      {
        return
      }
      if self.presentedViewController != nil {
        self.dismiss(animated: false)
      }
      self.presentQuickAddBottle()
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
      sheet.detents = [.medium(), .large()]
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
    if let days = cal.dateComponents([.day], from: oldDay, to: newDay).day, abs(days) == 1 {
      stepDay(by: days > 0 ? 1 : -1)
      return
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

final class ScrollingHeroBackdropView: UIView {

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
    registerForTraitChanges([UITraitUserInterfaceStyle.self]) {
      (traitEnvironment: ScrollingHeroBackdropView, previousTraitCollection: UITraitCollection) in
      if traitEnvironment.traitCollection.hasDifferentColorAppearance(
        comparedTo: previousTraitCollection)
      {
        traitEnvironment.refreshLowerFillColor()
      }
    }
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
    registerForTraitChanges([UITraitUserInterfaceStyle.self]) {
      (
        traitEnvironment: SubtleGreenGradientBackgroundView,
        previousTraitCollection: UITraitCollection
      ) in
      if traitEnvironment.traitCollection.hasDifferentColorAppearance(
        comparedTo: previousTraitCollection)
      {
        traitEnvironment.refreshGradient()
      }
    }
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
    let cal = calendarView.calendar
    guard let date = cal.date(from: dateComponents) else { return nil }
    let dayStart = cal.startOfDay(for: date)
    guard loggedDayStarts.contains(dayStart) else { return nil }
    return .default(color: calendarView.tintColor, size: .small)
  }

  func dateSelection(
    _ selection: UICalendarSelectionSingleDate, didSelectDate dateComponents: DateComponents?
  ) {
    let cal = calendarView.calendar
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
    dayListSections(for: day(for: collectionView)).count
  }

  func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int)
    -> Int
  {
    let pageDay = day(for: collectionView)
    let pageLogs = logs(for: pageDay)
    let inProgress = showsInProgressFeedRow(for: pageDay)
    let kinds = dayListSections(for: pageDay)
    guard section < kinds.count else { return 0 }
    switch kinds[section] {
    case .empty:
      return 1
    case .dashboard:
      return 1
    case .morningLogs:
      let morning = logsInMorning(pageLogs)
      let ip = inProgress && inProgressSessionIsMorning()
      return morning.count + (ip ? 1 : 0)
    case .afternoonLogs:
      let afternoon = logsInAfternoon(pageLogs)
      let ip = inProgress && !inProgressSessionIsMorning()
      return afternoon.count + (ip ? 1 : 0)
    }
  }

  func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath)
    -> UICollectionViewCell
  {
    let pageDay = day(for: collectionView)
    let pageLogs = logs(for: pageDay)
    let inProgress = showsInProgressFeedRow(for: pageDay)
    let kinds = dayListSections(for: pageDay)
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
        subtitle: emptyStateSubtitle(for: pageDay)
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
      let ip = inProgress && inProgressSessionIsMorning()
      return logCell(
        collectionView: collectionView,
        indexPath: indexPath,
        bucket: morning,
        inProgressFirst: ip
      )

    case .afternoonLogs:
      let afternoon = logsInAfternoon(pageLogs)
      let ip = inProgress && !inProgressSessionIsMorning()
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
        startingSide: state.startingSide, style: UserSettings.logListStyle)
      return cell
    }
    let logIndex = indexPath.item - (inProgressFirst ? 1 : 0)
    cell.configure(
      log: bucket[logIndex],
      showNotePreview: UserSettings.logListStyle != .compact,
      style: UserSettings.logListStyle)
    return cell
  }

  func collectionView(
    _ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
    at indexPath: IndexPath
  ) -> UICollectionReusableView {
    let pageDay = day(for: collectionView)
    let pageLogs = logs(for: pageDay)
    let inProgress = showsInProgressFeedRow(for: pageDay)
    let kinds = dayListSections(for: pageDay)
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
        title: sectionTitle(for: pageDay),
        count: pageLogs.count + (inProgress ? 1 : 0)
      )
    case .morningLogs:
      let morning = logsInMorning(pageLogs)
      let ip = inProgress && inProgressSessionIsMorning()
      let n = morning.count + (ip ? 1 : 0)
      header.configure(title: "Morning", count: n)
    case .afternoonLogs:
      let afternoon = logsInAfternoon(pageLogs)
      let ip = inProgress && !inProgressSessionIsMorning()
      let n = afternoon.count + (ip ? 1 : 0)
      header.configure(title: "Afternoon & evening", count: n)
    }
    return header
  }
}

// MARK: - UICollectionViewDelegate

extension MainViewController: UICollectionViewDelegate {
  func scrollViewDidScroll(_ scrollView: UIScrollView) {
    guard let cv = scrollView as? UICollectionView,
      let page = dayPageViewController(containing: cv)
    else { return }
    page.updateHeroBackdropLayout()
  }

  func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
    collectionView.deselectItem(at: indexPath, animated: true)
    let pageDay = day(for: collectionView)
    let pageLogs = logs(for: pageDay)
    let inProgress = showsInProgressFeedRow(for: pageDay)
    let kinds = dayListSections(for: pageDay)
    guard indexPath.section < kinds.count else { return }

    switch kinds[indexPath.section] {
    case .empty:
      return
    case .dashboard:
      let vc = DashboardViewController(day: pageDay)
      let nav = UINavigationController(rootViewController: vc)
      nav.modalPresentationStyle = .pageSheet
      present(nav, animated: true)
      AppHaptics.light()
    case .morningLogs:
      let morning = logsInMorning(pageLogs)
      let ip = inProgress && inProgressSessionIsMorning()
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
      let ip = inProgress && !inProgressSessionIsMorning()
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

// MARK: - UIPageViewControllerDataSource / Delegate

extension MainViewController: UIPageViewControllerDataSource, UIPageViewControllerDelegate {
  func pageViewController(
    _ pageViewController: UIPageViewController,
    viewControllerBefore viewController: UIViewController
  ) -> UIViewController? {
    guard let page = viewController as? DayPageViewController else { return nil }
    let cal = Calendar.current
    guard let raw = cal.date(byAdding: .day, value: -1, to: page.day) else { return nil }
    let prev = cal.startOfDay(for: raw)
    let range = allowedDayRange()
    guard prev >= range.earliest else { return nil }
    return makeDayPageViewController(for: prev)
  }

  func pageViewController(
    _ pageViewController: UIPageViewController,
    viewControllerAfter viewController: UIViewController
  ) -> UIViewController? {
    guard let page = viewController as? DayPageViewController else { return nil }
    let cal = Calendar.current
    guard let raw = cal.date(byAdding: .day, value: 1, to: page.day) else { return nil }
    let next = cal.startOfDay(for: raw)
    let range = allowedDayRange()
    guard next <= range.latest else { return nil }
    return makeDayPageViewController(for: next)
  }

  func pageViewController(
    _ pageViewController: UIPageViewController,
    didFinishAnimating finished: Bool,
    previousViewControllers: [UIViewController],
    transitionCompleted completed: Bool
  ) {
    guard completed,
      let page = pageViewController.viewControllers?.first as? DayPageViewController
    else {
      abortPageTurn()
      return
    }
    applyListContentInsetsToCurrentPage(page)
    configureScrollEdgeEffects()

    if pendingSelectedDateAfterPageTurn != nil {
      commitPageTurn(selectedDate: page.day)
      return
    }

    isDayPageTurnAnimating = false
    dayNavigatorView.setChevronsEnabled(true)
    guard page.day != selectedDate else { return }
    dayNavigatorView.noteDayChangedByUserSwipe()
    selectedDate = page.day
    AppHaptics.superLight()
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
