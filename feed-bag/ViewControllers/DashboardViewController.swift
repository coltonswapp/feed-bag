//
//  DashboardViewController.swift
//  feed-bag
//

import SwiftUI
import UIKit

/// Statistics for feedings and diapers. Two entry points:
/// - **Single day** (main list summary row): one calendar day, no week strip.
/// - **Calendar week** (Settings): same `WeekNavigatorPaletteView` pattern as the main list’s day strip.
final class DashboardViewController: UIViewController {

    private let logStore = LogStore.shared
    private var chartsState: DashboardChartsState!
    private var hostingController: UIHostingController<DashboardChartsView>!

    private let mode: Mode

    private let weekNavigatorView = WeekNavigatorPaletteView()

    /// Any day in the selected calendar week (passed to `FeedingStatistics.make` with `.calendarWeek`).
    private var weekFocusDate = Date()

    private var referenceDateForStats: Date {
        switch mode {
        case .singleDay(let day):
            return day
        case .multiWeek:
            return weekFocusDate
        }
    }

    private enum Mode {
        case singleDay(Date)
        case multiWeek
    }

    /// Stats for the calendar day of `day` (navigate from the home summary row).
    init(day: Date) {
        self.mode = .singleDay(Calendar.current.startOfDay(for: day))
        super.init(nibName: nil, bundle: nil)
    }

    /// Stats for a calendar week (from Settings), with week strip navigation.
    init() {
        self.mode = .multiWeek
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemGroupedBackground
        navigationItem.largeTitleDisplayMode = .never

        switch mode {
        case .singleDay(let day):
            title = Self.formatDayNavigationTitle(day)
        case .multiWeek:
            title = "Statistics"
            weekFocusDate = Date()
            weekNavigatorView.translatesAutoresizingMaskIntoConstraints = false
            weekNavigatorView.onStepWeek = { [weak self] delta in
                guard let self else { return }
                let cal = Calendar.current
                guard let next = cal.date(byAdding: .weekOfYear, value: delta, to: self.weekFocusDate) else {
                    return
                }
                self.weekFocusDate = next
                self.refreshCharts()
            }
            weekNavigatorView.onCenterTapped = { [weak self] in
                self?.presentWeekPicker()
            }
        }

        chartsState = DashboardChartsState(
            stats: feedingStatistics(),
            diaperStats: diaperStatistics(),
            accent: UserSettings.accentColor,
            isSingleCalendarDay: isSingleCalendarDayMode,
            extraScrollTopInset: extraScrollTopInsetForHosting
        )
        let hc = UIHostingController(rootView: DashboardChartsView(state: chartsState))
        hostingController = hc
        hc.view.backgroundColor = UIColor.clear
        hc.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(hc)
        view.addSubview(hc.view)
        NSLayoutConstraint.activate([
            hc.view.topAnchor.constraint(equalTo: view.topAnchor),
            hc.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hc.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hc.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        if case .multiWeek = mode {
            view.addSubview(weekNavigatorView)
            NSLayoutConstraint.activate([
                weekNavigatorView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
                weekNavigatorView.topAnchor.constraint(
                    equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 0),
                weekNavigatorView.heightAnchor.constraint(equalToConstant: Self.weekNavigatorHeight),
                weekNavigatorView.leadingAnchor.constraint(
                    greaterThanOrEqualTo: view.leadingAnchor, constant: 8),
                weekNavigatorView.trailingAnchor.constraint(
                    lessThanOrEqualTo: view.trailingAnchor, constant: -8),
            ])
            refreshWeekNavigator()
        }

        hc.didMove(toParent: self)

        NotificationCenter.default.addObserver(
            self, selector: #selector(logsDidChange), name: .logsDidChange, object: nil)
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(accentDidChange),
            name: .appAccentColorDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(feedingPreferencesDidChange),
            name: .feedBagFeedingPreferencesDidChange,
            object: nil
        )

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) {
            (traitEnvironment: DashboardViewController, previousTraitCollection: UITraitCollection) in
            if traitEnvironment.traitCollection.hasDifferentColorAppearance(
                comparedTo: previousTraitCollection
            ) {
                traitEnvironment.applyNavigationBarChrome()
            }
        }
    }

    private static let weekNavigatorHeight: CGFloat = 68
    private static let weekNavigatorListGap: CGFloat = 8

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        applyNavigationBarChrome()
    }

    /// Keeps nav title and bar buttons using dynamic label colors when switching light/dark (transparent bar + titleView can otherwise look stale).
    private func applyNavigationBarChrome() {
        guard let bar = navigationController?.navigationBar else { return }
        let appearance = UINavigationBarAppearance()
        appearance.configureWithTransparentBackground()
        let titleFont = UIFont.preferredFont(forTextStyle: .headline)
        appearance.titleTextAttributes = [
            .foregroundColor: UIColor.label,
            .font: titleFont,
        ]
        appearance.largeTitleTextAttributes = [
            .foregroundColor: UIColor.label,
        ]
        let buttonAttrs: [NSAttributedString.Key: Any] = [.foregroundColor: UIColor.label]
        appearance.buttonAppearance.normal.titleTextAttributes = buttonAttrs
        appearance.prominentButtonAppearance.normal.titleTextAttributes = buttonAttrs
        appearance.backButtonAppearance.normal.titleTextAttributes = buttonAttrs
        bar.standardAppearance = appearance
        bar.scrollEdgeAppearance = appearance
        bar.compactAppearance = appearance
        bar.compactScrollEdgeAppearance = appearance
        bar.isTranslucent = true
    }

    deinit {
        NotificationCenter.default.removeObserver(self, name: .logsDidChange, object: nil)
        NotificationCenter.default.removeObserver(self, name: .appAccentColorDidChange, object: nil)
        NotificationCenter.default.removeObserver(
            self, name: .feedBagFeedingPreferencesDidChange, object: nil)
    }

    private var isSingleCalendarDayMode: Bool {
        if case .singleDay = mode { return true }
        return false
    }

    private var extraScrollTopInsetForHosting: CGFloat {
        if case .multiWeek = mode {
            return Self.weekNavigatorHeight + Self.weekNavigatorListGap
        }
        return 0
    }

    private func dashboardDateRange() -> DashboardDateRange {
        switch mode {
        case .singleDay:
            return .today
        case .multiWeek:
            return .calendarWeek
        }
    }

    private func feedingStatistics() -> FeedingStatistics {
        FeedingStatistics.make(
            logs: logStore.allLogs(),
            range: dashboardDateRange(),
            referenceDate: referenceDateForStats
        )
    }

    private func diaperStatistics() -> DiaperStatistics {
        DiaperStatistics.make(
            logs: logStore.allLogs(),
            range: dashboardDateRange(),
            referenceDate: referenceDateForStats
        )
    }

    private func presentWeekPicker() {
        let vc = WeekPickerViewController(
            selectedWeekContaining: weekFocusDate,
            loggedWeekStarts: logStore.weekStartsWithData()
        )
        vc.onWeekSelected = { [weak self] weekStart in
            guard let self else { return }
            self.weekFocusDate = weekStart
            self.refreshCharts()
        }
        let nav = UINavigationController(rootViewController: vc)
        nav.modalPresentationStyle = .pageSheet
        if let sheet = nav.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        present(nav, animated: true)
        AppHaptics.superLight()
    }

    private func refreshCharts() {
        guard let chartsState else { return }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) {
            chartsState.stats = feedingStatistics()
            chartsState.diaperStats = diaperStatistics()
            chartsState.accent = UserSettings.accentColor
        }
        refreshWeekNavigator()
    }

    private func refreshWeekNavigator() {
        guard case .multiWeek = mode else { return }
        let cal = Calendar.current
        let logRange = logStore.calendarDateRange()
        weekNavigatorView.configure(
            selectedWeekContaining: weekFocusDate,
            earliestDay: cal.startOfDay(for: logRange.start),
            latestDay: cal.startOfDay(for: Date())
        )
    }

    @objc private func logsDidChange() {
        refreshCharts()
    }

    @objc private func accentDidChange() {
        refreshCharts()
    }

    @objc private func feedingPreferencesDidChange() {
        refreshCharts()
    }

    private static func formatDayNavigationTitle(_ day: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(day) { return "Today" }
        if cal.isDateInYesterday(day) { return "Yesterday" }
        let f = DateFormatter()
        f.dateFormat = "EEE, MMM d"
        return f.string(from: day)
    }
}
