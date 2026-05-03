//
//  NNEmptyStateView.swift
//  feed-bag
//

import UIKit

private enum NNEmptyStateColors {
    static let accent = UIColor.systemOrange
    static var mutedAccentBackground: UIColor { accent.withAlphaComponent(0.15) }
}

@objc protocol NNEmptyStateViewDelegate: AnyObject {
    func emptyStateViewDidTapActionButton(_ emptyStateView: NNEmptyStateView)
    func emptyStateView(_ emptyStateView: NNEmptyStateView, didTapActionWithTag tag: Int)
    @objc optional func emptyStateViewDidTapSecondaryActionButton(_ emptyStateView: NNEmptyStateView)
}

final class NNEmptyStateView: UIView {
    weak var delegate: NNEmptyStateViewDelegate?

    private lazy var stackView: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.isUserInteractionEnabled = true
        return stack
    }()

    private lazy var iconImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.tintColor = .secondaryLabel
        imageView.isUserInteractionEnabled = false
        imageView.translatesAutoresizingMaskIntoConstraints = false
        return imageView
    }()

    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.font = .h3
        label.textColor = .label
        label.textAlignment = .center
        label.isUserInteractionEnabled = false
        label.numberOfLines = 0
        return label
    }()

    private lazy var subtitleLabel: UILabel = {
        let label = UILabel()
        label.font = .bodyM
        label.textColor = .secondaryLabel
        label.textAlignment = .center
        label.numberOfLines = 0
        label.isUserInteractionEnabled = false
        return label
    }()

    private lazy var buttonStackView: UIStackView = {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 12
        stack.distribution = .fillProportionally
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }()

    private(set) var actionButtons: [NNSmallPrimaryButton] = []

    private lazy var actionButton: NNSmallPrimaryButton = {
        let button = NNSmallPrimaryButton(
            title: "Action",
            backgroundColor: NNEmptyStateColors.mutedAccentBackground,
            foregroundColor: NNEmptyStateColors.accent
        )
        button.addTarget(self, action: #selector(actionButtonTapped), for: .touchUpInside)
        button.tag = 0
        return button
    }()

    private var secondaryActionButton: UIButton?

    init(icon: UIImage?, title: String, subtitle: String, actionButtonTitle: String? = nil, actionButtonMenu: UIMenu? = nil) {
        super.init(frame: .zero)
        setupView()
        configure(icon: icon, title: title, subtitle: subtitle, actionButtonTitle: actionButtonTitle)
        if let menu = actionButtonMenu {
            addMenuToActionButton(menu: menu)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupView() {
        addSubview(stackView)
        stackView.addArrangedSubview(iconImageView)
        stackView.setCustomSpacing(16, after: iconImageView)
        stackView.addArrangedSubview(titleLabel)
        stackView.addArrangedSubview(subtitleLabel)
        stackView.addArrangedSubview(buttonStackView)
        buttonStackView.addArrangedSubview(actionButton)
        stackView.setCustomSpacing(16, after: subtitleLabel)

        isUserInteractionEnabled = true

        NSLayoutConstraint.activate([
            stackView.centerXAnchor.constraint(equalTo: centerXAnchor),
            stackView.centerYAnchor.constraint(equalTo: centerYAnchor),
            stackView.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 32),
            stackView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -32),

            iconImageView.heightAnchor.constraint(equalToConstant: 48),
            iconImageView.widthAnchor.constraint(equalToConstant: 48),

            actionButton.heightAnchor.constraint(equalToConstant: 46),
            buttonStackView.heightAnchor.constraint(equalToConstant: 46),
        ])
    }

    func configure(icon: UIImage?, title: String, subtitle: String, actionButtonTitle: String? = nil) {
        iconImageView.image = icon?.withConfiguration(
            UIImage.SymbolConfiguration(pointSize: 36, weight: .regular)
        )
        titleLabel.text = title
        subtitleLabel.text = subtitle

        if let buttonTitle = actionButtonTitle {
            actionButton.setTitle(buttonTitle)
            actionButton.isHidden = false
        } else {
            actionButton.isHidden = true
        }

        iconImageView.isHidden = (icon == nil)
        buttonStackView.isHidden = actionButton.isHidden && actionButtons.isEmpty
        stackView.setCustomSpacing(iconImageView.isHidden ? 8 : 16, after: iconImageView)
    }

    @objc private func actionButtonTapped() {
        delegate?.emptyStateViewDidTapActionButton(self)
    }

    @objc private func secondaryActionButtonTapped() {
        delegate?.emptyStateViewDidTapSecondaryActionButton?(self)
    }

    func addSecondaryAction(title: String) {
        if let existing = secondaryActionButton {
            existing.setTitle(title, for: .normal)
            existing.isHidden = false
            return
        }

        let button = UIButton(type: .system)
        button.titleLabel?.font = .bodyM
        button.setTitleColor(NNEmptyStateColors.accent, for: .normal)
        button.setTitle(title, for: .normal)
        button.addTarget(self, action: #selector(secondaryActionButtonTapped), for: .touchUpInside)

        stackView.setCustomSpacing(8, after: buttonStackView)
        stackView.addArrangedSubview(button)
        secondaryActionButton = button
    }

    func addMenuToActionButton(menu: UIMenu) {
        actionButton.showsMenuAsPrimaryAction = true
        actionButton.menu = menu
    }

    func addAction(
        title: String,
        backgroundColor: UIColor = NNEmptyStateColors.mutedAccentBackground,
        foregroundColor: UIColor = NNEmptyStateColors.accent,
        tag: Int
    ) {
        let button = NNSmallPrimaryButton(
            title: title,
            backgroundColor: backgroundColor,
            foregroundColor: foregroundColor
        )
        button.addTarget(self, action: #selector(actionButtonWithTagTapped(_:)), for: .touchUpInside)
        button.tag = tag
        actionButtons.append(button)
        buttonStackView.addArrangedSubview(button)
        button.heightAnchor.constraint(equalToConstant: 46).isActive = true
        buttonStackView.isHidden = false
    }

    @objc private func actionButtonWithTagTapped(_ sender: UIButton) {
        delegate?.emptyStateView(self, didTapActionWithTag: sender.tag)
    }
}
