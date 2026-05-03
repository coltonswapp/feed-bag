//
//  FeedingDetailViewController.swift
//  feed-bag
//

import UIKit

protocol FeedingDetailViewControllerDelegate: AnyObject {
    func feedingDetailDidStartSession(_ controller: FeedingDetailViewController)
    func feedingDetailDidEndSession(_ controller: FeedingDetailViewController)
}

final class FeedingDetailViewController: UIViewController {
    weak var delegate: FeedingDetailViewControllerDelegate?
    private let isRestoredFromLiveActivity: Bool
    private let initialSide: BreastSide?
    private var sessionStart: Date
    private var activeSide: BreastSide
    private var firstSideChosen: BreastSide?

    private var frozenLeft: TimeInterval = 0
    private var frozenRight: TimeInterval = 0
    private var sideStartedAt: Date
    private var isPaused = false
    private var uiTimer: Timer?
    private var lastLiveActivityPush: Date = .distantPast

    private let totalLabel: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.font = UIFont.monospacedDigitSystemFont(ofSize: 48, weight: .bold).rounded()
        l.textColor = .label
        l.textAlignment = .center
        l.text = "0:00"
        return l
    }()

    private let totalCaptionLabel: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.font = .captionBoldS
        l.textColor = .secondaryLabel
        l.textAlignment = .center
        l.text = "TOTAL"
        return l
    }()

    private let leftTimerCard = SideTimerCard(side: .left)
    private let rightTimerCard = SideTimerCard(side: .right)

    private var leftAdjustRow: UIView!
    private var rightAdjustRow: UIView!

    private let startButton: NNPrimaryButton = {
        let b = NNPrimaryButton(title: "Start feeding")
        return b
    }()

    private let pauseButton: NNPrimaryButton = {
        let b = NNPrimaryButton(
            title: "Pause",
            image: UIImage(systemName: "pause.fill"),
            backgroundColor: UIColor.systemGray5,
            foregroundColor: .label
        )
        return b
    }()

    private let endButton: NNPrimaryButton = {
        let b = NNPrimaryButton(title: "End feeding", backgroundColor: .systemRed)
        return b
    }()

    private var bottomStack: UIStackView!

    /// Pass `nil` to prompt for starting side on appear.
    init(initialSide: BreastSide?) {
        self.isRestoredFromLiveActivity = false
        self.initialSide = initialSide
        let now = Date()
        if let s = initialSide {
            self.sessionStart = now
            self.activeSide = s
            self.sideStartedAt = now
            self.firstSideChosen = s
        } else {
            self.sessionStart = now
            self.activeSide = .left
            self.sideStartedAt = now
        }
        super.init(nibName: nil, bundle: nil)
    }

    /// Reopen the timer UI for a session already tracked by Live Activity (no new Activity request).
    init(restoredFrom state: FeedingActivityAttributes.ContentState) {
        self.isRestoredFromLiveActivity = true
        self.initialSide = nil
        self.sessionStart = state.feedingStartTime
        self.activeSide = state.currentSide
        self.firstSideChosen = state.startingSide
        self.sideStartedAt = state.sideStartedAt
        self.frozenLeft = state.leftDuration
        self.frozenRight = state.rightDuration
        self.isPaused = state.isPaused
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func appAccentDidChange() {
        startButton.replaceAccentBackground(UserSettings.accentColor.uiColor)
        updateSideUI()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(closeTapped))
        navigationItem.title = "Feeding"

        leftAdjustRow = makeSideMinuteAdjustRow(side: .left)
        rightAdjustRow = makeSideMinuteAdjustRow(side: .right)

        NotificationCenter.default.addObserver(
            self, selector: #selector(sceneDidBecomeActive),
            name: UIScene.didActivateNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appAccentDidChange),
            name: .appAccentColorDidChange,
            object: nil
        )

        let leftColumn = UIStackView(arrangedSubviews: [leftTimerCard, leftAdjustRow])
        leftColumn.translatesAutoresizingMaskIntoConstraints = false
        leftColumn.axis = .vertical
        leftColumn.spacing = 6
        leftColumn.alignment = .fill
        leftTimerCard.heightAnchor.constraint(equalToConstant: 100).isActive = true

        let rightColumn = UIStackView(arrangedSubviews: [rightTimerCard, rightAdjustRow])
        rightColumn.translatesAutoresizingMaskIntoConstraints = false
        rightColumn.axis = .vertical
        rightColumn.spacing = 6
        rightColumn.alignment = .fill
        rightTimerCard.heightAnchor.constraint(equalToConstant: 100).isActive = true

        let cardStack = UIStackView(arrangedSubviews: [leftColumn, rightColumn])
        cardStack.translatesAutoresizingMaskIntoConstraints = false
        cardStack.axis = .horizontal
        cardStack.spacing = 12
        cardStack.distribution = .fillEqually

        let sessionAlreadyRunning = isRestoredFromLiveActivity || initialSide != nil

        bottomStack = UIStackView()
        bottomStack.translatesAutoresizingMaskIntoConstraints = false
        bottomStack.axis = .horizontal
        bottomStack.spacing = 10
        bottomStack.distribution = .fill

        if sessionAlreadyRunning {
            configureBottomStackForSession()
        } else {
            configureBottomStackForPreSession()
        }

        view.addSubview(totalLabel)
        view.addSubview(totalCaptionLabel)
        view.addSubview(cardStack)
        view.addSubview(bottomStack)

        NSLayoutConstraint.activate([
            totalLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            totalLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),

            totalCaptionLabel.topAnchor.constraint(equalTo: totalLabel.bottomAnchor, constant: 2),
            totalCaptionLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),

            cardStack.topAnchor.constraint(equalTo: totalCaptionLabel.bottomAnchor, constant: 20),
            cardStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            cardStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            bottomStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            bottomStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            bottomStack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            bottomStack.heightAnchor.constraint(equalToConstant: 55),
        ])

        leftTimerCard.addAction(UIAction { [weak self] _ in self?.sideTapped(.left) }, for: .touchUpInside)
        rightTimerCard.addAction(UIAction { [weak self] _ in self?.sideTapped(.right) }, for: .touchUpInside)
        startButton.addAction(UIAction { [weak self] _ in self?.startTapped() }, for: .touchUpInside)
        pauseButton.addAction(UIAction { [weak self] _ in self?.togglePause() }, for: .touchUpInside)
        endButton.addAction(UIAction { [weak self] _ in self?.confirmEndFeeding() }, for: .touchUpInside)

        updateSideUI()
        updateElapsed()

        if isPaused {
            pauseButton.setTitle("Resume")
            pauseButton.setImage(UIImage(systemName: "play.fill"))
        }

        if sessionAlreadyRunning && !isRestoredFromLiveActivity {
            Task { @MainActor in
                await LiveActivityManager.shared.startActiveSessionFromApp(starting: activeSide, sessionStart: sessionStart)
                delegate?.feedingDetailDidStartSession(self)
            }
        }

        updateAddTimeUI()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        uiTimer?.invalidate()
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.updateElapsed()
        }
        RunLoop.main.add(t, forMode: .common)
        uiTimer = t
        syncFeedingStateFromLiveActivityIfNeeded()
        dismissIfSessionEndedExternally()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        uiTimer?.invalidate()
        uiTimer = nil
    }

    // MARK: - Pre-session / session bottom bar

    private var pauseWidthConstraint: NSLayoutConstraint?

    private func configureBottomStackForPreSession() {
        bottomStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        pauseWidthConstraint?.isActive = false
        bottomStack.addArrangedSubview(startButton)
    }

    private func configureBottomStackForSession() {
        bottomStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        pauseWidthConstraint?.isActive = false
        bottomStack.addArrangedSubview(pauseButton)
        bottomStack.addArrangedSubview(endButton)
        pauseWidthConstraint = pauseButton.widthAnchor.constraint(
            equalTo: bottomStack.widthAnchor, multiplier: 1.0 / 3.0, constant: -10 * 2.0 / 3.0)
        pauseWidthConstraint?.isActive = true
    }

    // MARK: - Side selection

    private func sideTapped(_ side: BreastSide) {
        if firstSideChosen == nil {
            activeSide = side
            updateSideUI()
            AppHaptics.superLight()
        } else {
            switchToSide(side)
        }
    }

    private func startTapped() {
        guard firstSideChosen == nil else { return }
        let now = Date()
        sessionStart = now
        firstSideChosen = activeSide
        sideStartedAt = now
        frozenLeft = 0
        frozenRight = 0

        bottomStack.layoutIfNeeded()
        let exitDistance = max(bottomStack.bounds.height, 55) + 28

        startButton.animateOut(duration: 0.16, slideDistance: exitDistance, hidesWhenFinished: false) {
            UIView.performWithoutAnimation {
                self.configureBottomStackForSession()
                self.bottomStack.layoutIfNeeded()
            }
            self.pauseButton.animateIn(duration: 0.24, slideDistance: 44)
            self.endButton.animateIn(duration: 0.24, slideDistance: 44, delay: 0.03)
        }

        updateSideUI()
        updateElapsed()
        AppHaptics.light()
        Task { @MainActor in
            await LiveActivityManager.shared.startActiveSessionFromApp(starting: activeSide, sessionStart: sessionStart)
            delegate?.feedingDetailDidStartSession(self)
        }
        updateAddTimeUI()
    }

    private func timedSessionIsActive() -> Bool {
        firstSideChosen != nil || initialSide != nil || isRestoredFromLiveActivity
    }

    private func updateAddTimeUI() {
        let show = timedSessionIsActive()
        leftAdjustRow?.isHidden = !show
        rightAdjustRow?.isHidden = !show
    }

    private func makeSideMinuteAdjustRow(side: BreastSide) -> UIView {
        let plus = makeMinuteAdjustButton(side: side, deltaMinutes: 1)
        let minus = makeMinuteAdjustButton(side: side, deltaMinutes: -1)
        let stack = UIStackView(arrangedSubviews: [minus, plus])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.spacing = 28
        stack.alignment = .center
        stack.distribution = .equalSpacing

        let row = UIView()
        row.translatesAutoresizingMaskIntoConstraints = false
        row.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: row.centerXAnchor),
            stack.topAnchor.constraint(equalTo: row.topAnchor),
            stack.bottomAnchor.constraint(equalTo: row.bottomAnchor),
        ])
        return row
    }

    private func makeMinuteAdjustButton(side: BreastSide, deltaMinutes: Int) -> UIButton {
        var cfg = UIButton.Configuration.plain()
        cfg.image = UIImage(
            systemName: deltaMinutes > 0 ? "plus.circle.fill" : "minus.circle.fill")
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 10)
        let b = UIButton(configuration: cfg)
        b.translatesAutoresizingMaskIntoConstraints = false
        b.addAction(
            UIAction { [weak self] _ in
                self?.adjustSideDurationByMinutes(side: side, deltaMinutes: deltaMinutes)
            }, for: .touchUpInside)
        if deltaMinutes > 0 {
            b.accessibilityLabel = side == .left
                ? "Add one minute to left" : "Add one minute to right"
        } else {
            b.accessibilityLabel = side == .left
                ? "Subtract one minute from left" : "Subtract one minute from right"
        }
        return b
    }

    /// Commits the in-progress segment into `frozen*` and restarts the live segment at “now”.
    private func commitActiveSegmentToFrozenIfRunning() {
        guard !isPaused else { return }
        let delta = Date().timeIntervalSince(sideStartedAt)
        switch activeSide {
        case .left: frozenLeft += delta
        case .right: frozenRight += delta
        }
        sideStartedAt = Date()
    }

    private func adjustSideDurationByMinutes(side: BreastSide, deltaMinutes: Int) {
        guard timedSessionIsActive(), deltaMinutes != 0 else { return }
        let seconds = TimeInterval(abs(deltaMinutes) * 60)
        let signed: TimeInterval = deltaMinutes > 0 ? seconds : -seconds
        commitActiveSegmentToFrozenIfRunning()
        switch side {
        case .left: frozenLeft = max(0, frozenLeft + signed)
        case .right: frozenRight = max(0, frozenRight + signed)
        }
        AppHaptics.light()
        updateElapsed()
        lastLiveActivityPush = Date()
        Task { @MainActor in
            await LiveActivityManager.shared.pushDurationsFromApp(
                left: frozenLeft,
                right: frozenRight,
                side: activeSide,
                sideStartedAt: sideStartedAt,
                isPaused: isPaused
            )
        }
    }

    /// Reserved for richer manual time entry (“More”); not wired from the feeding UI for now.
    private func presentAddTimeSheet(defaultSide: BreastSide) {
        guard timedSessionIsActive() else { return }
        let sheet = AddTimeToSessionViewController(defaultSide: defaultSide, sessionStart: sessionStart)
        sheet.onApply = { [weak self] side, seconds, newSessionStart in
            self?.applyManualCredit(
                side: side, seconds: seconds, sessionStartOverride: newSessionStart)
        }
        let nav = UINavigationController(rootViewController: sheet)
        nav.modalPresentationStyle = .pageSheet
        if let sp = nav.sheetPresentationController {
            sp.detents = [.medium(), .large()]
            sp.prefersGrabberVisible = true
        }
        present(nav, animated: true)
    }

    private func applyManualCredit(
        side: BreastSide, seconds: TimeInterval, sessionStartOverride: Date?
    ) {
        guard timedSessionIsActive(), seconds > 0 else { return }
        let previousStart = sessionStart
        if let override = sessionStartOverride {
            sessionStart = override
        }
        let startChanged: Bool
        if let override = sessionStartOverride {
            startChanged = abs(override.timeIntervalSince(previousStart)) >= 1
        } else {
            startChanged = false
        }
        switch side {
        case .left: frozenLeft += seconds
        case .right: frozenRight += seconds
        }
        AppHaptics.light()
        updateElapsed()
        lastLiveActivityPush = Date()
        let startOverride = startChanged ? sessionStart : nil
        Task { @MainActor in
            await LiveActivityManager.shared.pushDurationsFromApp(
                left: frozenLeft,
                right: frozenRight,
                side: activeSide,
                sideStartedAt: sideStartedAt,
                isPaused: isPaused,
                feedingStartTime: startOverride
            )
        }
    }

    private func switchToSide(_ side: BreastSide) {
        guard side != activeSide else { return }
        freezeCurrentSide()
        activeSide = side
        sideStartedAt = Date()
        updateSideUI()
        AppHaptics.light()
        Task { @MainActor in
            await LiveActivityManager.shared.pushDurationsFromApp(
                left: frozenLeft,
                right: frozenRight,
                side: activeSide,
                sideStartedAt: sideStartedAt,
                isPaused: isPaused
            )
        }
    }

    private func freezeCurrentSide() {
        guard !isPaused else { return }
        let delta = Date().timeIntervalSince(sideStartedAt)
        switch activeSide {
        case .left:
            frozenLeft += delta
        case .right:
            frozenRight += delta
        }
    }

    private func currentDurations() -> (left: TimeInterval, right: TimeInterval) {
        if isPaused {
            return (frozenLeft, frozenRight)
        }
        let delta = Date().timeIntervalSince(sideStartedAt)
        switch activeSide {
        case .left:
            return (frozenLeft + delta, frozenRight)
        case .right:
            return (frozenLeft, frozenRight + delta)
        }
    }

    private func togglePause() {
        guard firstSideChosen != nil else { return }

        if isPaused {
            isPaused = false
            sideStartedAt = Date()
            pauseButton.setTitle("Pause")
            pauseButton.setImage(UIImage(systemName: "pause.fill"))
        } else {
            freezeCurrentSide()
            isPaused = true
            pauseButton.setTitle("Resume")
            pauseButton.setImage(UIImage(systemName: "play.fill"))
        }
        AppHaptics.light()
        updateSideUI()
        updateElapsed()
        Task { @MainActor in
            await LiveActivityManager.shared.pushDurationsFromApp(
                left: frozenLeft,
                right: frozenRight,
                side: activeSide,
                sideStartedAt: sideStartedAt,
                isPaused: isPaused
            )
        }
    }

    private func updateElapsed() {
        guard firstSideChosen != nil || initialSide != nil else {
            totalLabel.text = "0:00"
            leftTimerCard.updateTime(0)
            rightTimerCard.updateTime(0)
            return
        }
        let (l, r) = currentDurations()
        let total = l + r
        let secs = Int(total)
        let m = secs / 60
        let s = secs % 60
        totalLabel.text = String(format: "%d:%02d", m, s)

        leftTimerCard.updateTime(l)
        rightTimerCard.updateTime(r)

        let now = Date()
        guard now.timeIntervalSince(lastLiveActivityPush) >= 1 else { return }
        lastLiveActivityPush = now
        Task { @MainActor in
            await LiveActivityManager.shared.pushDurationsFromApp(
                left: frozenLeft,
                right: frozenRight,
                side: activeSide,
                sideStartedAt: sideStartedAt,
                isPaused: isPaused
            )
        }
    }

    private func updateSideUI() {
        if isPaused {
            leftTimerCard.setPaused(selected: activeSide == .left)
            rightTimerCard.setPaused(selected: activeSide == .right)
        } else {
            leftTimerCard.setActive(activeSide == .left)
            rightTimerCard.setActive(activeSide == .right)
        }
    }

    @objc private func sceneDidBecomeActive() {
        syncFeedingStateFromLiveActivityIfNeeded()
        dismissIfSessionEndedExternally()
    }

    /// Keeps the in-app timer aligned when pause/resume (or duration) changes from the Live Activity / Lock Screen.
    private func syncFeedingStateFromLiveActivityIfNeeded() {
        let sessionRunning = firstSideChosen != nil || initialSide != nil || isRestoredFromLiveActivity
        guard sessionRunning else { return }
        guard let ext = LiveActivityManager.shared.activeSessionContentStateIfActive() else { return }

        frozenLeft = ext.leftDuration
        frozenRight = ext.rightDuration
        activeSide = ext.currentSide
        sideStartedAt = ext.sideStartedAt
        isPaused = ext.isPaused
        sessionStart = ext.feedingStartTime

        if isPaused {
            pauseButton.setTitle("Resume")
            pauseButton.setImage(UIImage(systemName: "play.fill"))
        } else {
            pauseButton.setTitle("Pause")
            pauseButton.setImage(UIImage(systemName: "pause.fill"))
        }
        updateSideUI()
        updateElapsed()
    }

    private func dismissIfSessionEndedExternally() {
        let sessionWasRunning = firstSideChosen != nil || isRestoredFromLiveActivity
        guard sessionWasRunning else { return }
        if LiveActivityManager.shared.activeSessionContentStateIfActive() == nil {
            uiTimer?.invalidate()
            uiTimer = nil
            delegate?.feedingDetailDidEndSession(self)
            dismiss(animated: true)
        }
    }

    @objc private func closeTapped() {
        let sessionHasStarted = firstSideChosen != nil || initialSide != nil
        if !sessionHasStarted {
            dismiss(animated: true)
            return
        }
        let sheet = UIAlertController(
            title: nil,
            message: "You can keep timing from the Lock Screen or Dynamic Island, or end this session.",
            preferredStyle: .actionSheet
        )
        sheet.addAction(UIAlertAction(title: "Keep feeding", style: .default) { [weak self] _ in
            self?.dismiss(animated: true)
        })
        sheet.addAction(UIAlertAction(title: "Discard feeding", style: .destructive) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                await LiveActivityManager.shared.cancelActiveSessionFromApp()
                self.delegate?.feedingDetailDidEndSession(self)
            }
            self.dismiss(animated: true)
        })
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        if let pop = sheet.popoverPresentationController {
            pop.barButtonItem = navigationItem.leftBarButtonItem
        }
        present(sheet, animated: true)
    }

    private func confirmEndFeeding() {
        guard firstSideChosen != nil || initialSide != nil else { return }
        let alert = UIAlertController(
            title: "End feeding?",
            message: "This saves the session to your log and stops the Live Activity.",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "End feeding", style: .default) { [weak self] _ in
            self?.performEndFeeding()
        })
        present(alert, animated: true)
    }

    private func performEndFeeding() {
        guard firstSideChosen != nil || initialSide != nil else { return }
        freezeCurrentSide()
        let (leftDur, rightDur) = (frozenLeft, frozenRight)
        let end = Date()
        let realStart = resolvedStartingSide()
        let detail = FeedingDetail(
            startTime: sessionStart,
            endTime: end,
            leftBreastDuration: leftDur,
            rightBreastDuration: rightDur,
            startingSide: realStart,
            currentSide: activeSide
        )
        let log = BabyLog(type: .feeding, startDate: sessionStart, endDate: end, notes: nil, feedingDetail: detail, diaperDetail: nil)
        LogStore.shared.add(log)
        AppHaptics.success()
        Task { @MainActor in
            await LiveActivityManager.shared.endSessionFromApp(completedLog: log)
            delegate?.feedingDetailDidEndSession(self)
        }
        dismiss(animated: true)
    }

    private func resolvedStartingSide() -> BreastSide {
        if let initialSide { return initialSide }
        if let firstSideChosen { return firstSideChosen }
        return .left
    }
}

// MARK: - Side timer card

private final class SideTimerCard: UIControl {
    private let side: BreastSide

    private let titleLabel: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.font = .captionBoldM
        l.textAlignment = .center
        return l
    }()

    private let timerLabel: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.font = UIFont.monospacedDigitSystemFont(ofSize: 28, weight: .semibold).rounded()
        l.textAlignment = .center
        l.text = "0:00"
        return l
    }()

    private let activeIndicator: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.backgroundColor = .systemGreen
        v.layer.cornerRadius = 4
        v.isHidden = true
        return v
    }()

    init(side: BreastSide) {
        self.side = side
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = side == .left ? "Left" : "Right"
        layer.cornerRadius = 16
        layer.borderWidth = 2

        let stack = UIStackView(arrangedSubviews: [titleLabel, timerLabel])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .vertical
        stack.spacing = 4
        stack.alignment = .center
        stack.isUserInteractionEnabled = false

        addSubview(stack)
        addSubview(activeIndicator)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),

            activeIndicator.widthAnchor.constraint(equalToConstant: 8),
            activeIndicator.heightAnchor.constraint(equalToConstant: 8),
            activeIndicator.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            activeIndicator.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
        ])

        setActive(false)
    }

    required init?(coder: NSCoder) { fatalError() }

    func updateTime(_ duration: TimeInterval) {
        let secs = Int(duration)
        let m = secs / 60
        let s = secs % 60
        timerLabel.text = String(format: "%d:%02d", m, s)
    }

    func setActive(_ active: Bool) {
        activeIndicator.isHidden = !active
        if active {
            backgroundColor = .tintColor
            layer.borderColor = UIColor.tintColor.cgColor
            titleLabel.textColor = .white.withAlphaComponent(0.85)
            timerLabel.textColor = .white
            startPulse()
        } else {
            backgroundColor = .secondarySystemGroupedBackground
            layer.borderColor = UIColor.separator.cgColor
            titleLabel.textColor = .secondaryLabel
            timerLabel.textColor = .label
            activeIndicator.layer.removeAllAnimations()
        }
    }

    /// Paused session appearance; `selected` highlights the breast that will run when resumed.
    func setPaused(selected: Bool = false) {
        activeIndicator.isHidden = true
        activeIndicator.layer.removeAllAnimations()
        backgroundColor = .secondarySystemGroupedBackground
        titleLabel.textColor = .secondaryLabel
        timerLabel.textColor = .label
        layer.borderWidth = 2
        layer.borderColor =
            selected ? UIColor.tintColor.cgColor : UIColor.separator.cgColor
    }

    private func startPulse() {
        let anim = CABasicAnimation(keyPath: "opacity")
        anim.fromValue = 1.0
        anim.toValue = 0.3
        anim.duration = 0.8
        anim.autoreverses = true
        anim.repeatCount = .infinity
        anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        activeIndicator.layer.add(anim, forKey: "pulse")
    }
}
