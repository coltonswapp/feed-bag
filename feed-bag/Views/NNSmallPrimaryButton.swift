//
//  NNSmallPrimaryButton.swift
//  feed-bag
//
//  Compact filled button for empty states and secondary actions. UIButton
//  subclass so `menu` / `showsMenuAsPrimaryAction` work like system controls.
//

import UIKit

final class NNSmallPrimaryButton: UIButton {
    private var touchDownTimestamp: TimeInterval?
    private let hapticThreshold: TimeInterval = 0.15

    init(title: String,
         image: UIImage? = nil,
         backgroundColor: UIColor = .tintColor,
         foregroundColor: UIColor = .white) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        clipsToBounds = true

        var cfg = UIButton.Configuration.filled()
        cfg.title = title
        cfg.image = image
        if image != nil {
            semanticContentAttribute = .forceLeftToRight
            cfg.imagePlacement = .leading
            cfg.imagePadding = 6
        }
        cfg.baseForegroundColor = foregroundColor
        cfg.baseBackgroundColor = backgroundColor
        cfg.cornerStyle = .fixed
        cfg.background.cornerRadius = 14
        cfg.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var out = incoming
            out.font = UIFont.bodyM
            return out
        }
        configuration = cfg

        addTarget(self, action: #selector(touchDownAnim), for: .touchDown)
        addTarget(self, action: #selector(touchCancelAnim), for: [.touchDragExit, .touchCancel])
        addTarget(self, action: #selector(touchUpAnim), for: [.touchUpInside, .touchUpOutside])
        addTarget(self, action: #selector(touchDownHaptic), for: .touchDown)
        addTarget(self, action: #selector(touchUpHaptic), for: .touchUpInside)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setTitle(_ title: String) {
        guard var cfg = configuration else { return }
        cfg.title = title
        configuration = cfg
    }

    private var originalBackground: UIColor?

    override func didMoveToSuperview() {
        super.didMoveToSuperview()
        if originalBackground == nil {
            originalBackground = configuration?.baseBackgroundColor
        }
    }

    @objc private func touchDownHaptic() {
        touchDownTimestamp = Date().timeIntervalSince1970
        HapticsHelper.superLightHaptic()
    }

    @objc private func touchUpHaptic() {
        if let ts = touchDownTimestamp {
            let elapsed = Date().timeIntervalSince1970 - ts
            if elapsed > hapticThreshold {
                HapticsHelper.lightHaptic()
            }
        }
        touchDownTimestamp = nil
    }

    @objc private func touchDownAnim() {
        UIView.animate(withDuration: 0.075) {
            self.transform = CGAffineTransform(scaleX: 0.97, y: 0.97)
            if var cfg = self.configuration {
                let base = cfg.baseBackgroundColor ?? self.originalBackground ?? .tintColor
                cfg.baseBackgroundColor = base.nn_smallBtnDarker(by: 15)
                self.configuration = cfg
            }
        }
    }

    @objc private func touchCancelAnim() {
        UIView.animate(withDuration: 0.075) {
            self.transform = .identity
            if var cfg = self.configuration, let orig = self.originalBackground {
                cfg.baseBackgroundColor = orig
                self.configuration = cfg
            }
        }
    }

    @objc private func touchUpAnim() {
        UIView.animate(withDuration: 0.075) {
            self.transform = .identity
            if var cfg = self.configuration, let orig = self.originalBackground {
                cfg.baseBackgroundColor = orig
                self.configuration = cfg
            }
        }
    }
}

private extension UIColor {
    func nn_smallBtnDarker(by percentage: CGFloat = 15.0) -> UIColor {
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
