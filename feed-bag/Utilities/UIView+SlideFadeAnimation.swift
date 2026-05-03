//
//  UIView+SlideFadeAnimation.swift
//  feed-bag
//

import UIKit

extension UIView {

    func animateIn(
        duration: TimeInterval = 0.3,
        slideDistance: CGFloat = 50,
        delay: TimeInterval = 0,
        completion: (() -> Void)? = nil
    ) {
        isHidden = false
        alpha = 0.0
        transform = CGAffineTransform(translationX: 0, y: slideDistance)

        if let superview {
            superview.bringSubviewToFront(self)
        }

        isUserInteractionEnabled = true

        let timing = UICubicTimingParameters(
            controlPoint1: CGPoint(x: 0.34, y: 1.56),
            controlPoint2: CGPoint(x: 0.64, y: 1)
        )
        let animator = UIViewPropertyAnimator(duration: duration, timingParameters: timing)
        animator.addAnimations {
            self.alpha = 1.0
            self.transform = .identity
        }

        if let completion {
            animator.addCompletion { _ in
                completion()
            }
        }

        if delay > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                animator.startAnimation()
            }
        } else {
            animator.startAnimation()
        }
    }

    /// - Parameter hidesWhenFinished: When false, the view stays visible in the hierarchy aside from the animated alpha/transform (use when swapping stack content so the stack doesn’t collapse).
    func animateOut(
        duration: TimeInterval = 0.2,
        slideDistance: CGFloat = 20,
        hidesWhenFinished: Bool = true,
        completion: (() -> Void)? = nil
    ) {
        let animator = UIViewPropertyAnimator(duration: duration, curve: .easeInOut)
        animator.addAnimations {
            self.alpha = 0.0
            self.transform = CGAffineTransform(translationX: 0, y: slideDistance)
        }

        animator.addCompletion { position in
            guard position == .end else { return }
            if hidesWhenFinished {
                self.isHidden = true
            }
            completion?()
            self.alpha = 1.0
            self.transform = .identity
        }

        animator.startAnimation()
    }
}
