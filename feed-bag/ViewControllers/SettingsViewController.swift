//
//  SettingsViewController.swift
//  feed-bag
//

import UIKit

private enum SettingsSection: Int, CaseIterable {
    case statistics
    case feeding
    case appearance
    case liveActivity
    case developer

    var title: String {
        switch self {
        case .appearance: return "Appearance"
        case .statistics: return "Statistics"
        case .feeding: return "Feeding"
        case .liveActivity: return "Lock Screen"
        case .developer: return "Developer"
        }
    }

    var showsFooter: Bool {
        switch self {
        case .appearance, .statistics: return false
        case .feeding, .liveActivity, .developer: return true
        }
    }

    var footerText: String? {
        switch self {
        case .appearance, .statistics:
            return nil
        case .feeding:
            return "Feeding setup controls the default timer vs bottle screen, widget shortcuts, and how fluid measurements appear in the log and dashboards."
        case .liveActivity:
            return "Add the Feed Bag widget on your Lock Screen for time since last feed. While feeding, a Live Activity shows the timer. Refresh updates the widget if it looks stale."
        case .developer:
            return "Sample entries for testing."
        }
    }

    /// Leading SF Symbol in the row (left of the title).
    var rowLeadingSymbolName: String {
        switch self {
        case .appearance: return "paintpalette.fill"
        case .statistics: return "chart.bar.fill"
        case .feeding: return "bottle.fill"
        case .liveActivity: return "dot.radiowaves.left.and.right"
        case .developer: return "ladybug.fill"
        }
    }

}

final class SettingsViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegate {

    private var collectionView: UICollectionView!

    /// Must be created before any cell dequeue — not `lazy` (first access would be inside `cellForItemAt`).
    private var headerRegistration: UICollectionView.SupplementaryRegistration<UICollectionViewListCell>!
    private var footerRegistration: UICollectionView.SupplementaryRegistration<UICollectionViewListCell>!
    /// Rows that use `SettingsRowCell` are addressed by section + item (`feeding` uses two items).
    private var rowCellRegistration: UICollectionView.CellRegistration<SettingsRowCell, IndexPath>!
    private var accentPickerRegistration: UICollectionView.CellRegistration<SettingsAccentPickerCell, Void>!

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Settings"
        view.backgroundColor = .systemGroupedBackground
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .close, target: self, action: #selector(close))

        headerRegistration = UICollectionView.SupplementaryRegistration<
            UICollectionViewListCell
        >(elementKind: UICollectionView.elementKindSectionHeader) { supplementaryView, _, indexPath in
            guard let section = SettingsSection(rawValue: indexPath.section) else { return }
            var configuration = supplementaryView.defaultContentConfiguration()
            configuration.text = section.title.uppercased()
            configuration.textProperties.font = .preferredFont(forTextStyle: .footnote)
            configuration.textProperties.color = .secondaryLabel
            supplementaryView.contentConfiguration = configuration
        }

        footerRegistration = UICollectionView.SupplementaryRegistration<
            UICollectionViewListCell
        >(elementKind: UICollectionView.elementKindSectionFooter) { supplementaryView, _, indexPath in
            guard let section = SettingsSection(rawValue: indexPath.section),
                let text = section.footerText
            else { return }
            var configuration = supplementaryView.defaultContentConfiguration()
            configuration.text = text
            configuration.textProperties.font = .preferredFont(forTextStyle: .footnote)
            configuration.textProperties.color = .secondaryLabel
            configuration.textProperties.alignment = .center
            configuration.textProperties.numberOfLines = 0
            supplementaryView.contentConfiguration = configuration
        }

        rowCellRegistration = UICollectionView.CellRegistration<SettingsRowCell, IndexPath> {
            [weak self] cell, _, indexPath in
            guard let self else { return }
            let tint = UserSettings.accentColor.uiColor
            switch SettingsSection(rawValue: indexPath.section) {
            case .liveActivity:
                let s = SettingsSection.liveActivity
                cell.configureRestore(
                    title: "Widget & Live Activity",
                    buttonTitle: "Refresh",
                    symbolName: s.rowLeadingSymbolName,
                    symbolTint: tint,
                    action: UIAction { [weak self] _ in
                        self?.restoreIdleTapped()
                    })
            case .developer:
                let s = SettingsSection.developer
                cell.configureDebug(
                    title: "Sample data",
                    isOn: UserSettings.debugDataEnabled,
                    symbolName: s.rowLeadingSymbolName,
                    symbolTint: tint,
                    action: UIAction { action in
                        guard let sw = action.sender as? UISwitch else { return }
                        UserSettings.debugDataEnabled = sw.isOn
                        LogStore.shared.applyDebugSampleData(enabled: sw.isOn)
                    })
            case .appearance:
                cell.configureChoiceMenu(
                    title: "List Style",
                    symbolName: "list.bullet.rectangle",
                    symbolTint: tint,
                    choiceSummary: Self.logListStyleSummary(UserSettings.logListStyle),
                    menu: Self.makeLogListStyleMenu { [weak self] style in
                        UserSettings.logListStyle = style
                        self?.collectionView.reloadSections(
                            IndexSet(integer: SettingsSection.appearance.rawValue))
                    })
            case .statistics:
                let s = SettingsSection.statistics
                cell.configureDisclosure(
                    title: "Statistics",
                    symbolName: s.rowLeadingSymbolName,
                    symbolTint: tint)
            case .feeding:
                if indexPath.item == 0 {
                    cell.configureChoiceMenu(
                        title: "Feeding Method",
                        symbolName: "drop.fill",
                        symbolTint: tint,
                        choiceSummary: Self.feedingMixModeSummary(
                            UserSettings.feedingMixMode),
                        menu: Self.makeFeedingMixModeMenu { [weak self] mode in
                            UserSettings.feedingMixMode = mode
                            self?.collectionView.reloadSections(
                                IndexSet(integer: SettingsSection.feeding.rawValue))
                        })
                } else {
                    cell.configureChoiceMenu(
                        title: "Fluid Measurements",
                        symbolName: "lines.measurement.horizontal",
                        symbolTint: tint,
                        choiceSummary: Self.bottleVolumeUnitSummary(
                            UserSettings.bottleVolumeDisplayUnit),
                        menu: Self.makeBottleVolumeUnitMenu { [weak self] unit in
                            UserSettings.bottleVolumeDisplayUnit = unit
                            self?.collectionView.reloadSections(
                                IndexSet(integer: SettingsSection.feeding.rawValue))
                        })
                }
            case nil:
                break
            }
        }

        accentPickerRegistration = UICollectionView.CellRegistration<SettingsAccentPickerCell, Void> {
            [weak self] cell, _, _ in
            let s = SettingsSection.appearance
            cell.configure(
                selected: UserSettings.accentColor,
                symbolName: s.rowLeadingSymbolName,
                symbolTint: UserSettings.accentColor.uiColor,
                onSelect: { choice in
                    UserSettings.accentColor = choice
                    self?.collectionView.reloadData()
                })
        }

        let layout = UICollectionViewCompositionalLayout { sectionIndex, layoutEnvironment in
            var listConfiguration = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
            listConfiguration.headerMode = .supplementary
            if let section = SettingsSection(rawValue: sectionIndex) {
                listConfiguration.footerMode = section.showsFooter ? .supplementary : .none
            } else {
                listConfiguration.footerMode = .none
            }
            return NSCollectionLayoutSection.list(
                using: listConfiguration, layoutEnvironment: layoutEnvironment)
        }

        collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.backgroundColor = .systemGroupedBackground
        collectionView.dataSource = self
        collectionView.delegate = self
        view.addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: view.topAnchor),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    // MARK: - UICollectionViewDataSource

    func numberOfSections(in collectionView: UICollectionView) -> Int {
        SettingsSection.allCases.count
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        if section == SettingsSection.feeding.rawValue { return 2 }
        if section == SettingsSection.appearance.rawValue { return 2 }
        return 1
    }

    func collectionView(
        _ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        if indexPath.section == SettingsSection.appearance.rawValue, indexPath.item == 0 {
            return collectionView.dequeueConfiguredReusableCell(
                using: accentPickerRegistration, for: indexPath, item: ())
        }
        return collectionView.dequeueConfiguredReusableCell(
            using: rowCellRegistration, for: indexPath, item: indexPath)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        guard indexPath.section == SettingsSection.statistics.rawValue else { return }
        let vc = DashboardViewController()
        navigationController?.pushViewController(vc, animated: true)
    }

    func collectionView(
        _ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String,
        at indexPath: IndexPath
    ) -> UICollectionReusableView {
        switch kind {
        case UICollectionView.elementKindSectionHeader:
            return collectionView.dequeueConfiguredReusableSupplementary(
                using: headerRegistration, for: indexPath)
        case UICollectionView.elementKindSectionFooter:
            return collectionView.dequeueConfiguredReusableSupplementary(
                using: footerRegistration, for: indexPath)
        default:
            preconditionFailure("unexpected supplementary kind \(kind)")
        }
    }

    @objc private func close() {
        dismiss(animated: true)
    }

    private static func feedingMixModeSummary(_ mode: FeedingMixMode) -> String {
        switch mode {
        case .exclusiveBreast: return "Breast only"
        case .exclusiveBottle: return "Bottle only"
        case .mixed: return "Breast & bottle"
        }
    }

    private static func bottleVolumeUnitSummary(_ unit: BottleVolumeDisplayUnit) -> String {
        switch unit {
        case .milliliters: return "Milliliters"
        case .fluidOuncesUS: return "US fluid oz"
        }
    }

    private static func makeFeedingMixModeMenu(didPick: @escaping (FeedingMixMode) -> Void) -> UIMenu {
        let current = UserSettings.feedingMixMode
        let actions = FeedingMixMode.allCases.map { mode -> UIAction in
            UIAction(
                title: feedingMixModeSummary(mode),
                state: mode == current ? .on : .off
            ) { _ in
                didPick(mode)
            }
        }
        return UIMenu(children: actions)
    }

    private static func logListStyleSummary(_ style: LogListStyle) -> String {
        style.displayName
    }

    private static func makeLogListStyleMenu(
        didPick: @escaping (LogListStyle) -> Void
    ) -> UIMenu {
        let current = UserSettings.logListStyle
        let actions = LogListStyle.allCases.map { style -> UIAction in
            UIAction(
                title: style.displayName,
                state: style == current ? .on : .off
            ) { _ in
                didPick(style)
            }
        }
        return UIMenu(children: actions)
    }

    private static func makeBottleVolumeUnitMenu(
        didPick: @escaping (BottleVolumeDisplayUnit) -> Void
    ) -> UIMenu {
        let current = UserSettings.bottleVolumeDisplayUnit
        let actions = BottleVolumeDisplayUnit.allCases.map { unit -> UIAction in
            UIAction(
                title: bottleVolumeUnitSummary(unit),
                state: unit == current ? .on : .off
            ) { _ in
                didPick(unit)
            }
        }
        return UIMenu(children: actions)
    }

    private func restoreIdleTapped() {
        Task { @MainActor in
            let outcome = await LiveActivityManager.shared.restoreIdleLiveActivityAfterUserDismissed()
            switch outcome {
            case .restored:
                HapticsHelper.lightHaptic()
            case .liveActivitiesDisabled:
                presentSimpleAlert(
                    title: "Live Activities Off",
                    message:
                        "Turn on Live Activities for Feed Bag in Settings to show the feeding timer on the Lock Screen while a session is active. The Lock Screen widget still works for time since last feed."
                )
            case .alreadyHasLiveActivity:
                presentSimpleAlert(
                    title: "Already Showing",
                    message:
                        "A feeding Live Activity is already active. Finish or dismiss it from the Lock Screen before starting another."
                )
            case .requestFailed:
                presentSimpleAlert(
                    title: "Couldn’t Refresh",
                    message: "Something went wrong. Try again in a moment.")
            }
        }
    }

    private func presentSimpleAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

// MARK: - List row metrics

private enum SettingsListRowLayout {
    /// Matches default inset-grouped list row height for a single `body` line.
    static var minimumRowHeight: CGFloat {
        UIFontMetrics(forTextStyle: .body).scaledValue(for: 44)
    }

    static func activateStandardRowConstraints(row: UIView, in contentView: UIView) {
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: contentView.layoutMarginsGuide.topAnchor),
            row.bottomAnchor.constraint(equalTo: contentView.layoutMarginsGuide.bottomAnchor),
            row.leadingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.leadingAnchor),
            row.trailingAnchor.constraint(equalTo: contentView.layoutMarginsGuide.trailingAnchor),
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: minimumRowHeight),
        ])
    }
}

// MARK: - Settings row icon

private enum SettingsRowIconMetrics {
    static let sideLength: CGFloat = 22
    static let symbolPointSize: CGFloat = 15
}

// MARK: - SettingsRowCell

private final class SettingsRowCell: UICollectionViewListCell {

    private let iconImageView: UIImageView = {
        let iv = UIImageView()
        iv.contentMode = .scaleAspectFit
        iv.translatesAutoresizingMaskIntoConstraints = false
        iv.isAccessibilityElement = false
        iv.setContentHuggingPriority(.required, for: .horizontal)
        iv.setContentCompressionResistancePriority(.required, for: .horizontal)
        return iv
    }()

    private let titleLabel: UILabel = {
        let l = UILabel()
        l.font = .preferredFont(forTextStyle: .body)
        l.textColor = .label
        l.setContentHuggingPriority(.defaultLow, for: .horizontal)
        l.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return l
    }()

    private let restoreButton: UIButton = {
        let b = UIButton(type: .system)
        b.titleLabel?.font = .preferredFont(forTextStyle: .body)
        b.setContentHuggingPriority(.required, for: .horizontal)
        b.setContentCompressionResistancePriority(.required, for: .horizontal)
        return b
    }()

    private let debugSwitch: UISwitch = {
        let s = UISwitch()
        s.setContentHuggingPriority(.required, for: .horizontal)
        return s
    }()

    private let choiceMenuButton: UIButton = {
        let b = UIButton(type: .system)
        b.titleLabel?.font = .preferredFont(forTextStyle: .body)
        b.titleLabel?.textAlignment = .right
        b.titleLabel?.lineBreakMode = .byTruncatingTail
        b.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        b.setContentCompressionResistancePriority(.required, for: .horizontal)
        b.showsMenuAsPrimaryAction = true
        return b
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentConfiguration = nil
        let trailing = UIStackView(arrangedSubviews: [restoreButton, debugSwitch, choiceMenuButton])
        trailing.spacing = 8
        trailing.alignment = .center
        let row = UIStackView(arrangedSubviews: [iconImageView, titleLabel, trailing])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(row)
        NSLayoutConstraint.activate([
            iconImageView.widthAnchor.constraint(equalToConstant: SettingsRowIconMetrics.sideLength),
            iconImageView.heightAnchor.constraint(equalToConstant: SettingsRowIconMetrics.sideLength),
        ])
        SettingsListRowLayout.activateStandardRowConstraints(row: row, in: contentView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func updateConfiguration(using state: UICellConfigurationState) {
        super.updateConfiguration(using: state)
        // Explicit fill so rows read clearly on `systemGroupedBackground` (list defaults were matching our section tint).
        var bg: UIBackgroundConfiguration
        if #available(iOS 18.0, *) {
            bg = UIBackgroundConfiguration.listCell()
        } else {
            bg = UIBackgroundConfiguration.listGroupedCell()
        }
        bg.backgroundColor = .secondarySystemGroupedBackground
        backgroundConfiguration = bg.updated(for: state)
    }

    func configureRestore(
        title: String,
        buttonTitle: String,
        symbolName: String,
        symbolTint: UIColor,
        action: UIAction
    ) {
        applyRowIcon(symbolName: symbolName, tint: symbolTint)
        titleLabel.text = title
        restoreButton.isHidden = false
        debugSwitch.isHidden = true
        choiceMenuButton.isHidden = true
        restoreButton.removeTarget(nil, action: nil, for: .allEvents)
        restoreButton.addAction(action, for: .touchUpInside)
        restoreButton.setTitle(buttonTitle, for: .normal)
        accessories = []
    }

    func configureDebug(
        title: String,
        isOn: Bool,
        symbolName: String,
        symbolTint: UIColor,
        action: UIAction
    ) {
        applyRowIcon(symbolName: symbolName, tint: symbolTint)
        titleLabel.text = title
        restoreButton.isHidden = true
        debugSwitch.isHidden = false
        choiceMenuButton.isHidden = true
        restoreButton.removeTarget(nil, action: nil, for: .allEvents)
        debugSwitch.removeTarget(nil, action: nil, for: .valueChanged)
        debugSwitch.isOn = isOn
        debugSwitch.addAction(action, for: .valueChanged)
        accessories = []
    }

    func configureDisclosure(title: String, symbolName: String, symbolTint: UIColor) {
        applyRowIcon(symbolName: symbolName, tint: symbolTint)
        titleLabel.text = title
        restoreButton.isHidden = true
        debugSwitch.isHidden = true
        choiceMenuButton.isHidden = true
        restoreButton.removeTarget(nil, action: nil, for: .allEvents)
        accessories = [.disclosureIndicator()]
    }

    func configureChoiceMenu(
        title: String,
        symbolName: String,
        symbolTint: UIColor,
        choiceSummary: String,
        menu: UIMenu
    ) {
        applyRowIcon(symbolName: symbolName, tint: symbolTint)
        titleLabel.text = title
        restoreButton.isHidden = true
        debugSwitch.isHidden = true
        restoreButton.removeTarget(nil, action: nil, for: .allEvents)
        choiceMenuButton.isHidden = false
        choiceMenuButton.menu = menu
        choiceMenuButton.setTitle(choiceSummary, for: .normal)
        choiceMenuButton.accessibilityLabel = "\(title), \(choiceSummary)"
        accessories = []
    }

    private func applyRowIcon(symbolName: String, tint: UIColor) {
        let sym = UIImage.SymbolConfiguration(
            pointSize: SettingsRowIconMetrics.symbolPointSize,
            weight: .semibold)
        iconImageView.image = UIImage(systemName: symbolName, withConfiguration: sym)
        iconImageView.tintColor = tint
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        restoreButton.removeTarget(nil, action: nil, for: .allEvents)
        debugSwitch.removeTarget(nil, action: nil, for: .valueChanged)
        choiceMenuButton.menu = nil
        accessories = []
    }
}

// MARK: - Accent picker

private final class SettingsAccentPickerCell: UICollectionViewListCell {

    private var onSelect: ((AppAccentColor) -> Void)?
    private var selectedAccent: AppAccentColor = .blue

    private let iconImageView: UIImageView = {
        let iv = UIImageView()
        iv.contentMode = .scaleAspectFit
        iv.translatesAutoresizingMaskIntoConstraints = false
        iv.isAccessibilityElement = false
        iv.setContentHuggingPriority(.required, for: .horizontal)
        iv.setContentCompressionResistancePriority(.required, for: .horizontal)
        return iv
    }()

    private let tintLabel: UILabel = {
        let l = UILabel()
        l.text = "Tint"
        l.font = .preferredFont(forTextStyle: .body)
        l.textColor = .label
        l.setContentHuggingPriority(.defaultLow, for: .horizontal)
        l.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        l.isAccessibilityElement = false
        return l
    }()

    private let menuButton: UIButton = {
        let b = UIButton(type: .system)
        b.titleLabel?.font = .preferredFont(forTextStyle: .body)
        b.showsMenuAsPrimaryAction = true
        b.setContentHuggingPriority(.required, for: .horizontal)
        b.setContentCompressionResistancePriority(.required, for: .horizontal)
        return b
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentConfiguration = nil

        let row = UIStackView(arrangedSubviews: [iconImageView, tintLabel, menuButton])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false

        contentView.addSubview(row)
        NSLayoutConstraint.activate([
            iconImageView.widthAnchor.constraint(equalToConstant: SettingsRowIconMetrics.sideLength),
            iconImageView.heightAnchor.constraint(equalToConstant: SettingsRowIconMetrics.sideLength),
        ])
        SettingsListRowLayout.activateStandardRowConstraints(row: row, in: contentView)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func updateConfiguration(using state: UICellConfigurationState) {
        super.updateConfiguration(using: state)
        var bg: UIBackgroundConfiguration
        if #available(iOS 18.0, *) {
            bg = UIBackgroundConfiguration.listCell()
        } else {
            bg = UIBackgroundConfiguration.listGroupedCell()
        }
        bg.backgroundColor = .secondarySystemGroupedBackground
        backgroundConfiguration = bg.updated(for: state)
    }

    func configure(
        selected: AppAccentColor,
        symbolName: String,
        symbolTint: UIColor,
        onSelect: @escaping (AppAccentColor) -> Void
    ) {
        self.onSelect = onSelect
        selectedAccent = selected
        let sym = UIImage.SymbolConfiguration(
            pointSize: SettingsRowIconMetrics.symbolPointSize,
            weight: .semibold)
        iconImageView.image = UIImage(systemName: symbolName, withConfiguration: sym)
        iconImageView.tintColor = symbolTint
        menuButton.menu = makeTintMenu()
        menuButton.setTitle(selected.displayName, for: .normal)
        menuButton.setImage(nil, for: .normal)
        menuButton.accessibilityLabel = "Tint"
        menuButton.accessibilityValue = selected.displayName
    }

    private func makeTintMenu() -> UIMenu {
        let actions = AppAccentColor.allCases.map { color -> UIAction in
            UIAction(
                title: color.displayName,
                image: nil,
                attributes: [],
                state: color == selectedAccent ? .on : .off
            ) { [weak self] _ in
                guard let self else { return }
                self.selectedAccent = color
                self.onSelect?(color)
            }
        }
        return UIMenu(children: actions)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onSelect = nil
    }
}
