import SwiftUI
import UIKit

/// PulseFit's type scale, in one place.
///
/// Built solely on system text styles so every label scales smoothly with Dynamic Type and Bold Text,
/// keeping Apple's optical leading and tracking. No reading text drops below Caption 1, and no UI text
/// uses Ultralight, Thin, or Light weights.
extension Font {
    // MARK: Greetings & Hero

    /// Animated time-of-day greeting headline on Home and Onboarding.
    static let greetingTitle = Font.system(.largeTitle, design: .rounded, weight: .bold)
    /// Short cultural / cheerful hello pill above or beside the greeting.
    static let greetingTag = Font.caption.weight(.semibold)
    /// Detail screen headline when drawn in a card header.
    static let detailTitle = Font.system(.title2, design: .rounded, weight: .bold)
    /// Primary title above a dashboard card or group.
    static let sectionTitle = Font.system(.title3, design: .rounded, weight: .bold)
    /// A title inside a custom toolbar control.
    static let toolbarTitle = Font.headline

    // MARK: Numbers

    /// Primary KPI figure on a hero card (monospaced digits prevent jitter while animating).
    static let heroNumber = Font.system(.largeTitle, design: .rounded, weight: .bold).monospacedDigit()
    /// Metric figure on a colorful stat card.
    static let statNumber = Font.system(.title2, design: .rounded, weight: .bold).monospacedDigit()
    /// Compact figure inside rings, pills, and live timers.
    static let ringNumber = Font.system(.headline, design: .rounded, weight: .bold).monospacedDigit()

    // MARK: Lists & Rows

    /// Main line of a list row.
    static let rowTitle = Font.headline
    /// Secondary line of a list row.
    static let rowSubtitle = Font.subheadline
    /// Trailing metadata in a row, like a timestamp or value.
    static let rowDetail = Font.subheadline.monospacedDigit()

    // MARK: Reading

    /// Body text in cards, suggestions, and chat bubbles.
    static let bodyText = Font.body
    /// Footnote captions, timestamps, and disclaimers.
    static let note = Font.footnote

    // MARK: Cards & Chrome

    /// Main line of a compact card.
    static let cardTitle = Font.body.weight(.semibold)
    /// Supporting copy inside a card.
    static let cardDetail = Font.subheadline
    /// Small heading above a group of metrics or controls.
    static let sectionLabel = Font.subheadline.weight(.semibold)
    /// Label on a large primary button.
    static let buttonLabel = Font.headline
    /// Counts, source tags, and status chips. Cap chrome badges at `.accessibility1`.
    static let badge = Font.caption.weight(.semibold)
    /// Small reading caption floor (Caption 1).
    static let metricCaption = Font.caption.weight(.semibold)
    /// Machine-readable data (context previews, IDs). Pair with `.truncationMode(.middle)`.
    static let identifier = Font.subheadline.monospaced()

    // MARK: Symbols
    // SF Symbols take size and weight from fonts so they follow Dynamic Type.

    /// Prominent standalone hero symbol.
    static let symbolHero = Font.system(.largeTitle, design: .rounded, weight: .semibold)
    /// Prominent standalone button symbol.
    static let symbolLarge = Font.title3.weight(.semibold)
    /// Standard symbol inside rows, buttons, and chips.
    static let symbol = Font.body.weight(.semibold)
    /// Symbol inside a solid filled primary button (like Send).
    static let symbolEmphasized = Font.body.weight(.bold)
    /// Compact symbol inside a small corner badge.
    static let symbolTiny = Font.caption2.weight(.heavy)
}

extension UIFont {
    /// Dynamic Type–aware body font for UIKit wrappers.
    static var bodyText: UIFont {
        .preferredFont(forTextStyle: .body)
    }

    /// Semibold Dynamic Type body font for styled runs.
    static var bodyTextSemibold: UIFont {
        let semibold = bodyText.fontDescriptor.addingAttributes([
            .traits: [UIFontDescriptor.TraitKey.weight: UIFont.Weight.semibold]
        ])
        return UIFont(descriptor: semibold, size: 0)
    }
}
