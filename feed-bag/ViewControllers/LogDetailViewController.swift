//
//  LogDetailViewController.swift
//  feed-bag
//

import UIKit

/// View statistics or edit notes for any log type.
final class LogDetailViewController: UIViewController {
    private let log: BabyLog
    private let onSave: (BabyLog) -> Void
    private let onDelete: (() -> Void)?

    private let textView: UITextView = {
        let t = UITextView()
        t.translatesAutoresizingMaskIntoConstraints = false
        t.font = .bodyL
        t.backgroundColor = .systemGray6
        t.layer.cornerRadius = 12
        t.textContainerInset = UIEdgeInsets(top: 12, left: 8, bottom: 12, right: 8)
        return t
    }()

    private let statsLabel: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.font = .bodyM
        l.textColor = .secondaryLabel
        l.numberOfLines = 0
        return l
    }()

    init(log: BabyLog, onSave: @escaping (BabyLog) -> Void, onDelete: (() -> Void)? = nil) {
        self.log = log
        self.onSave = onSave
        self.onDelete = onDelete
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        navigationItem.title = "Details"
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .save, target: self, action: #selector(saveTapped))
        if onDelete != nil {
            navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .trash, target: self, action: #selector(deleteTapped))
        }

        textView.text = log.notes

        if log.type == .feeding, let d = log.feedingDetail {
            let tf = DateFormatter()
            tf.dateStyle = .medium
            tf.timeStyle = .short
            let s: String
            if d.sessionKind == .bottle {
                var lines: [String] = ["Fed: \(tf.string(from: d.startTime))"]
                let u = UserSettings.bottleVolumeDisplayUnit
                if let ml = d.bottleVolumeML, ml > 0 {
                    lines.append("Volume: \(u.format(volumeML: ml))")
                }
                if let k = d.bottleLiquidKind {
                    lines.append("Type: \(k.summaryLabel)")
                }
                s = lines.joined(separator: "\n")
            } else {
                var lines: [String] = ["Started: \(tf.string(from: d.startTime))"]
                if let end = d.endTime {
                    lines.append("Ended: \(tf.string(from: end))")
                }
                func fmt(_ sec: TimeInterval) -> String {
                    let m = Int(sec) / 60
                    let rs = Int(sec) % 60
                    return "\(m)m \(rs)s"
                }
                lines.append("Left: \(fmt(d.leftBreastDuration))")
                lines.append("Right: \(fmt(d.rightBreastDuration))")
                if let total = log.totalFeedingDuration {
                    lines.append("Total: \(fmt(total))")
                }
                s = lines.joined(separator: "\n")
            }
            statsLabel.text = s
        } else {
            statsLabel.text = log.displayTitle
        }

        view.addSubview(statsLabel)
        view.addSubview(textView)

        NSLayoutConstraint.activate([
            statsLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            statsLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            statsLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),

            textView.topAnchor.constraint(equalTo: statsLabel.bottomAnchor, constant: 16),
            textView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            textView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            textView.heightAnchor.constraint(greaterThanOrEqualToConstant: 120),
        ])
    }

    @objc private func saveTapped() {
        var updated = log
        updated.notes = textView.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if updated.notes?.isEmpty == true { updated.notes = nil }
        onSave(updated)
        AppHaptics.success()
        dismiss(animated: true)
    }

    @objc private func deleteTapped() {
        guard let onDelete else { return }
        let sheet = UIAlertController(title: "Delete log?", message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Delete", style: .destructive) { _ in
            onDelete()
            self.dismiss(animated: true)
        })
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        present(sheet, animated: true)
    }
}
