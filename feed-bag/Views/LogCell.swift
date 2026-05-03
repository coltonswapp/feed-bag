//
//  LogCell.swift
//  feed-bag
//

import UIKit

final class LogCell: UICollectionViewCell {
    static let reuseId = "LogCell"

    private let cardView: UIView = {
        let v = UIView()
        v.translatesAutoresizingMaskIntoConstraints = false
        v.backgroundColor = .secondarySystemGroupedBackground
        v.layer.cornerRadius = 12
        v.clipsToBounds = true
        return v
    }()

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
        l.numberOfLines = 2
        return l
    }()

    /// Which side the session started on (feeding rows only); inline on the time row so row height matches other logs.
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

    /// Separator when both duration and starting-side text appear on the time row.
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

    /// Timestamp · duration · starting side (feeding) on one line — keeps row height uniform vs other log types.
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

    private var mainRowLeadingToCard: NSLayoutConstraint!

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        contentView.backgroundColor = .clear

        contentView.addSubview(cardView)
        cardView.addSubview(noteBar)
        cardView.addSubview(mainRowStack)

        mainRowLeadingToCard = mainRowStack.leadingAnchor.constraint(
            equalTo: cardView.leadingAnchor, constant: 12)

        NSLayoutConstraint.activate([
            cardView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            cardView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            cardView.topAnchor.constraint(equalTo: contentView.topAnchor),
            cardView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            noteBar.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 10),
            noteBar.widthAnchor.constraint(equalToConstant: 3),
            noteBar.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 10),
            noteBar.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -10),

            mainRowLeadingToCard,
            mainRowStack.centerYAnchor.constraint(equalTo: cardView.centerYAnchor),
            mainRowStack.topAnchor.constraint(greaterThanOrEqualTo: cardView.topAnchor, constant: 10),
            mainRowStack.bottomAnchor.constraint(
                lessThanOrEqualTo: cardView.bottomAnchor, constant: -10),
            mainRowStack.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -16),

            typeIconView.widthAnchor.constraint(equalToConstant: 40),
            typeIconView.heightAnchor.constraint(equalToConstant: 40),
        ])

        textColumnStack.setContentHuggingPriority(.defaultLow, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        durationLabel.setContentHuggingPriority(.required, for: .horizontal)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configureInProgressFeed(
        sessionStart: Date, currentSide: BreastSide, startingSide: BreastSide
    ) {
        noteBar.isHidden = true
        mainRowLeadingToCard.constant = 12
        typeIconView.image = Self.icon(for: .feeding)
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
        let showStartingSide = startingSide != currentSide
        bulletBetweenDurationAndStart.isHidden = !(showStartingSide)
        timeDurationBulletLabel.isHidden = false
        cardView.backgroundColor = UIColor.tintColor.withAlphaComponent(0.3)
    }

    func configure(log: BabyLog, showNotePreview: Bool) {
        cardView.backgroundColor = .secondarySystemGroupedBackground
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        timeLabel.text = formatter.string(from: log.startDate)

        let hasNote = log.notes.map { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? false
        noteBar.isHidden = !hasNote
        mainRowLeadingToCard.constant = hasNote ? 18 : 12

        typeIconView.image = Self.icon(for: log.type)

        if hasNote, showNotePreview, let note = log.notes {
            titleLabel.text = String(note.prefix(120))
        } else if log.type == .diaper {
            titleLabel.text = "Diaper"
        } else {
            titleLabel.text = log.displayTitle
        }

        if log.type == .feeding, let started = log.feedingDetail?.startingSide {
            feedingStartLabel.text = started.feedListStartingPhrase
            feedingStartLabel.isHidden = false
        } else {
            feedingStartLabel.text = nil
            feedingStartLabel.isHidden = true
        }

        if let duration = log.formattedDuration {
            durationLabel.text = duration
            durationLabel.isHidden = false
        } else if let diaperText = log.diaperListTrailingText {
            durationLabel.text = diaperText
            durationLabel.isHidden = false
        } else {
            durationLabel.text = nil
            durationLabel.isHidden = true
        }

        let hasDuration = !durationLabel.isHidden
        let hasFeedingStart = !feedingStartLabel.isHidden
        timeDurationBulletLabel.isHidden = !(hasDuration || hasFeedingStart)
        bulletBetweenDurationAndStart.isHidden = !(hasDuration && hasFeedingStart)
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        titleLabel.text = nil
        timeLabel.text = nil
        durationLabel.text = nil
        durationLabel.textColor = .secondaryLabel
        durationLabel.isHidden = true
        timeDurationBulletLabel.isHidden = true
        bulletBetweenDurationAndStart.isHidden = true
        noteBar.isHidden = true
        mainRowLeadingToCard.constant = 12
        typeIconView.image = nil
        feedingStartLabel.text = nil
        feedingStartLabel.isHidden = true
        cardView.backgroundColor = .secondarySystemGroupedBackground
    }

    private static func icon(for type: LogType) -> UIImage? {
        switch type {
        case .feeding: return UIImage(named: "milk-icon")
        case .diaper: return UIImage(named: "toilet-icon")
        case .bath: return UIImage(named: "bath-icon")
        }
    }
}
