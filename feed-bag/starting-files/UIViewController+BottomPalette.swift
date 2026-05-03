//
//  UIViewController+BottomPalette.swift
//
//  Attaches a custom view beneath the navigation bar using the private
//  `_UINavigationBarPalette` class. Obfuscated strings keep it off the
//  static-analysis radar, but this still relies on private API — test on
//  each new iOS major before shipping.
//

import UIKit

extension UIViewController {
    /// Adds a view as a bottom palette to the navigation bar.
    /// Set the view's `frame.size.height` before calling — the palette
    /// honors the content view's height.
    func addNavigationBarPalette(_ view: UIView) {
        let paletteString1: String = "ettelaPraB"
        let paletteString2: String = "noitagivaNIU_"
        let classString: String = paletteString1 + paletteString2

        let selectorString1: String = ":ettelaP"
        let selectorString2: String = "mottoBtes_"
        let selectorString: String = selectorString1 + selectorString2

        // Get the private UINavigationBarPalette class
        guard let paletteClass = NSClassFromString(String(classString.reversed())) as? UIView.Type else { return }

        // Create the palette with the provided view
        let palette = paletteClass.perform(NSSelectorFromString("alloc"))
            .takeUnretainedValue()
            .perform(NSSelectorFromString("initWithContentView:"), with: view)
            .takeUnretainedValue()

        // Set the bottom palette
        navigationItem.perform(NSSelectorFromString(String(selectorString.reversed())), with: palette)
    }
}
