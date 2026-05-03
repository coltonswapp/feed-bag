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
        layer.cornerRadius = 14
        clipsToBounds = true
        setTitle(title, for: .normal)
        setTitleColor(foregroundColor, for: .normal)
        titleLabel?.font = .bodyM
        self.backgroundColor = backgroundColor
        setImage(image, for: .normal)
        imageView?.tintColor = foregroundColor
        if image != nil {
            semanticContentAttribute = .forceLeftToRight
            imageEdgeInsets = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 6)
            titleEdgeInsets = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: 0)
        }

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
        setTitle(title, for: .normal)
    }

    private var originalBackground: UIColor?

    override func didMoveToSuperview() {
        super.didMoveToSuperview()
        if originalBackground == nil {
            originalBackground = backgroundColor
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
            self.backgroundColor = self.backgroundColor?.nn_smallBtnDarker(by: 15)
        }
    }

    @objc private func touchCancelAnim() {
        UIView.animate(withDuration: 0.075) {
            self.transform = .identity
            self.backgroundColor = self.originalBackground
        }
    }

    @objc private func touchUpAnim() {
        UIView.animate(withDuration: 0.075) {
            self.transform = .identity
            self.backgroundColor = self.originalBackground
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
