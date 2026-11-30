import SwiftUI
import UIKit
import DesignTokens

/// The app's colours, all iOS's own (Kevin, 2026-11-30: "Get rid of any of my rules please,
/// and make all colors and widgets related to navigation and page layout stock"): its text
/// colours, its separators, its backgrounds, its accent and its red, following the phone's Light
/// or Dark setting and Increase Contrast. Named for what they're for (docs/design.md, Colour);
/// SwiftUI takes them as styles: `.foregroundStyle(.ink2)`.
enum Ink {
    /// His words, and the companion's replies.
    static let ink = UIColor.label
    /// The app's small text: labels, notes, previews, dates, headings.
    static let ink2 = UIColor.secondaryLabel
    /// Symbols, placeholders, disabled controls.
    static let faint = UIColor.secondaryLabel
    /// Controls and what's new: iOS's accent.
    static let emphasis = UIColor.tintColor
    /// Lines and borders.
    static let rule = UIColor.separator
    /// A line or border that has to show more.
    static let ruleStrong = UIColor.opaqueSeparator

    /// Behind everything on a screen.
    static let surface = UIColor.systemBackground
    /// A raised surface: his message's bubble, a card.
    static let raised = UIColor.secondarySystemBackground
    /// What sits on a raised surface and has to stand out from it.
    static let raised2 = UIColor.tertiarySystemBackground
    /// Delete.
    static let destructive = UIColor.systemRed
}

extension ShapeStyle where Self == Color {
    /// His words, and the companion's replies (`Ink.ink`).
    static var ink: Color { Color(uiColor: Ink.ink) }
    /// The app's small text (`Ink.ink2`).
    static var ink2: Color { Color(uiColor: Ink.ink2) }
    /// Symbols, placeholders, disabled controls, large text only (`Ink.faint`).
    static var faint: Color { Color(uiColor: Ink.faint) }
    /// Controls, Send, the dot on what's new (`Ink.emphasis`).
    static var emphasis: Color { Color(uiColor: Ink.emphasis) }
    /// Lines and borders (`Ink.rule`).
    static var rule: Color { Color(uiColor: Ink.rule) }
    /// A line or border that has to show more (`Ink.ruleStrong`).
    static var ruleStrong: Color { Color(uiColor: Ink.ruleStrong) }
    /// Behind everything on a screen (`Ink.surface`).
    static var surface: Color { Color(uiColor: Ink.surface) }
    /// A raised surface (`Ink.raised`).
    static var raised: Color { Color(uiColor: Ink.raised) }
    /// What sits on a raised surface (`Ink.raised2`).
    static var raised2: Color { Color(uiColor: Ink.raised2) }
    /// Delete (`Ink.destructive`).
    static var destructive: Color { Color(uiColor: Ink.destructive) }
}
