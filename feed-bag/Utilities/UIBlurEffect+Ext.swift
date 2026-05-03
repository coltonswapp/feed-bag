//
//  UIBlurEffect+Ext.swift
//  feed-bag
//
//  Created by Colton Swapp on 4/6/26.
//


//
//  UIBlurEffect + Ext.swift
//  nest-note
//
//  Created by Colton Swapp on 10/20/24.
//
import UIKit

extension UIImage {
    func flippedVertically() -> UIImage? {
        UIGraphicsBeginImageContextWithOptions(size, false, scale)
        guard let ctx = UIGraphicsGetCurrentContext() else { return nil }
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: 1, y: -1)
        draw(in: CGRect(origin: .zero, size: size))
        let flipped = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()
        return flipped
    }
}

extension UIBlurEffect {
    static func variableBlurEffect(radius: Double, maskImage: UIImage) -> UIBlurEffect? {
        let symbol = (@convention(c) (AnyClass, Selector, Double, UIImage) -> UIBlurEffect).self
        let selector = NSSelectorFromString("effectWithVariableBlurRadius:imageMask:")

        guard UIBlurEffect.responds(to: selector) else { return nil }

        let implementation = UIBlurEffect.method(for: selector)
        let method = unsafeBitCast(implementation, to: symbol)

        return method(UIBlurEffect.self, selector, radius, maskImage)
    }
}
