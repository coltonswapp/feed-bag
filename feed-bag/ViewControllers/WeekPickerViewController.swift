//
//  WeekPickerViewController.swift
//  feed-bag
//

import UIKit

final class WeekPickerViewController: UIViewController {

    var onWeekSelected: ((Date) -> Void)?

    private let selectedWeekStart: Date
    private let weeks: [WeekRow]

    private let tableView = UITableView(frame: .zero, style: .insetGrouped)

    struct WeekRow {
        let weekStart: Date
        let hasData: Bool
    }

    private static let rangeFormatter: DateIntervalFormatter = {
        let f = DateIntervalFormatter()
        f.dateStyle = .medium
        f.timeStyle = .none
        return f
    }()

    init(selectedWeekContaining: Date, loggedWeekStarts: Set<Date>) {
        let cal = Calendar.current
        let weekStart: (Date) -> Date = {
            cal.dateInterval(of: .weekOfYear, for: $0)?.start ?? cal.startOfDay(for: $0)
        }
        self.selectedWeekStart = weekStart(selectedWeekContaining)

        // Build 26 weeks back from current week, newest first
        let todayWeekStart = weekStart(Date())
        var rows: [WeekRow] = []
        for offset in 0..<26 {
            guard let ws = cal.date(byAdding: .weekOfYear, value: -offset, to: todayWeekStart) else { continue }
            let hasData = loggedWeekStarts.contains(ws)
            rows.append(WeekRow(weekStart: ws, hasData: hasData))
        }
        self.weeks = rows
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Select Week"
        view.backgroundColor = .systemGroupedBackground

        navigationItem.rightBarButtonItem = UIBarButtonItem(
            systemItem: .cancel,
            primaryAction: UIAction { [weak self] _ in self?.dismiss(animated: true) }
        )

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(WeekPickerCell.self, forCellReuseIdentifier: WeekPickerCell.reuseId)
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 52

        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if let idx = weeks.firstIndex(where: { Calendar.current.isDate($0.weekStart, equalTo: selectedWeekStart, toGranularity: .weekOfYear) }) {
            tableView.scrollToRow(at: IndexPath(row: idx, section: 0), at: .middle, animated: false)
        }
    }

    private func rangeString(for weekStart: Date) -> String {
        let cal = Calendar.current
        guard let interval = cal.dateInterval(of: .weekOfYear, for: weekStart) else {
            return ""
        }
        let endInclusive = interval.end.addingTimeInterval(-1)
        return Self.rangeFormatter.string(from: interval.start, to: endInclusive)
    }
}

extension WeekPickerViewController: UITableViewDataSource {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        weeks.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: WeekPickerCell.reuseId, for: indexPath) as! WeekPickerCell
        let row = weeks[indexPath.row]
        let isSelected = Calendar.current.isDate(row.weekStart, equalTo: selectedWeekStart, toGranularity: .weekOfYear)
        cell.configure(title: rangeString(for: row.weekStart), hasData: row.hasData, isSelected: isSelected)
        return cell
    }
}

extension WeekPickerViewController: UITableViewDelegate {
    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let row = weeks[indexPath.row]
        onWeekSelected?(row.weekStart)
        dismiss(animated: true)
        AppHaptics.superLight()
    }
}

// MARK: - Cell

private final class WeekPickerCell: UITableViewCell {
    static let reuseId = "WeekPickerCell"

    private let titleLabel: UILabel = {
        let l = UILabel()
        l.font = .preferredFont(forTextStyle: .body)
        l.adjustsFontForContentSizeCategory = true
        l.translatesAutoresizingMaskIntoConstraints = false
        return l
    }()

    private let dotView: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.layer.cornerRadius = 4
        v.backgroundColor = .tintColor
        return v
    }()

    private let checkmark: UIImageView = {
        let iv = UIImageView(image: UIImage(systemName: "checkmark"))
        iv.translatesAutoresizingMaskIntoConstraints = false
        iv.tintColor = .tintColor
        iv.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        return iv
    }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        contentView.addSubview(titleLabel)
        contentView.addSubview(dotView)
        contentView.addSubview(checkmark)

        NSLayoutConstraint.activate([
            dotView.widthAnchor.constraint(equalToConstant: 8),
            dotView.heightAnchor.constraint(equalToConstant: 8),
            dotView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            dotView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),

            titleLabel.leadingAnchor.constraint(equalTo: dotView.trailingAnchor, constant: 12),
            titleLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            titleLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 14),
            titleLabel.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -14),

            checkmark.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            checkmark.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            checkmark.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 8),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(title: String, hasData: Bool, isSelected: Bool) {
        titleLabel.text = title
        titleLabel.textColor = isSelected ? .tintColor : .label
        titleLabel.font = isSelected
            ? .preferredFont(forTextStyle: .body).withTraits(.traitBold) ?? .preferredFont(forTextStyle: .body)
            : .preferredFont(forTextStyle: .body)
        dotView.isHidden = !hasData
        dotView.backgroundColor = isSelected ? .tintColor : .secondaryLabel
        checkmark.isHidden = !isSelected
    }
}

private extension UIFont {
    func withTraits(_ traits: UIFontDescriptor.SymbolicTraits) -> UIFont? {
        guard let descriptor = fontDescriptor.withSymbolicTraits(traits) else { return nil }
        return UIFont(descriptor: descriptor, size: 0)
    }
}
