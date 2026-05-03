//
//  DaySummaryCell.swift
//  feed-bag
//

import UIKit

final class DaySummaryCell: UICollectionViewCell {
  static let reuseId = "DaySummaryCell"

  private let cardView: UIView = {
    let v = UIView()
    v.translatesAutoresizingMaskIntoConstraints = false
    v.backgroundColor = .secondarySystemGroupedBackground
    v.layer.cornerRadius = 14
    v.layer.cornerCurve = .continuous
    v.clipsToBounds = true
    return v
  }()

  private let rowStack: UIStackView = {
    let s = UIStackView()
    s.translatesAutoresizingMaskIntoConstraints = false
    s.axis = .horizontal
    s.spacing = 0
    // Equal column widths are enforced with explicit constraints so nested stacks
    // don’t fight intrinsic widths (which showed up as uneven gaps before the chevron).
    s.distribution = .fill
    s.alignment = .top
    return s
  }()

  private let feedingsCol = DaySummaryCell.makeMetricColumn(label: "Feedings")
  private let avgFeedCol = DaySummaryCell.makeMetricColumn(label: "Avg Feed")
  private let betweenCol = DaySummaryCell.makeMetricColumn(label: "Between")
  private let diapersCol = DaySummaryCell.makeMetricColumn(label: "Diapers")

  private let chevron: UIImageView = {
    let iv = UIImageView()
    iv.translatesAutoresizingMaskIntoConstraints = false
    let config = UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
    iv.image = UIImage(systemName: "chevron.right", withConfiguration: config)
    iv.tintColor = .tertiaryLabel
    iv.setContentHuggingPriority(.required, for: .horizontal)
    iv.setContentCompressionResistancePriority(.required, for: .horizontal)
    return iv
  }()

  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = .clear
    contentView.backgroundColor = .clear

    contentView.addSubview(cardView)
    cardView.addSubview(rowStack)
    cardView.addSubview(chevron)

    [
      feedingsCol.column, avgFeedCol.column,
      betweenCol.column, diapersCol.column,
    ].forEach { rowStack.addArrangedSubview($0) }

    NSLayoutConstraint.activate([
      cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
      cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
      cardView.topAnchor.constraint(equalTo: contentView.topAnchor),
      cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

      rowStack.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 8),
      rowStack.trailingAnchor.constraint(equalTo: chevron.leadingAnchor, constant: -4),
      rowStack.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 14),
      rowStack.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -14),

      chevron.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -12),
      chevron.centerYAnchor.constraint(equalTo: cardView.centerYAnchor),

      feedingsCol.column.widthAnchor.constraint(equalTo: avgFeedCol.column.widthAnchor),
      avgFeedCol.column.widthAnchor.constraint(equalTo: betweenCol.column.widthAnchor),
      betweenCol.column.widthAnchor.constraint(equalTo: diapersCol.column.widthAnchor),
    ])
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  func configure(summary: DayLogSummary) {
    feedingsCol.valueLabel.text = "\(summary.feedingCount)"
    avgFeedCol.valueLabel.setDurationDisplayText(Self.formatOptionalDuration(summary.averageFeedingDuration))
    betweenCol.valueLabel.setDurationDisplayText(Self.formatOptionalDuration(summary.averageTimeBetweenFeedings))
    diapersCol.valueLabel.text = "\(summary.diaperCount)"
  }

  // MARK: - Column builder

  private struct MetricColumn {
    /// Plain wrapper so the horizontal row’s equal-width math isn’t skewed by each column’s intrinsic width.
    let column: UIView
    let valueLabel: UILabel
  }

  private static func makeMetricColumn(label: String) -> MetricColumn {
    let sub = UILabel()
    sub.translatesAutoresizingMaskIntoConstraints = false
    sub.font = .systemFont(ofSize: 11, weight: .medium)
    sub.textColor = .secondaryLabel
    sub.textAlignment = .center
    sub.numberOfLines = 1
    sub.text = label

    let value = UILabel()
    value.translatesAutoresizingMaskIntoConstraints = false
    value.font = .systemFont(ofSize: 18, weight: .bold).rounded()
    value.textColor = .label
    value.textAlignment = .center
    value.numberOfLines = 1
    value.adjustsFontSizeToFitWidth = true
    value.minimumScaleFactor = 0.55
    value.lineBreakMode = .byTruncatingTail
    value.setContentHuggingPriority(.defaultLow, for: .horizontal)
    value.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

    let col = UIStackView(arrangedSubviews: [sub, value])
    col.translatesAutoresizingMaskIntoConstraints = false
    col.axis = .vertical
    col.alignment = .fill
    col.spacing = 3

    let column = UIView()
    column.translatesAutoresizingMaskIntoConstraints = false
    column.addSubview(col)
    NSLayoutConstraint.activate([
      col.topAnchor.constraint(equalTo: column.topAnchor),
      col.leadingAnchor.constraint(equalTo: column.leadingAnchor),
      col.trailingAnchor.constraint(equalTo: column.trailingAnchor),
      col.bottomAnchor.constraint(equalTo: column.bottomAnchor),
    ])
    return MetricColumn(column: column, valueLabel: value)
  }

  // MARK: - Formatting

  /// Hours/minutes or minutes/seconds — never ambiguous `m:s` without units.
  private static func formatDuration(_ interval: TimeInterval) -> String {
    guard interval > 0 else { return "—" }
    let total = Int(interval.rounded())
    let h = total / 3600
    let m = (total % 3600) / 60
    let s = total % 60
    if h > 0 {
      return m > 0 ? "\(h)h \(m)m" : "\(h)h"
    }
    if m > 0 {
      return s > 0 ? "\(m)m \(s)s" : "\(m)m"
    }
    return "\(s)s"
  }

  private static func formatOptionalDuration(_ interval: TimeInterval?) -> String {
    guard let t = interval, t > 0 else { return "—" }
    return formatDuration(t)
  }
}
