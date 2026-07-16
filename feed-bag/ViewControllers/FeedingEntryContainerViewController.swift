//
//  FeedingEntryContainerViewController.swift
//  feed-bag
//

import UIKit

/// Presents breast timer and/or bottle logging from `FeedingMixMode`: one page each for exclusive modes, swipe + segmented for mixed.
final class FeedingEntryContainerViewController: UIViewController, UIPageViewControllerDelegate,
    UIPageViewControllerDataSource
{

    weak var breastDelegate: FeedingDetailViewControllerDelegate?

    private let breastVC: FeedingDetailViewController
    private let bottleVC: BottleFeedingEntryViewController
    private let pageVC =
        UIPageViewController(
            transitionStyle: .scroll,
            navigationOrientation: .horizontal
            )

    private lazy var segmentedControl: UISegmentedControl = {
        let c = UISegmentedControl(items: ["Breast", "Bottle"])
        c.translatesAutoresizingMaskIntoConstraints = false
        c.selectedSegmentIndex = 0
        c.addAction(
            UIAction { [weak self] _ in
                self?.segmentChanged()
            }, for: .valueChanged)
        return c
    }()

    private var cachedPages: [UIViewController]!

    /// `true` while this screen was configured with both breast and bottle.
    private var showsBothModes: Bool { cachedPages.count > 1 }

    /// When mixed mode would otherwise resume the last-used tab (e.g. Bottle), still open Breast — used when returning to an in-progress breast session.
    private let preferBreastPageFirst: Bool

    init(
        breast: FeedingDetailViewController,
        bottle: BottleFeedingEntryViewController,
        preferBreastPageFirst: Bool = false
    ) {
        self.breastVC = breast
        self.bottleVC = bottle
        self.preferBreastPageFirst = preferBreastPageFirst
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground

        breastVC.delegate = breastDelegate

        cachedPages = Self.viewControllers(for: UserSettings.feedingMixMode, breast: breastVC, bottle: bottleVC)

        addChild(pageVC)
        pageVC.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(pageVC.view)
        pageVC.didMove(toParent: self)
        pageVC.dataSource = showsBothModes ? self : nil
        pageVC.delegate = self

        navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .close, target: self, action: #selector(closeTapped))

        if showsBothModes {
            navigationItem.titleView = segmentedControl
            navigationItem.title = nil
        } else {
            navigationItem.titleView = nil
            navigationItem.title =
                cachedPages.first === breastVC ? "Feeding" : "Bottle"
        }

        NSLayoutConstraint.activate([
            pageVC.view.topAnchor.constraint(equalTo: view.topAnchor),
            pageVC.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            pageVC.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            pageVC.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        let start = clampedInitialPageIndex()
        if showsBothModes {
            segmentedControl.selectedSegmentIndex = start
        }
        pageVC.setViewControllers(
            [cachedPages[start]],
            direction: UIPageViewController.NavigationDirection.forward,
            animated: false
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appAccentDidChange),
            name: .appAccentColorDidChange,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func appAccentDidChange() {
        bottleVC.applyAccentHighlight()
    }

    private static func viewControllers(
        for mode: FeedingMixMode,
        breast: FeedingDetailViewController,
        bottle: BottleFeedingEntryViewController
    ) -> [UIViewController] {
        switch mode {
        case .exclusiveBreast:
            return [breast]
        case .exclusiveBottle:
            return [bottle]
        case .mixed:
            return [breast, bottle]
        }
    }

    func focusBreastPage(animated: Bool) {
        guard showsBothModes else { return }
        showPage(index: 0, animated: animated)
    }

    private func clampedInitialPageIndex() -> Int {
        guard cachedPages.count > 1 else { return 0 }
        if preferBreastPageFirst { return 0 }
        let last = UserSettings.lastFeedingEntryPageIndex
        guard cachedPages.indices.contains(last) else { return 0 }
        return last
    }

    private func showPage(index: Int, animated: Bool) {
        guard showsBothModes else { return }
        guard cachedPages.indices.contains(index) else { return }
        let idx = index
        let visible = pageVC.viewControllers?.first
        let currentIdx = visible.flatMap { v in cachedPages.firstIndex(where: { $0 === v }) }
        guard currentIdx != idx else {
            segmentedControl.selectedSegmentIndex = idx
            return
        }
        segmentedControl.selectedSegmentIndex = idx
        let dir: UIPageViewController.NavigationDirection =
            (currentIdx ?? 0) < idx ? .forward : .reverse
        pageVC.setViewControllers([cachedPages[idx]], direction: dir, animated: animated)
        UserSettings.lastFeedingEntryPageIndex = idx
    }

    private func segmentChanged() {
        guard showsBothModes else { return }
        showPage(index: segmentedControl.selectedSegmentIndex, animated: true)
    }

    @objc private func closeTapped() {
        dismiss(animated: true)
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerBefore viewController: UIViewController
    ) -> UIViewController? {
        guard let i = cachedPages.firstIndex(where: { $0 === viewController }), i > 0 else {
            return nil
        }
        return cachedPages[i - 1]
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerAfter viewController: UIViewController
    ) -> UIViewController? {
        guard let i = cachedPages.firstIndex(where: { $0 === viewController }),
            i + 1 < cachedPages.count
        else { return nil }
        return cachedPages[i + 1]
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        didFinishAnimating finished: Bool,
        previousViewControllers: [UIViewController],
        transitionCompleted completed: Bool
    ) {
        guard showsBothModes, completed,
            let visible = pageViewController.viewControllers?.first,
            let i = cachedPages.firstIndex(where: { $0 === visible })
        else { return }
        segmentedControl.selectedSegmentIndex = i
        UserSettings.lastFeedingEntryPageIndex = i
    }
}
