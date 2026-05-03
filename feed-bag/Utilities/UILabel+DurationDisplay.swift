//
//  UILabel+DurationDisplay.swift
//  feed-bag
//

import UIKit

/// Builds `NSAttributedString` for duration copy like `2h 34m` / `14m 22s` so unit letters are smaller, one weight lighter, softer in color, and less prominent than numerals.
enum DurationDisplayAttributedString {
    /// Slightly smaller than numeral size so `h`/`m`/`s` don’t compete for attention.
    private static let unitFontScale: CGFloat = 0.82

    private static func weightOf(_ font: UIFont) -> UIFont.Weight {
        guard let traits = font.fontDescriptor.fontAttributes[.traits] as? [UIFontDescriptor.TraitKey: Any] else {
            return .regular
        }
        if let w = traits[.weight] as? CGFloat {
            return UIFont.Weight(rawValue: w)
        }
        if let n = traits[.weight] as? NSNumber {
            return UIFont.Weight(rawValue: CGFloat(truncating: n))
        }
        return .regular
    }

    /// One step lighter on the system weight scale (e.g. bold → semibold).
    private static func oneStepLighter(_ w: UIFont.Weight) -> UIFont.Weight {
        switch w {
        case .black: return .heavy
        case .heavy: return .bold
        case .bold: return .semibold
        case .semibold: return .medium
        case .medium: return .regular
        case .regular: return .light
        case .light: return .thin
        case .thin: return .ultraLight
        case .ultraLight: return .ultraLight
        default: return .regular
        }
    }

    private static func unitFont(from base: UIFont) -> UIFont {
        let size = base.pointSize * unitFontScale
        let lighter = oneStepLighter(weightOf(base))
        var traits = base.fontDescriptor.fontAttributes[.traits] as? [UIFontDescriptor.TraitKey: Any] ?? [:]
        traits[.weight] = lighter
        let descriptor = base.fontDescriptor.addingAttributes([.traits: traits])
        return UIFont(descriptor: descriptor, size: size)
    }

    static func make(
        plain: String,
        baseColor: UIColor = .label,
        unitColor: UIColor = .secondaryLabel,
        font: UIFont
    ) -> NSAttributedString {
        let attrs = NSMutableAttributedString(string: plain, attributes: [
            .font: font,
            .foregroundColor: baseColor
        ])
        let pattern = #"\d+([hms])"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return attrs
        }
        let unitFont = Self.unitFont(from: font)
        let nsText = plain as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)
        regex.enumerateMatches(in: plain, options: [], range: fullRange) { match, _, _ in
            guard let match, match.numberOfRanges >= 2 else { return }
            let unitRange = match.range(at: 1)
            attrs.addAttribute(.foregroundColor, value: unitColor, range: unitRange)
            attrs.addAttribute(.font, value: unitFont, range: unitRange)
        }
        return attrs
    }
}

extension UILabel {
    /// Sets duration text with `h` / `m` / `s` unit letters smaller, one weight lighter, and in `secondaryLabel`; numerals use the label font and `label` color. Plain strings with no units are unchanged aside from font/color.
    func setDurationDisplayText(_ text: String) {
        guard text != "—", !text.isEmpty else {
            attributedText = nil
            self.text = text
            return
        }
        let font = self.font ?? UIFont.preferredFont(forTextStyle: .caption1)
        attributedText = DurationDisplayAttributedString.make(
            plain: text,
            baseColor: .label,
            unitColor: .secondaryLabel,
            font: font
        )
    }
}
