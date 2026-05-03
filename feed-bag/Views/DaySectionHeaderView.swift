//
//  DaySectionHeaderView.swift
//  feed-bag
//

import UIKit

final class DaySectionHeaderView: UICollectionReusableView {
    static let reuseId = "DaySectionHeader"

    let titleLabel: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.font = .captionBoldM
        l.textColor = .secondaryLabel
        return l
    }()

    let countLabel: UILabel = {
        let l = UILabel()
        l.translatesAutoresizingMaskIntoConstraints = false
        l.font = .captionBoldM
        l.textColor = .secondaryLabel
        l.textAlignment = .right
        return l
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(titleLabel)
        addSubview(countLabel)
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            countLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            countLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            countLabel.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 8),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(title: String, count: Int?) {
        titleLabel.text = title
        if let count {
            countLabel.isHidden = false
            countLabel.text = "\(count)"
        } else {
            countLabel.isHidden = true
            countLabel.text = nil
        }
    }
}
