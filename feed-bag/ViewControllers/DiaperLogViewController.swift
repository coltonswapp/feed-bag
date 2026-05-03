//
//  DiaperLogViewController.swift
//  feed-bag
//

import UIKit

private struct DiaperTimeRowDisplay: Hashable {
    var timeText: String
    var isExpanded: Bool
}

final class DiaperLogViewController: UIViewController {
    private var selectedType: DiaperType = .wet
    /// Full log timestamp; only the time component is edited via the picker (calendar day is preserved).
    private var eventDate = Date()
    private var isTimePickerExpanded = false

    private let typeStack: UIStackView = {
        let s = UIStackView()
        s.translatesAutoresizingMaskIntoConstraints = false
        s.axis = .horizontal
        s.spacing = 12
        s.distribution = .fillEqually
        s.alignment = .fill
        return s
    }()

    private let wetCard = DiaperTypeCard(title: "Wet")
    private let poopyCard = DiaperTypeCard(title: "Poopy")
    private let bothCard = DiaperTypeCard(title: "Wet & Poopy")

    private var collectionView: UICollectionView!

    private var timeCellRegistration: UICollectionView.CellRegistration<DiaperTimeRowCell, DiaperTimeRowDisplay>!
    private var timePickerCellRegistration: UICollectionView.CellRegistration<DiaperInlineTimePickerCell, Date>!

    private let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f
    }()

    private let saveButton = NNPrimaryButton(title: "Save")

    /// Extra scroll padding above the overlapping save button.
    private let saveButtonContentPadding: CGFloat = 12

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
        view.backgroundColor = .systemGroupedBackground
        title = "Diaper"
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(cancel))

        typeStack.addArrangedSubview(wetCard)
        typeStack.addArrangedSubview(poopyCard)
        typeStack.addArrangedSubview(bothCard)

        wetCard.addAction(UIAction { [weak self] _ in self?.selectType(.wet) }, for: .touchUpInside)
        poopyCard.addAction(UIAction { [weak self] _ in self?.selectType(.dirty) }, for: .touchUpInside)
        bothCard.addAction(UIAction { [weak self] _ in self?.selectType(.both) }, for: .touchUpInside)
        refreshTypeCards()

        timeCellRegistration = UICollectionView.CellRegistration<DiaperTimeRowCell, DiaperTimeRowDisplay> { cell, _, display in
            cell.configure(display: display)
        }

        timePickerCellRegistration = UICollectionView.CellRegistration<DiaperInlineTimePickerCell, Date> {
            [weak self] cell, _, referenceDate in
            guard let self else { return }
            cell.configure(referenceDate: referenceDate) { [weak self] picked in
                guard let self else { return }
                let merged = self.replaceTime(of: self.eventDate, with: picked)
                self.eventDate = min(merged, Date())
                self.collectionView.reloadItems(at: [IndexPath(item: 0, section: 0)])
            }
        }

        let layout = UICollectionViewCompositionalLayout { _, layoutEnvironment in
            var listConfiguration = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
            listConfiguration.backgroundColor = .clear
            return NSCollectionLayoutSection.list(using: listConfiguration, layoutEnvironment: layoutEnvironment)
        }

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .clear
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.allowsMultipleSelection = false

        saveButton.addAction(UIAction { [weak self] _ in self?.save() }, for: .touchUpInside)
        saveButton.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(typeStack)
        view.addSubview(collectionView)
        view.addSubview(saveButton)

        let typeRowHeight: CGFloat = 68

        NSLayoutConstraint.activate([
            typeStack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            typeStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            typeStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            typeStack.heightAnchor.constraint(equalToConstant: typeRowHeight),

            collectionView.topAnchor.constraint(equalTo: typeStack.bottomAnchor, constant: 16),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            saveButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            saveButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            saveButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            saveButton.heightAnchor.constraint(equalToConstant: 55),
        ])
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateCollectionViewInsetsForSaveButtonOverlap()
    }

    private func updateCollectionViewInsetsForSaveButtonOverlap() {
        let saveInCV = collectionView.convert(saveButton.bounds, from: saveButton)
        let overlap = collectionView.bounds.intersection(saveInCV).height
        let baseInset = overlap > 0 ? overlap : (16 + 55)
        let bottomInset = baseInset + saveButtonContentPadding
        if collectionView.contentInset.bottom != bottomInset {
            collectionView.contentInset.bottom = bottomInset
        }
        if collectionView.verticalScrollIndicatorInsets.bottom != bottomInset {
            collectionView.verticalScrollIndicatorInsets.bottom = bottomInset
        }
    }

    private func selectType(_ type: DiaperType) {
        selectedType = type
        refreshTypeCards()
        AppHaptics.light()
    }

    private func refreshTypeCards() {
        wetCard.applyChosen(selectedType == .wet)
        poopyCard.applyChosen(selectedType == .dirty)
        bothCard.applyChosen(selectedType == .both)
    }

    private func timeRowDisplay() -> DiaperTimeRowDisplay {
        DiaperTimeRowDisplay(timeText: formattedTimeString(), isExpanded: isTimePickerExpanded)
    }

    private func formattedTimeString() -> String {
        timeFormatter.string(from: eventDate)
    }

    private func replaceTime(of base: Date, with timeSource: Date) -> Date {
        let cal = Calendar.current
        let t = cal.dateComponents([.hour, .minute, .second], from: timeSource)
        return cal.date(bySettingHour: t.hour ?? 0, minute: t.minute ?? 0, second: t.second ?? 0, of: base) ?? base
    }

    private func toggleTimePickerExpanded() {
        let expanding = !isTimePickerExpanded
        isTimePickerExpanded = expanding
        collectionView.performBatchUpdates({
            if expanding {
                collectionView.insertItems(at: [IndexPath(item: 1, section: 0)])
            } else {
                collectionView.deleteItems(at: [IndexPath(item: 1, section: 0)])
            }
        }, completion: { [weak self] _ in
            self?.collectionView.reloadItems(at: [IndexPath(item: 0, section: 0)])
        })
    }

    @objc private func cancel() {
        dismiss(animated: true)
    }

    @objc private func appAccentDidChange() {
        saveButton.replaceAccentBackground(UserSettings.accentColor.uiColor)
        refreshTypeCards()
    }

    private func save() {
        let log = BabyLog(
            type: .diaper,
            startDate: eventDate,
            endDate: nil,
            notes: nil,
            feedingDetail: nil,
            diaperDetail: DiaperDetail(type: selectedType)
        )
        LogStore.shared.add(log)
        AppHaptics.success()
        dismiss(animated: true)
    }
}

// MARK: - Type cards (feeding-style toggle buttons, shorter)

private final class DiaperTypeCard: UIControl {
    private let titleLabel: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.font = .captionBoldM
        l.textAlignment = .center
        l.numberOfLines = 2
        l.adjustsFontSizeToFitWidth = true
        l.minimumScaleFactor = 0.85
        return l
    }()

    init(title: String) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        titleLabel.text = title
        layer.cornerRadius = 16
        layer.borderWidth = 2

        let wrap = UIStackView(arrangedSubviews: [titleLabel])
        wrap.translatesAutoresizingMaskIntoConstraints = false
        wrap.isUserInteractionEnabled = false
        wrap.alignment = .center

        addSubview(wrap)
        NSLayoutConstraint.activate([
            wrap.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            wrap.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            wrap.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])

        applyChosen(false)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func applyChosen(_ chosen: Bool) {
        if chosen {
            backgroundColor = .tintColor
            layer.borderColor = UIColor.tintColor.cgColor
            titleLabel.textColor = .white.withAlphaComponent(0.95)
        } else {
            backgroundColor = .secondarySystemGroupedBackground
            layer.borderColor = UIColor.separator.cgColor
            titleLabel.textColor = .secondaryLabel
        }
    }
}

// MARK: - UICollectionView

extension DiaperLogViewController: UICollectionViewDataSource, UICollectionViewDelegate {
    func numberOfSections(in collectionView: UICollectionView) -> Int {
        1
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        isTimePickerExpanded ? 2 : 1
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        switch indexPath.item {
        case 0:
            return collectionView.dequeueConfiguredReusableCell(
                using: timeCellRegistration, for: indexPath, item: timeRowDisplay())
        case 1:
            return collectionView.dequeueConfiguredReusableCell(
                using: timePickerCellRegistration, for: indexPath, item: eventDate)
        default:
            preconditionFailure("unexpected indexPath \(indexPath)")
        }
    }

    func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt indexPath: IndexPath) -> Bool {
        indexPath.item == 0
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard indexPath.item == 0 else { return }
        collectionView.deselectItem(at: indexPath, animated: true)
        toggleTimePickerExpanded()
    }
}

// MARK: - Cells

private final class DiaperTimeRowCell: UICollectionViewListCell {
    private let titleLabel: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.font = .preferredFont(forTextStyle: .body)
        l.textColor = .label
        l.text = "Time"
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

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(display: DiaperTimeRowDisplay) {
        valueLabel.text = display.timeText
        chevronView.image = UIImage(systemName: display.isExpanded ? "chevron.up" : "chevron.down")
    }
}

private final class DiaperInlineTimePickerCell: UICollectionViewListCell {
    private let picker: UIDatePicker = {
        let p = UIDatePicker()
        p.translatesAutoresizingMaskIntoConstraints = false
        p.datePickerMode = .time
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

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(referenceDate: Date, onTimeChange: @escaping (Date) -> Void) {
        picker.date = referenceDate
        if let valueChanged {
            picker.removeAction(valueChanged, for: .valueChanged)
        }
        let action = UIAction { _ in
            onTimeChange(self.picker.date)
        }
        picker.addAction(action, for: .valueChanged)
        valueChanged = action
    }
}
