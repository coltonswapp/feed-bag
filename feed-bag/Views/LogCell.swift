//
//  LogCell.swift
//  feed-bag
//

import UIKit

final class LogCell: UICollectionViewListCell {
    static let reuseId = "LogCell"

    static func preferredRowHeight(for style: LogListStyle) -> CGFloat {
        switch style {
        case .grouped: return 60
        case .cards: return 64
        case .compact: return 48
        }
    }

    private static let cardCornerRadius: CGFloat = 12

    private var listStyle: LogListStyle = .grouped
    private var isInProgressFeed = false

    private let noteBar: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.backgroundColor = .systemOrange
        v.layer.cornerRadius = 1.5
        v.clipsToBounds = true
        v.isHidden = true
        return v
    }()

    private let timeLabel: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.font = .bodyS
        l.textColor = .secondaryLabel
        return l
    }()

    private let typeIconView: UIImageView = {
        let iv = UIImageView()
        iv.translatesAutoresizingMaskIntoConstraints = false
        iv.contentMode = .scaleAspectFit
        iv.setContentCompressionResistancePriority(.required, for: .horizontal)
        return iv
    }()

    private let titleLabel: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.font = .systemFont(ofSize: 16, weight: .bold)
        l.textColor = .label
        l.numberOfLines = 1
        l.lineBreakMode = .byTruncatingTail
        return l
    }()

    private let feedingStartLabel: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.font = .captionBoldS
        l.textColor = .tintColor
        l.setContentCompressionResistancePriority(.required, for: .horizontal)
        l.isHidden = true
        return l
    }()

    private let durationLabel: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.font = .captionBoldS
        l.textColor = .secondaryLabel
        l.setContentCompressionResistancePriority(.required, for: .horizontal)
        return l
    }()

    private let timeDurationBulletLabel: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.text = "·"
        l.font = .systemFont(ofSize: 17, weight: .semibold)
        l.textColor = .secondaryLabel
        l.isHidden = true
        return l
    }()

    private let bulletBetweenDurationAndStart: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.text = "·"
        l.font = .systemFont(ofSize: 17, weight: .semibold)
        l.textColor = .secondaryLabel
        l.isHidden = true
        return l
    }()

    private let timeRowTrailingSpacer: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.setContentHuggingPriority(.defaultLow, for: .horizontal)
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return v
    }()

    private lazy var timeDurationRowStack: UIStackView = {
        let s = UIStackView(
            arrangedSubviews: [
                timeLabel, timeDurationBulletLabel, durationLabel, bulletBetweenDurationAndStart,
                feedingStartLabel, timeRowTrailingSpacer,
            ]
        )
        s.translatesAutoresizingMaskIntoConstraints = false
        s.axis = .horizontal
        s.alignment = .firstBaseline
        s.spacing = 3
        return s
    }()

    private lazy var textColumnStack: UIStackView = {
        let s = UIStackView(arrangedSubviews: [timeDurationRowStack, titleLabel])
        s.translatesAutoresizingMaskIntoConstraints = false
        s.axis = .vertical
        s.alignment = .leading
        s.spacing = 3
        return s
    }()

    private lazy var mainRowStack: UIStackView = {
        let s = UIStackView(arrangedSubviews: [typeIconView, textColumnStack])
        s.translatesAutoresizingMaskIntoConstraints = false
        s.axis = .horizontal
        s.alignment = .center
        s.spacing = 6
        return s
    }()

    private var rowHeightConstraint: NSLayoutConstraint!
    private var mainRowLeadingConstraint: NSLayoutConstraint!
    private var iconSideConstraint: NSLayoutConstraint!

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentConfiguration = nil
        backgroundColor = .clear
        preservesSuperviewLayoutMargins = false
        contentView.preservesSuperviewLayoutMargins = false
        contentView.directionalLayoutMargins = .zero
        directionalLayoutMargins = .zero

        contentView.addSubview(noteBar)
        contentView.addSubview(mainRowStack)

        rowHeightConstraint = contentView.heightAnchor.constraint(
            equalToConstant: Self.preferredRowHeight(for: .grouped))
        mainRowLeadingConstraint = mainRowStack.leadingAnchor.constraint(
            equalTo: contentView.leadingAnchor, constant: 16)
        iconSideConstraint = typeIconView.widthAnchor.constraint(equalToConstant: 40)

        NSLayoutConstraint.activate([
            rowHeightConstraint,

            noteBar.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            noteBar.widthAnchor.constraint(equalToConstant: 3),
            noteBar.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8),
            noteBar.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -8),

            mainRowLeadingConstraint,
            mainRowStack.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            mainRowStack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),

            iconSideConstraint,
            typeIconView.heightAnchor.constraint(equalTo: typeIconView.widthAnchor),
        ])

        textColumnStack.setContentHuggingPriority(.defaultLow, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        durationLabel.setContentHuggingPriority(.required, for: .horizontal)

        applyStyle(.grouped)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func updateConfiguration(using state: UICellConfigurationState) {
        super.updateConfiguration(using: state)
        var bg: UIBackgroundConfiguration
        switch listStyle {
        case .grouped, .compact:
            if #available(iOS 18.0, *) {
                bg = UIBackgroundConfiguration.listCell()
            } else {
                bg = UIBackgroundConfiguration.listGroupedCell()
            }
            bg.backgroundColor =
                isInProgressFeed
                ? UIColor.tintColor.withAlphaComponent(0.3)
                : .secondarySystemGroupedBackground
        case .cards:
            bg = UIBackgroundConfiguration.listPlainCell()
            bg.backgroundColor =
                isInProgressFeed
                ? UIColor.tintColor.withAlphaComponent(0.3)
                : .secondarySystemGroupedBackground
            bg.cornerRadius = Self.cardCornerRadius
        }
        backgroundConfiguration = bg.updated(for: state)
    }

    /// Updates style-dependent metrics only — never recreates constraints (stable on reuse).
    private func applyStyle(_ style: LogListStyle) {
        rowHeightConstraint.constant = Self.preferredRowHeight(for: style)
        guard listStyle != style else { return }
        listStyle = style

        switch style {
        case .grouped:
            mainRowLeadingConstraint.constant = 16
            iconSideConstraint.constant = 40
            typeIconView.isHidden = false
            mainRowStack.spacing = 6
            titleLabel.font = .systemFont(ofSize: 16, weight: .bold)
        case .cards:
            mainRowLeadingConstraint.constant = 12
            iconSideConstraint.constant = 40
            typeIconView.isHidden = false
            mainRowStack.spacing = 6
            titleLabel.font = .systemFont(ofSize: 16, weight: .bold)
        case .compact:
            mainRowLeadingConstraint.constant = 16
            iconSideConstraint.constant = 0
            typeIconView.isHidden = true
            mainRowStack.spacing = 0
            titleLabel.font = .preferredFont(forTextStyle: .subheadline).withWeight(.semibold)
        }
    }

    func configureInProgressFeed(
        sessionStart: Date, currentSide: BreastSide, startingSide: BreastSide,
        style: LogListStyle
    ) {
        applyStyle(style)
        isInProgressFeed = true
        noteBar.isHidden = true
        mainRowLeadingConstraint.constant = style == .cards ? 12 : 16
        typeIconView.isHidden = style == .compact
        typeIconView.image = UIImage(named: "milk-icon")

        if startingSide == currentSide {
            feedingStartLabel.text = nil
            feedingStartLabel.isHidden = true
        } else {
            feedingStartLabel.text = startingSide.feedListStartingPhrase
            feedingStartLabel.isHidden = false
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        timeLabel.text = formatter.string(from: sessionStart)
        titleLabel.text = "Feeding"
        durationLabel.text = "In progress · \(currentSide == .left ? "Left" : "Right")"
        durationLabel.textColor = .tintColor
        durationLabel.isHidden = false
        bulletBetweenDurationAndStart.isHidden = startingSide == currentSide
        timeDurationBulletLabel.isHidden = false
        setNeedsUpdateConfiguration()
    }

    func configure(log: BabyLog, showNotePreview: Bool, style: LogListStyle) {
        applyStyle(style)
        isInProgressFeed = false

        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        timeLabel.text = formatter.string(from: log.startDate)

        let hasNote = log.notes.map { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? false
        noteBar.isHidden = !hasNote || style == .compact

        let baseLeading: CGFloat = style == .cards ? 12 : 16
        mainRowLeadingConstraint.constant = (style == .cards && hasNote) ? baseLeading + 6 : baseLeading

        typeIconView.image = Self.icon(for: log)

        let effectiveShowNote = showNotePreview && style != .compact
        if hasNote, effectiveShowNote, let note = log.notes {
            titleLabel.text = String(note.prefix(120))
        } else if log.type == .diaper {
            titleLabel.text = "Diaper"
        } else {
            titleLabel.text = log.displayTitle
        }

        configureDurationLabels(for: log)
        setNeedsUpdateConfiguration()
    }

    private func configureDurationLabels(for log: BabyLog) {
        if log.feedingDetail?.sessionKind == .bottle {
            feedingStartLabel.text = nil
            feedingStartLabel.isHidden = true
            applyTrailingText(
                log.formattedBottleVolume(displayUnit: UserSettings.bottleVolumeDisplayUnit)
                    ?? log.diaperListTrailingText)
        } else if log.type == .feeding, let started = log.feedingDetail?.startingSide {
            feedingStartLabel.text = started.feedListStartingPhrase
            feedingStartLabel.isHidden = false
            applyTrailingText(log.formattedDuration ?? log.diaperListTrailingText)
        } else {
            feedingStartLabel.text = nil
            feedingStartLabel.isHidden = true
            applyTrailingText(log.formattedDuration ?? log.diaperListTrailingText)
        }

        let hasDuration = !durationLabel.isHidden
        let hasFeedingStart = !feedingStartLabel.isHidden
        timeDurationBulletLabel.isHidden = !(hasDuration || hasFeedingStart)
        bulletBetweenDurationAndStart.isHidden = !(hasDuration && hasFeedingStart)
    }

    private func applyTrailingText(_ text: String?) {
        if let text {
            durationLabel.text = text
            durationLabel.textColor = .secondaryLabel
            durationLabel.isHidden = false
        } else {
            durationLabel.text = nil
            durationLabel.isHidden = true
        }
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        isInProgressFeed = false
        titleLabel.text = nil
        timeLabel.text = nil
        durationLabel.text = nil
        durationLabel.textColor = .secondaryLabel
        durationLabel.isHidden = true
        timeDurationBulletLabel.isHidden = true
        bulletBetweenDurationAndStart.isHidden = true
        noteBar.isHidden = true
        typeIconView.image = nil
        feedingStartLabel.text = nil
        feedingStartLabel.isHidden = true
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: Self.preferredRowHeight(for: listStyle))
    }

    override func preferredLayoutAttributesFitting(
        _ layoutAttributes: UICollectionViewLayoutAttributes
    ) -> UICollectionViewLayoutAttributes {
        let attrs = super.preferredLayoutAttributesFitting(layoutAttributes)
        attrs.size.height = Self.preferredRowHeight(for: listStyle)
        return attrs
    }

    private static func icon(for log: BabyLog) -> UIImage? {
        switch log.type {
        case .feeding:
            if log.feedingDetail?.sessionKind == .bottle {
                return UIImage(named: "bottle-icon")
            }
            return UIImage(named: "milk-icon")
        case .diaper: return UIImage(named: "toilet-icon")
        case .bath: return UIImage(named: "bath-icon")
        }
    }
}

private extension UIFont {
    func withWeight(_ weight: UIFont.Weight) -> UIFont {
        let descriptor = fontDescriptor.addingAttributes([
            .traits: [UIFontDescriptor.TraitKey.weight: weight]
        ])
        return UIFont(descriptor: descriptor, size: pointSize)
    }
}
