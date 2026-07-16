//
//  BottleFeedingEntryViewController.swift
//  feed-bag
//

import UIKit

/// Bottle log: compact date + time pickers on one row, hero amount ±, three volume presets, Save at bottom.
final class BottleFeedingEntryViewController: UIViewController {

    var onSave: ((BabyLog) -> Void)?

    private var fedAt = Date()
    private var amountInDisplayUnits: Double = 120
    private var selectedVolumeChipIndex: Int?
    private var lastVolumeUnitRaw: String = UserSettings.bottleVolumeDisplayUnit.rawValue

    private let mainStack: UIStackView = {
        let s = UIStackView()
        s.translatesAutoresizingMaskIntoConstraints = false
        s.axis = .vertical
        s.spacing = 12
        s.alignment = .fill
        return s
    }()

    private let fedAtPickersRow: UIStackView = {
        let s = UIStackView()
        s.translatesAutoresizingMaskIntoConstraints = false
        s.axis = .horizontal
        s.spacing = 12
        s.alignment = .center
        s.distribution = .fill
        return s
    }()

    private let fedAtHeadingLabel: UILabel = {
        let l = UILabel()
        l.text = "Date & Time"
        l.font = .bodyL
        l.textColor = .label
        l.numberOfLines = 1
        l.adjustsFontForContentSizeCategory = true
        l.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        l.setContentHuggingPriority(.required, for: .horizontal)
        return l
    }()

    /// Date + time pickers butted together on the trailing side of `fedAtPickersRow`.
    private let fedAtPickersCluster: UIStackView = {
        let s = UIStackView()
        s.translatesAutoresizingMaskIntoConstraints = false
        s.axis = .horizontal
        s.spacing = 2
        s.alignment = .center
        s.distribution = .fill
        return s
    }()

    private let datePicker: UIDatePicker = {
        let p = UIDatePicker()
        p.translatesAutoresizingMaskIntoConstraints = false
        p.preferredDatePickerStyle = .compact
        p.datePickerMode = .date
        p.maximumDate = Date()
        return p
    }()

    private let timePicker: UIDatePicker = {
        let p = UIDatePicker()
        p.translatesAutoresizingMaskIntoConstraints = false
        p.preferredDatePickerStyle = .compact
        p.datePickerMode = .time
        p.minuteInterval = 1
        return p
    }()

    private let amountHeroLabel: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.font = UIFont.systemRounded(ofSize: 34, weight: .bold)
        l.textColor = .label
        l.textAlignment = .center
        l.numberOfLines = 1
        l.adjustsFontSizeToFitWidth = true
        l.minimumScaleFactor = 0.45
        l.text = "—"
        return l
    }()

    /// Minus • amount • plus; centered horizontally inside `amountHeroRow`.
    private let amountHeroCluster: UIStackView = {
        let s = UIStackView()
        s.translatesAutoresizingMaskIntoConstraints = false
        s.axis = .horizontal
        s.spacing = 10
        s.alignment = .center
        s.distribution = .fill
        return s
    }()

    /// Full-width lane so `amountHeroCluster` can use `centerXAnchor` vs this view (middle of layout column).
    private let amountHeroRow: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        return v
    }()

    /// Three volume presets in one row (no horizontal scroll).
    private let volumePresetRow: UIStackView = {
        let s = UIStackView()
        s.translatesAutoresizingMaskIntoConstraints = false
        s.axis = .horizontal
        s.spacing = 10
        s.distribution = .fillEqually
        s.alignment = .fill
        return s
    }()

    private let saveButton: NNPrimaryButton = {
        let b = NNPrimaryButton(title: "Save bottle")
        b.translatesAutoresizingMaskIntoConstraints = false
        return b
    }()

    private var feedingPrefsObserver: NSObjectProtocol?
    private var volumePresetValuesDisplay: [Double] = []
    private var volumeChipButtons: [UIButton] = []

    private static let volumeChipHeight: CGFloat = 52

    init() {
        super.init(nibName: nil, bundle: nil)
        feedingPrefsObserver = NotificationCenter.default.addObserver(
            forName: .feedBagFeedingPreferencesDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.onFeedingPrefsChanged()
        }
        applyDefaultAmountForCurrentUnit()
        lastVolumeUnitRaw = UserSettings.bottleVolumeDisplayUnit.rawValue
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        if let feedingPrefsObserver {
            NotificationCenter.default.removeObserver(feedingPrefsObserver)
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        lastVolumeUnitRaw = UserSettings.bottleVolumeDisplayUnit.rawValue

        rebuildVolumePresetButtons()

        let amountMinusBtn = makeCircleAdjustButton(
            systemName: "minus.circle.fill", accessibility: "Smaller amount", action: #selector(amountMinusTapped))
        let amountPlusBtn = makeCircleAdjustButton(
            systemName: "plus.circle.fill", accessibility: "Larger amount", action: #selector(amountPlusTapped))
        amountMinusBtn.setContentHuggingPriority(.required, for: .horizontal)
        amountPlusBtn.setContentHuggingPriority(.required, for: .horizontal)
        amountMinusBtn.setContentCompressionResistancePriority(.required, for: .horizontal)
        amountPlusBtn.setContentCompressionResistancePriority(.required, for: .horizontal)
        amountHeroLabel.setContentHuggingPriority(.required, for: .horizontal)
        amountHeroLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        amountHeroCluster.addArrangedSubview(amountMinusBtn)
        amountHeroCluster.addArrangedSubview(amountHeroLabel)
        amountHeroCluster.addArrangedSubview(amountPlusBtn)

        amountHeroRow.addSubview(amountHeroCluster)
        amountHeroCluster.setContentHuggingPriority(.required, for: .horizontal)
        NSLayoutConstraint.activate([
            amountHeroCluster.centerXAnchor.constraint(equalTo: amountHeroRow.centerXAnchor),
            amountHeroCluster.topAnchor.constraint(equalTo: amountHeroRow.topAnchor),
            amountHeroCluster.bottomAnchor.constraint(equalTo: amountHeroRow.bottomAnchor),
        ])

        datePicker.maximumDate = Date()
        datePicker.addAction(UIAction { [weak self] _ in self?.reconcileFedAtFromPickers() }, for: .valueChanged)
        timePicker.addAction(UIAction { [weak self] _ in self?.reconcileFedAtFromPickers() }, for: .valueChanged)
        datePicker.setContentCompressionResistancePriority(.required, for: .horizontal)
        timePicker.setContentCompressionResistancePriority(.required, for: .horizontal)
        fedAtPickersCluster.addArrangedSubview(datePicker)
        fedAtPickersCluster.addArrangedSubview(timePicker)

        let fedAtRowSpacer = UIView()
        fedAtRowSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        fedAtPickersRow.addArrangedSubview(fedAtHeadingLabel)
        fedAtPickersRow.addArrangedSubview(fedAtRowSpacer)
        fedAtPickersRow.addArrangedSubview(fedAtPickersCluster)

        let amountStack = UIStackView(arrangedSubviews: [
            amountHeroRow,
            volumePresetRow,
        ])
        amountStack.axis = .vertical
        amountStack.spacing = 14
        amountStack.setCustomSpacing(20, after: amountHeroRow)

        mainStack.addArrangedSubview(fedAtPickersRow)
        mainStack.addArrangedSubview(amountStack)
        mainStack.setCustomSpacing(40, after: fedAtPickersRow)

        let verticalFlexFill = UIView()
        verticalFlexFill.backgroundColor = .clear
        verticalFlexFill.setContentHuggingPriority(.defaultLow, for: .vertical)
        verticalFlexFill.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        mainStack.addArrangedSubview(verticalFlexFill)

        amountHeroLabel.setContentCompressionResistancePriority(.defaultLow, for: .vertical)

        view.addSubview(mainStack)
        view.addSubview(saveButton)

        NSLayoutConstraint.activate([
            mainStack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
            mainStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            mainStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            mainStack.bottomAnchor.constraint(equalTo: saveButton.topAnchor, constant: -10),

            volumePresetRow.heightAnchor.constraint(equalToConstant: Self.volumeChipHeight),

            saveButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            saveButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            saveButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            saveButton.heightAnchor.constraint(equalToConstant: 55),
        ])

        saveButton.addAction(UIAction { [weak self] _ in self?.saveTapped() }, for: .touchUpInside)

        clampFedAt()
        clampAmountDisplay()
        refreshFedAtPickersFromFedAt()
        selectNearestVolumeChipOrNone()
        updateAmountLabels()
        refreshVolumeChipStyles()
        applyAccentHighlight()

        if let nav = navigationController,
            nav.presentingViewController != nil,
            nav.viewControllers.first === self
        {
            navigationItem.title = "Quick Add Bottle"
            navigationItem.leftBarButtonItem = UIBarButtonItem(
                barButtonSystemItem: .cancel, target: self, action: #selector(cancelQuickAdd))
        }
    }

    @objc private func cancelQuickAdd() {
        dismiss(animated: true)
    }

    func applyAccentHighlight() {
        saveButton.replaceAccentBackground(UserSettings.accentColor.uiColor)
        refreshVolumeChipStyles()
    }

    // MARK: - When fed (compact pickers)

    private func reconcileFedAtFromPickers() {
        mergeFedAt(dateComponentFrom: datePicker.date, timeComponentFrom: timePicker.date)
    }

    private func mergeFedAt(dateComponentFrom datePart: Date, timeComponentFrom timePart: Date) {
        let cal = Calendar.current
        var dc = cal.dateComponents([.year, .month, .day], from: datePart)
        let tc = cal.dateComponents([.hour, .minute], from: timePart)
        dc.hour = tc.hour
        dc.minute = tc.minute
        dc.second = 0
        fedAt = cal.date(from: dc) ?? fedAt
        clampFedAt()
        datePicker.maximumDate = Date()
        refreshFedAtPickersFromFedAt()
    }

    private func refreshFedAtPickersFromFedAt() {
        datePicker.date = fedAt
        timePicker.date = fedAt
    }

    // MARK: - Volume row

    private func rebuildVolumePresetButtons() {
        volumePresetRow.arrangedSubviews.forEach {
            volumePresetRow.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        volumeChipButtons.removeAll()

        volumePresetValuesDisplay = volumePresetDisplayedValues(for: UserSettings.bottleVolumeDisplayUnit)
        for (idx, v) in volumePresetValuesDisplay.enumerated() {
            let volIdx = idx
            var chipCfg = UIButton.Configuration.plain()
            chipCfg.title = volumeChipShortTitle(displayValue: v)
            chipCfg.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 6, bottom: 8, trailing: 6)
            chipCfg.titleLineBreakMode = .byTruncatingTail
            chipCfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
                var out = incoming
                out.font = UIFont.preferredFont(forTextStyle: .subheadline)
                return out
            }
            let btn = UIButton(configuration: chipCfg)
            btn.tag = volIdx
            btn.clipsToBounds = true
            btn.layer.cornerRadius = 14
            btn.layer.borderWidth = 2
            btn.addAction(UIAction { [weak self] _ in
                self?.applyVolumePreset(index: volIdx)
            }, for: .touchUpInside)
            btn.heightAnchor.constraint(equalToConstant: Self.volumeChipHeight).isActive = true
            volumePresetRow.addArrangedSubview(btn)
            volumeChipButtons.append(btn)
        }
        refreshVolumeChipStyles()
    }

    private func volumePresetDisplayedValues(for unit: BottleVolumeDisplayUnit) -> [Double] {
        switch unit {
        case .milliliters:
            return [90, 120, 150]
        case .fluidOuncesUS:
            return [3, 4, 5]
        }
    }

    private func volumeChipShortTitle(displayValue: Double) -> String {
        let u = UserSettings.bottleVolumeDisplayUnit
        switch u {
        case .milliliters:
            let n: String
            if abs(displayValue - round(displayValue)) < 0.01 {
                n = "\(Int(displayValue.rounded()))"
            } else {
                n = String(format: "%.0f", displayValue)
            }
            return "\(n) mL"
        case .fluidOuncesUS:
            let n: String
            if abs(displayValue * 4 - round(displayValue * 4)) < 0.02 {
                n = String(format: "%.1f", displayValue)
            } else {
                n = String(format: "%.2f", displayValue)
            }
            return "\(n) oz"
        }
    }

    private func makeCircleAdjustButton(systemName: String, accessibility: String, action: Selector) -> UIButton {
        var cfg = UIButton.Configuration.plain()
        cfg.image = UIImage(systemName: systemName)
        cfg.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 2, bottom: 4, trailing: 2)
        let b = UIButton(configuration: cfg)
        b.translatesAutoresizingMaskIntoConstraints = false
        b.accessibilityLabel = accessibility
        b.addTarget(self, action: action, for: .touchUpInside)
        return b
    }

    private func clampFedAt() {
        let latest = Date()
        let earliest =
            Calendar.current.date(byAdding: .day, value: -400, to: latest)
            ?? latest.addingTimeInterval(-86400 * 400)
        if fedAt > latest { fedAt = latest }
        if fedAt < earliest { fedAt = earliest }
    }

    private func applyDefaultAmountForCurrentUnit() {
        switch UserSettings.bottleVolumeDisplayUnit {
        case .milliliters:
            amountInDisplayUnits = 120
        case .fluidOuncesUS:
            amountInDisplayUnits = 4
        }
    }

    private func applyVolumePreset(index: Int) {
        guard volumePresetValuesDisplay.indices.contains(index) else { return }
        amountInDisplayUnits = volumePresetValuesDisplay[index]
        selectedVolumeChipIndex = index
        clampAmountDisplay()
        updateAmountLabels()
        refreshVolumeChipStyles()
        AppHaptics.superLight()
    }

    @objc private func amountMinusTapped() {
        shiftAmount(by: -amountFineStepSigned())
    }

    @objc private func amountPlusTapped() {
        shiftAmount(by: amountFineStepSigned())
    }

    private func amountFineStepSigned() -> Double {
        switch UserSettings.bottleVolumeDisplayUnit {
        case .milliliters:
            return 10
        case .fluidOuncesUS:
            return 0.25
        }
    }

    private func shiftAmount(by deltaDisplay: Double) {
        guard deltaDisplay != 0 else { return }
        amountInDisplayUnits += deltaDisplay
        clampAmountDisplay()
        selectedVolumeChipIndex = nil
        updateAmountLabels()
        refreshVolumeChipStyles()
        AppHaptics.light()
    }

    private func clampAmountDisplay() {
        let u = UserSettings.bottleVolumeDisplayUnit
        var ml = u.canonicalVolumeML(fromDisplayedUserValue: amountInDisplayUnits)
        ml = max(15, min(400, ml))
        switch u {
        case .milliliters:
            amountInDisplayUnits = ml
        case .fluidOuncesUS:
            amountInDisplayUnits =
                Measurement(value: ml, unit: UnitVolume.milliliters)
                .converted(to: UnitVolume.fluidOunces).value
        }
    }

    private func currentVolumeML() -> Double {
        UserSettings.bottleVolumeDisplayUnit
            .canonicalVolumeML(fromDisplayedUserValue: amountInDisplayUnits)
    }

    private func updateAmountLabels() {
        let u = UserSettings.bottleVolumeDisplayUnit
        amountHeroLabel.text = u.format(volumeML: currentVolumeML())
    }

    private func selectNearestVolumeChipOrNone(toleranceRatio: Double = 0.04) {
        guard !volumePresetValuesDisplay.isEmpty else {
            selectedVolumeChipIndex = nil
            return
        }
        var bestIdx: Int?
        var bestDiff = Double.greatestFiniteMagnitude
        for (i, v) in volumePresetValuesDisplay.enumerated() {
            let d = abs(v - amountInDisplayUnits)
            let scale = max(abs(amountInDisplayUnits), 1)
            if d < bestDiff, d <= scale * toleranceRatio {
                bestDiff = d
                bestIdx = i
            }
        }
        selectedVolumeChipIndex = bestIdx
    }

    private func refreshVolumeChipStyles() {
        let accent = UserSettings.accentColor.uiColor
        for (idx, btn) in volumeChipButtons.enumerated() {
            let sel = selectedVolumeChipIndex == idx
            btn.layer.cornerRadius = 14
            btn.layer.borderWidth = 2
            let chipBg =
                sel ? accent.withAlphaComponent(0.25) : UIColor.secondarySystemGroupedBackground
            btn.layer.borderColor =
                sel ? accent.cgColor : UIColor.separator.cgColor
            var cfg = btn.configuration ?? .plain()
            cfg.baseForegroundColor = sel ? accent : .label
            cfg.background.backgroundColor = chipBg
            cfg.background.cornerRadius = 14
            btn.configuration = cfg
        }
    }

    private func onFeedingPrefsChanged() {
        let newU = UserSettings.bottleVolumeDisplayUnit
        let prevRaw = lastVolumeUnitRaw
        defer { lastVolumeUnitRaw = newU.rawValue }

        if prevRaw != newU.rawValue,
            let prev = BottleVolumeDisplayUnit(rawValue: prevRaw)
        {
            let ml = prev.canonicalVolumeML(fromDisplayedUserValue: amountInDisplayUnits)
            switch newU {
            case .milliliters:
                amountInDisplayUnits = ml
            case .fluidOuncesUS:
                amountInDisplayUnits =
                    Measurement(value: ml, unit: UnitVolume.milliliters)
                    .converted(to: UnitVolume.fluidOunces).value
            }
            clampAmountDisplay()
            rebuildVolumePresetButtons()
            selectNearestVolumeChipOrNone()
        }

        applyAccentHighlight()
        updateAmountLabels()
    }

    // MARK: - Save

    private func saveTapped() {
        clampFedAt()
        datePicker.maximumDate = Date()
        refreshFedAtPickersFromFedAt()
        clampAmountDisplay()

        let ml =
            UserSettings.bottleVolumeDisplayUnit
            .canonicalVolumeML(fromDisplayedUserValue: amountInDisplayUnits)
        guard ml > 0 else {
            shake(amountHeroRow)
            return
        }

        guard fedAt <= Date(), fedAt.timeIntervalSinceNow > -86400 * 400 else {
            shake(fedAtPickersRow)
            return
        }

        let liquid = BottleLiquidKind.breastMilk

        let detail = FeedingDetail(
            startTime: fedAt,
            endTime: fedAt,
            leftBreastDuration: 0,
            rightBreastDuration: 0,
            startingSide: .left,
            currentSide: .left,
            sessionKind: .bottle,
            bottleVolumeML: ml,
            bottleLiquidKind: liquid
        )

        let log = BabyLog(
            type: .feeding,
            startDate: fedAt,
            endDate: fedAt,
            notes: nil,
            feedingDetail: detail,
            diaperDetail: nil
        )

        AppHaptics.success()
        lastVolumeUnitRaw = UserSettings.bottleVolumeDisplayUnit.rawValue
        onSave?(log)
    }

    private func shake(_ target: UIView) {
        AppHaptics.light()
        let anim = CABasicAnimation(keyPath: "position")
        anim.duration = 0.06
        anim.repeatCount = 3
        anim.autoreverses = true
        anim.fromValue = NSValue(cgPoint: CGPoint(x: target.layer.position.x - 6, y: target.layer.position.y))
        anim.toValue = NSValue(cgPoint: CGPoint(x: target.layer.position.x + 6, y: target.layer.position.y))
        target.layer.add(anim, forKey: "shake")
    }
}


