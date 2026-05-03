//
//  ManualFeedingEntrySheets.swift
//  feed-bag
//

import UIKit

// MARK: - Shared presets

enum ManualFeedingDurationPresets {
    static let minutes = [5, 10, 15, 20]
}

// MARK: - Add time: display models

private struct AddTimeRowDisplay: Hashable {
    var title: String
    var value: String
    var isExpanded: Bool
}

// MARK: - Add time: cells

/// Generic expandable row with title, value, and chevron (reused for session start & minutes).
private final class AddTimeExpandableRowCell: UICollectionViewListCell {
    private let titleLabel: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.font = .preferredFont(forTextStyle: .body)
        l.textColor = .label
        return l
    }()

    private let valueLabel: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.font = .preferredFont(forTextStyle: .body)
        l.textColor = .secondaryLabel
        l.textAlignment = .right
        return l
    }()

    private let chevronView: UIImageView = {
        let v = UIImageView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        v.tintColor = .secondaryLabel
        v.setContentHuggingPriority(.required, for: .horizontal)
        return v
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.addSubview(titleLabel)
        contentView.addSubview(valueLabel)
        contentView.addSubview(chevronView)
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            titleLabel.centerYAnchor.constraint(equalTo: contentView.layoutMarginsGuide.centerYAnchor),

            chevronView.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            chevronView.centerYAnchor.constraint(equalTo: contentView.layoutMarginsGuide.centerYAnchor),

            valueLabel.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 8),
            valueLabel.trailingAnchor.constraint(equalTo: chevronView.leadingAnchor, constant: -6),
            valueLabel.centerYAnchor.constraint(equalTo: contentView.layoutMarginsGuide.centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(display: AddTimeRowDisplay) {
        titleLabel.text = display.title
        valueLabel.text = display.value
        chevronView.image = UIImage(systemName: display.isExpanded ? "chevron.up" : "chevron.down")
    }
}

/// Inline date picker cell for session start.
private final class AddTimeInlineDatePickerCell: UICollectionViewListCell {
    private let picker: UIDatePicker = {
        let p = UIDatePicker()
        p.translatesAutoresizingMaskIntoConstraints = false
        p.datePickerMode = .dateAndTime
        p.minuteInterval = 1
        p.preferredDatePickerStyle = .wheels
        return p
    }()

    private var valueChanged: UIAction?

    override init(frame: CGRect) {
        super.init(frame: frame)
        accessories = []
        contentView.addSubview(picker)
        NSLayoutConstraint.activate([
            picker.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            picker.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            picker.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            picker.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(date: Date, minDate: Date?, maxDate: Date?, onChange: @escaping (Date) -> Void) {
        picker.minimumDate = minDate
        picker.maximumDate = maxDate
        picker.date = date
        if let valueChanged { picker.removeAction(valueChanged, for: .valueChanged) }
        let action = UIAction { [weak self] _ in
            guard let self else { return }
            onChange(self.picker.date)
        }
        picker.addAction(action, for: .valueChanged)
        valueChanged = action
    }
}

/// Inline stepper cell with ± buttons flanking a UIPickerView.
private final class AddTimeInlineStepperCell: UICollectionViewListCell, UIPickerViewDelegate, UIPickerViewDataSource {
    static let stepValues = Array(1 ... 20)

    private let decrementButton: UIButton = {
        let b = UIButton(type: .system)
        let config = UIImage.SymbolConfiguration(pointSize: 32, weight: .regular)
        b.setImage(UIImage(systemName: "minus.circle.fill", withConfiguration: config), for: .normal)
        return b
    }()

    private let incrementButton: UIButton = {
        let b = UIButton(type: .system)
        let config = UIImage.SymbolConfiguration(pointSize: 32, weight: .regular)
        b.setImage(UIImage(systemName: "plus.circle.fill", withConfiguration: config), for: .normal)
        return b
    }()

    private let stepPicker: UIPickerView = {
        let p = UIPickerView()
        p.translatesAutoresizingMaskIntoConstraints = false
        return p
    }()

    private var onDecrement: (() -> Void)?
    private var onIncrement: (() -> Void)?
    private var onPickerChanged: ((Int) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        accessories = []
        stepPicker.dataSource = self
        stepPicker.delegate = self

        let row = UIStackView(arrangedSubviews: [decrementButton, stepPicker, incrementButton])
        row.translatesAutoresizingMaskIntoConstraints = false
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 4
        contentView.addSubview(row)

        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -4),
            row.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            stepPicker.heightAnchor.constraint(equalToConstant: 140),
            stepPicker.widthAnchor.constraint(equalToConstant: 88),
        ])

        decrementButton.addAction(UIAction { [weak self] _ in self?.onDecrement?() }, for: .touchUpInside)
        incrementButton.addAction(UIAction { [weak self] _ in self?.onIncrement?() }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(
        selectedRow: Int,
        onDecrement: @escaping () -> Void,
        onIncrement: @escaping () -> Void,
        onPickerChanged: @escaping (Int) -> Void
    ) {
        stepPicker.selectRow(selectedRow, inComponent: 0, animated: false)
        self.onDecrement = onDecrement
        self.onIncrement = onIncrement
        self.onPickerChanged = onPickerChanged
    }

    // MARK: UIPickerViewDataSource / Delegate

    func numberOfComponents(in pickerView: UIPickerView) -> Int { 1 }

    func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int {
        Self.stepValues.count
    }

    func pickerView(_ pickerView: UIPickerView, titleForRow row: Int, forComponent component: Int) -> String? {
        guard row < Self.stepValues.count else { return nil }
        return "\(Self.stepValues[row]) min"
    }

    func pickerView(_ pickerView: UIPickerView, didSelectRow row: Int, inComponent component: Int) {
        onPickerChanged?(Self.stepValues[row])
    }
}

// MARK: - Add time (active session)

/// Sheet to credit extra time during an in-progress feeding.
/// Breast side is fixed from where the user opened the sheet.
final class AddTimeToSessionViewController: UIViewController {
    var onApply: ((BreastSide, TimeInterval, Date) -> Void)?

    private let defaultSide: BreastSide
    private let initialSessionStart: Date

    private var sessionStartDate: Date
    private var sessionStartMinDate: Date?
    private var sessionStartMaxDate: Date?
    private var isSessionStartPickerExpanded = false

    private var totalMinutes = 5
    private let maxTotalMinutes = 240
    private var isMinutesStepperExpanded = false
    /// The currently selected step value (1…20).
    private var stepValue = 5

    private enum Section: Int, CaseIterable { case sessionStart, minutes }

    // MARK: - Collection view

    private var collectionView: UICollectionView!

    private var expandableRowReg: UICollectionView.CellRegistration<AddTimeExpandableRowCell, AddTimeRowDisplay>!
    private var datePickerCellReg: UICollectionView.CellRegistration<AddTimeInlineDatePickerCell, Date>!
    private var stepperCellReg: UICollectionView.CellRegistration<AddTimeInlineStepperCell, Int>!

    private let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .short
        return f
    }()

    // MARK: - Hero minutes label

    private let minutesValueLabel: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.font = UIFont.monospacedDigitSystemFont(ofSize: 48, weight: .bold).rounded()
        l.textColor = .label
        l.textAlignment = .center
        l.text = "5 min"
        return l
    }()

    private let minutesCaptionLabel: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.font = .bodyM
        l.textColor = .secondaryLabel
        l.textAlignment = .center
        l.text = "Minutes to add"
        return l
    }()

    // MARK: - Floating CTA

    private let applyButton: NNPrimaryButton = {
        let b = NNPrimaryButton(title: "Adjust time")
        b.translatesAutoresizingMaskIntoConstraints = false
        return b
    }()

    // MARK: - Init

    init(defaultSide: BreastSide, sessionStart: Date) {
        self.defaultSide = defaultSide
        self.initialSessionStart = sessionStart
        self.sessionStartDate = sessionStart
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appAccentDidChange),
            name: .appAccentColorDidChange,
            object: nil
        )
        view.backgroundColor = .systemGroupedBackground

        navigationItem.title = defaultSide == .left ? "Add time — Left" : "Add time — Right"
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .cancel, target: self, action: #selector(cancelTapped))

        let now = Date()
        sessionStartMaxDate = now
        sessionStartMinDate = Calendar.current.date(byAdding: .day, value: -7, to: now)
        sessionStartDate = min(max(initialSessionStart, sessionStart_minDate), sessionStart_maxDate)

        configureCellRegistrations()
        setupLayout()
        applyButton.addAction(UIAction { [weak self] _ in self?.applyTapped() }, for: .touchUpInside)
        refreshMinutesLabel()
    }

    @objc private func appAccentDidChange() {
        applyButton.replaceAccentBackground(UserSettings.accentColor.uiColor)
    }

    private var sessionStart_minDate: Date {
        sessionStartMinDate ?? initialSessionStart
    }

    private var sessionStart_maxDate: Date {
        sessionStartMaxDate ?? Date()
    }

    // MARK: - Cell registrations

    private func configureCellRegistrations() {
        expandableRowReg = UICollectionView.CellRegistration<AddTimeExpandableRowCell, AddTimeRowDisplay> { cell, _, display in
            cell.configure(display: display)
        }

        datePickerCellReg = UICollectionView.CellRegistration<AddTimeInlineDatePickerCell, Date> {
            [weak self] cell, _, date in
            guard let self else { return }
            cell.configure(date: date, minDate: self.sessionStartMinDate, maxDate: self.sessionStartMaxDate) { [weak self] picked in
                guard let self else { return }
                self.sessionStartDate = picked
                self.collectionView.reloadItems(at: [IndexPath(item: 0, section: Section.sessionStart.rawValue)])
            }
        }

        stepperCellReg = UICollectionView.CellRegistration<AddTimeInlineStepperCell, Int> {
            [weak self] cell, _, selectedRow in
            guard let self else { return }
            cell.configure(
                selectedRow: selectedRow,
                onDecrement: { [weak self] in self?.adjustTotal(delta: -1) },
                onIncrement: { [weak self] in self?.adjustTotal(delta: 1) },
                onPickerChanged: { [weak self] value in
                    guard let self else { return }
                    self.stepValue = value
                })
        }
    }

    // MARK: - Layout

    private func setupLayout() {
        let layout = UICollectionViewCompositionalLayout { _, layoutEnvironment in
            var listConfig = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
            listConfig.backgroundColor = .clear
            listConfig.footerMode = .supplementary
            return NSCollectionLayoutSection.list(using: listConfig, layoutEnvironment: layoutEnvironment)
        }

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.isScrollEnabled = false
        collectionView.dataSource = self
        collectionView.delegate = self

        collectionView.register(
            UICollectionViewListCell.self,
            forSupplementaryViewOfKind: UICollectionView.elementKindSectionFooter,
            withReuseIdentifier: "footer")

        view.addSubview(minutesCaptionLabel)
        view.addSubview(minutesValueLabel)
        view.addSubview(collectionView)
        view.addSubview(applyButton)

        let cvHeight = collectionView.heightAnchor.constraint(equalToConstant: 200)
        cvHeight.priority = .defaultHigh
        self.collectionViewHeightConstraint = cvHeight

        NSLayoutConstraint.activate([
            minutesCaptionLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            minutesCaptionLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),

            minutesValueLabel.topAnchor.constraint(equalTo: minutesCaptionLabel.bottomAnchor, constant: 4),
            minutesValueLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),

            collectionView.topAnchor.constraint(equalTo: minutesValueLabel.bottomAnchor, constant: 16),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            cvHeight,

            applyButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            applyButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            applyButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            applyButton.heightAnchor.constraint(equalToConstant: 55),
        ])
    }

    private var collectionViewHeightConstraint: NSLayoutConstraint?

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let size = collectionView.collectionViewLayout.collectionViewContentSize
        if collectionViewHeightConstraint?.constant != size.height, size.height > 0 {
            collectionViewHeightConstraint?.constant = size.height
        }
    }

    // MARK: - Toggle helpers

    private func toggleSessionStartPicker() {
        let expanding = !isSessionStartPickerExpanded
        isSessionStartPickerExpanded = expanding
        let section = Section.sessionStart.rawValue
        collectionView.performBatchUpdates({
            if expanding {
                collectionView.insertItems(at: [IndexPath(item: 1, section: section)])
            } else {
                collectionView.deleteItems(at: [IndexPath(item: 1, section: section)])
            }
        }, completion: { [weak self] _ in
            guard let self else { return }
            self.collectionView.reloadItems(at: [IndexPath(item: 0, section: section)])
            self.view.setNeedsLayout()
        })
    }

    private func toggleMinutesStepper() {
        let expanding = !isMinutesStepperExpanded
        isMinutesStepperExpanded = expanding
        let section = Section.minutes.rawValue
        collectionView.performBatchUpdates({
            if expanding {
                collectionView.insertItems(at: [IndexPath(item: 1, section: section)])
            } else {
                collectionView.deleteItems(at: [IndexPath(item: 1, section: section)])
            }
        }, completion: { [weak self] _ in
            guard let self else { return }
            self.collectionView.reloadItems(at: [IndexPath(item: 0, section: section)])
            self.view.setNeedsLayout()
        })
    }

    // MARK: - Minutes

    private func refreshMinutesLabel() {
        minutesValueLabel.text = "\(totalMinutes) min"
    }

    private func adjustTotal(delta: Int) {
        let next = totalMinutes + delta * stepValue
        totalMinutes = min(maxTotalMinutes, max(1, next))
        AppHaptics.superLight()
        refreshMinutesLabel()
        collectionView.reloadItems(at: [IndexPath(item: 0, section: Section.minutes.rawValue)])
    }

    // MARK: - Display helpers

    private func sessionStartDisplay() -> AddTimeRowDisplay {
        AddTimeRowDisplay(
            title: "Session start",
            value: timeFormatter.string(from: sessionStartDate),
            isExpanded: isSessionStartPickerExpanded
        )
    }

    private func minutesRowDisplay() -> AddTimeRowDisplay {
        AddTimeRowDisplay(
            title: "Minutes to add",
            value: "\(totalMinutes) min",
            isExpanded: isMinutesStepperExpanded
        )
    }

    /// Index into the step picker for the current `stepValue`.
    private func stepPickerRow() -> Int {
        max(0, stepValue - 1)
    }

    // MARK: - Footer text per section

    private func footerText(for section: Section) -> String? {
        switch section {
        case .sessionStart:
            return "Used for history and Live Activity when you end this session."
        case .minutes:
            return "Use the picker to set the step size, then tap ＋ or − to adjust."
        }
    }

    // MARK: - Actions

    @objc private func cancelTapped() {
        dismiss(animated: true)
    }

    private func applyTapped() {
        guard totalMinutes > 0 else { return }
        let seconds = TimeInterval(totalMinutes * 60)
        onApply?(defaultSide, seconds, sessionStartDate)
        dismiss(animated: true)
    }
}

// MARK: - UICollectionView DataSource / Delegate

extension AddTimeToSessionViewController: UICollectionViewDataSource, UICollectionViewDelegate {
    func numberOfSections(in collectionView: UICollectionView) -> Int {
        Section.allCases.count
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        guard let s = Section(rawValue: section) else { return 0 }
        switch s {
        case .sessionStart: return isSessionStartPickerExpanded ? 2 : 1
        case .minutes:      return isMinutesStepperExpanded ? 2 : 1
        }
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let section = Section(rawValue: indexPath.section) else {
            preconditionFailure("unexpected section \(indexPath.section)")
        }
        switch (section, indexPath.item) {
        case (.sessionStart, 0):
            return collectionView.dequeueConfiguredReusableCell(
                using: expandableRowReg, for: indexPath, item: sessionStartDisplay())
        case (.sessionStart, 1):
            return collectionView.dequeueConfiguredReusableCell(
                using: datePickerCellReg, for: indexPath, item: sessionStartDate)
        case (.minutes, 0):
            return collectionView.dequeueConfiguredReusableCell(
                using: expandableRowReg, for: indexPath, item: minutesRowDisplay())
        case (.minutes, 1):
            return collectionView.dequeueConfiguredReusableCell(
                using: stepperCellReg, for: indexPath, item: stepPickerRow())
        default:
            preconditionFailure("unexpected indexPath \(indexPath)")
        }
    }

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView {
        let footer = collectionView.dequeueReusableSupplementaryView(
            ofKind: kind, withReuseIdentifier: "footer", for: indexPath)
        if let cell = footer as? UICollectionViewListCell,
           let section = Section(rawValue: indexPath.section) {
            var content = UIListContentConfiguration.groupedFooter()
            content.text = footerText(for: section)
            cell.contentConfiguration = content
        }
        return footer
    }

    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
        indexPath.item == 0
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard indexPath.item == 0, let section = Section(rawValue: indexPath.section) else { return }
        collectionView.deselectItem(at: indexPath, animated: true)
        switch section {
        case .sessionStart: toggleSessionStartPicker()
        case .minutes:      toggleMinutesStepper()
        }
    }
}

// MARK: - Quick add past feed (no active session)

final class QuickAddPastFeedingViewController: UIViewController {
    var onSave: ((BreastSide, TimeInterval) -> Void)?

    private var selectedSide: BreastSide
    private var selectedMinutes: Int?
    private var chipButtons: [UIButton] = []

    private let sideControl: UISegmentedControl = {
        let c = UISegmentedControl(items: ["Left", "Right"])
        c.selectedSegmentIndex = 0
        c.translatesAutoresizingMaskIntoConstraints = false
        return c
    }()

    private let chipStack: UIStackView = {
        let s = UIStackView()
        s.translatesAutoresizingMaskIntoConstraints = false
        s.axis = .horizontal
        s.spacing = 8
        s.distribution = .fillEqually
        return s
    }()

    private let caption: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.font = .bodyS
        l.textColor = .secondaryLabel
        l.text = "Logs a feeding that ended now, for the side and duration you choose."
        l.numberOfLines = 0
        return l
    }()

    private let customButton: UIButton = {
        var cfg = UIButton.Configuration.bordered()
        cfg.title = "Custom…"
        let b = UIButton(configuration: cfg)
        b.translatesAutoresizingMaskIntoConstraints = false
        return b
    }()

    private let saveButton: NNPrimaryButton = {
        let b = NNPrimaryButton(title: "Save")
        b.translatesAutoresizingMaskIntoConstraints = false
        b.isEnabled = false
        return b
    }()

    init(defaultSide: BreastSide = .left) {
        self.selectedSide = defaultSide
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(appAccentDidChange),
            name: .appAccentColorDidChange,
            object: nil
        )
        view.backgroundColor = .systemBackground

        navigationItem.title = "Quick add feeding"
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .cancel, target: self, action: #selector(cancelTapped))

        sideControl.selectedSegmentIndex = selectedSide == .left ? 0 : 1
        sideControl.addTarget(self, action: #selector(sideChanged), for: .valueChanged)

        for m in ManualFeedingDurationPresets.minutes {
            let b = chipButton(title: "\(m)m", minutes: m)
            chipButtons.append(b)
            chipStack.addArrangedSubview(b)
        }

        customButton.addAction(UIAction { [weak self] _ in self?.customTapped() }, for: .touchUpInside)
        saveButton.addAction(UIAction { [weak self] _ in self?.saveTapped() }, for: .touchUpInside)

        let root = UIStackView(arrangedSubviews: [
            caption,
            sideControl,
            chipStack,
            customButton,
            saveButton,
        ])
        root.translatesAutoresizingMaskIntoConstraints = false
        root.axis = .vertical
        root.spacing = 16

        view.addSubview(root)
        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            root.leadingAnchor.constraint(equalTo: view.layoutMarginsGuide.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: view.layoutMarginsGuide.trailingAnchor),
            saveButton.heightAnchor.constraint(equalToConstant: 55),
        ])
    }

    @objc private func appAccentDidChange() {
        saveButton.replaceAccentBackground(UserSettings.accentColor.uiColor)
        if let m = selectedMinutes, let sender = chipButtons.first(where: { $0.tag == m }) {
            selectMinutes(m, sender: sender)
        }
    }

    private func chipButton(title: String, minutes: Int) -> UIButton {
        var cfg = UIButton.Configuration.bordered()
        cfg.title = title
        let b = UIButton(configuration: cfg)
        b.tag = minutes
        b.addAction(UIAction { [weak self] _ in
            self?.selectMinutes(minutes, sender: b)
        }, for: .touchUpInside)
        return b
    }

    @objc private func sideChanged() {
        selectedSide = sideControl.selectedSegmentIndex == 0 ? .left : .right
    }

    private func selectMinutes(_ m: Int, sender: UIButton) {
        selectedMinutes = m
        AppHaptics.superLight()
        for b in chipButtons {
            var cfg = b.configuration
            cfg?.baseBackgroundColor =
                b === sender ? UIColor.tintColor.withAlphaComponent(0.2) : .secondarySystemGroupedBackground
            b.configuration = cfg
        }
        saveButton.isEnabled = true
    }

    @objc private func cancelTapped() {
        dismiss(animated: true)
    }

    private func customTapped() {
        let alert = UIAlertController(title: "Minutes", message: "How long was the feeding?", preferredStyle: .alert)
        alert.addTextField { field in
            field.keyboardType = .numberPad
            field.placeholder = "e.g. 12"
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Use", style: .default) { [weak self] _ in
            guard let self, let t = alert.textFields?.first?.text,
                let n = Int(t), n > 0, n <= 240
            else { return }
            self.selectedMinutes = n
            self.saveButton.isEnabled = true
            for b in self.chipButtons {
                var cfg = b.configuration
                cfg?.baseBackgroundColor = .secondarySystemGroupedBackground
                b.configuration = cfg
            }
        })
        present(alert, animated: true)
    }

    private func saveTapped() {
        guard let m = selectedMinutes, m > 0 else { return }
        let seconds = TimeInterval(m * 60)
        sideChanged()
        onSave?(selectedSide, seconds)
        AppHaptics.success()
        dismiss(animated: true)
    }
}
