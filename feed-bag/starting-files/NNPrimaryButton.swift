//
//  NNPrimaryButton.swift
//
//  A simple primary button with touchDown/touchUp scale + darken animation
//  and light haptics. Uses system tint color by default so it stays
//  project-agnostic.
//

import UIKit

final class NNPrimaryButton: UIControl {

    // MARK: - Public configuration
    var foregroundColor: UIColor = .white {
        didSet {
            titleLabel.textColor = foregroundColor
            imageView.tintColor = foregroundColor
        }
    }

    // MARK: - UI
    private(set) lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.textAlignment = .center
        label.textColor = foregroundColor
        label.font = .h4
        label.isUserInteractionEnabled = false
        return label
    }()

    private(set) lazy var imageView: UIImageView = {
        let iv = UIImageView()
        iv.translatesAutoresizingMaskIntoConstraints = false
        iv.contentMode = .scaleAspectFit
        iv.tintColor = foregroundColor
        iv.isUserInteractionEnabled = false
        return iv
    }()

    private lazy var stackView: UIStackView = {
        let stack = UIStackView(arrangedSubviews: [imageView, titleLabel])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.spacing = 8
        stack.alignment = .center
        stack.isUserInteractionEnabled = false
        return stack
    }()

    // MARK: - State
    private var originalBackgroundColor: UIColor?
    private var touchDownTimestamp: TimeInterval?
    private let hapticThreshold: TimeInterval = 0.15

    override var isEnabled: Bool {
        didSet {
            guard oldValue != isEnabled else { return }
            UIView.animate(withDuration: 0.3) {
                self.backgroundColor = self.isEnabled ? self.originalBackgroundColor : .systemGray4
                self.titleLabel.textColor = self.isEnabled ? self.foregroundColor : .systemGray2
                self.imageView.tintColor = self.isEnabled ? self.foregroundColor : .systemGray2
            }
        }
    }

    // MARK: - Init
    init(title: String,
         image: UIImage? = nil,
         backgroundColor: UIColor = .tintColor,
         foregroundColor: UIColor = .white) {
        super.init(frame: .zero)
        self.foregroundColor = foregroundColor
        setupAppearance(backgroundColor: backgroundColor)
        setupLayout()
        setupTouchHandling()

        titleLabel.text = title
        imageView.image = image
        imageView.isHidden = (image == nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = 18
    }

    override func didMoveToSuperview() {
        super.didMoveToSuperview()
        originalBackgroundColor = backgroundColor
    }

    // MARK: - Public API
    /// Updates the resting background for buttons that use the app accent (destructive/custom colors unchanged by caller).
    func replaceAccentBackground(_ color: UIColor) {
        originalBackgroundColor = color
        if isEnabled {
            backgroundColor = color
        }
    }

    func setTitle(_ title: String) {
        titleLabel.text = title
    }

    func setImage(_ image: UIImage?) {
        imageView.image = image
        imageView.isHidden = (image == nil)
    }

    // MARK: - Setup
    private func setupAppearance(backgroundColor: UIColor) {
        self.backgroundColor = backgroundColor
        layer.cornerRadius = 18
        clipsToBounds = true
        translatesAutoresizingMaskIntoConstraints = false
    }

    private func setupLayout() {
        addSubview(stackView)
        NSLayoutConstraint.activate([
            stackView.centerXAnchor.constraint(equalTo: centerXAnchor),
            stackView.centerYAnchor.constraint(equalTo: centerYAnchor),
            imageView.heightAnchor.constraint(equalToConstant: 20),
            imageView.widthAnchor.constraint(equalToConstant: 20)
        ])
    }

    private func setupTouchHandling() {
        addTarget(self, action: #selector(handleTouchDown), for: .touchDown)
        addTarget(self, action: #selector(handleTouchDragExit), for: .touchDragExit)
        addTarget(self, action: #selector(handleTouchUpOutside), for: .touchUpOutside)
        addTarget(self, action: #selector(handleTouchUp), for: .touchUpInside)
    }

    // MARK: - Touch handling
    @objc private func handleTouchDown() {
        touchDownTimestamp = Date().timeIntervalSince1970
        HapticsHelper.superLightHaptic()
        animate(.down)
    }

    @objc private func handleTouchDragExit() {
        touchDownTimestamp = nil
        animate(.up)
    }

    @objc private func handleTouchUpOutside() {
        guard !showsMenuAsPrimaryAction else { return }
        touchDownTimestamp = nil
        animate(.up)
    }

    @objc private func handleTouchUp() {
        if let timestamp = touchDownTimestamp {
            let elapsed = Date().timeIntervalSince1970 - timestamp
            if elapsed > hapticThreshold {
                HapticsHelper.lightHaptic()
            }
        }
        animate(.up)
        touchDownTimestamp = nil
    }

    private enum TouchPhase { case down, up }

    private func animate(_ phase: TouchPhase) {
        switch phase {
        case .down:
            UIView.animate(withDuration: 0.075) {
                self.transform = CGAffineTransform(scaleX: 0.97, y: 0.97)
                self.backgroundColor = self.backgroundColor?.nn_darker(by: 15)
            }
        case .up:
            UIView.animate(withDuration: 0.075) {
                self.transform = .identity
                self.backgroundColor = self.originalBackgroundColor
            }
        }
    }
}

// MARK: - UIColor darken helper (namespaced to avoid collisions)
private extension UIColor {
    func nn_darker(by percentage: CGFloat = 15.0) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard getRed(&r, green: &g, blue: &b, alpha: &a) else { return self }
        let delta = -abs(percentage) / 100
        return UIColor(
            red: max(r + delta, 0),
            green: max(g + delta, 0),
            blue: max(b + delta, 0),
            alpha: a
        )
    }
}
