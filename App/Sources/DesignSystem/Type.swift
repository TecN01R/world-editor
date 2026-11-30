import SwiftUI
import Synchronization
import UIKit
import DesignTokens

/// One of the few ways text is set (docs/design.md, Type). Whose words they are decides the face:
/// his are New York, the app's own San Francisco. Each role has one size, line height and colour,
/// and grows with Dynamic Type as its text style does. The numbers are `TextRole`'s, tested in
/// `DesignTokens`; this makes the font from them, for UIKit (`font`, `attributes`) and for SwiftUI
/// (`View.role`), so no screen sets a font, size or colour of its own.
enum Role {
    // His words, in New York.

    /// A page's title, read or edited.
    case title
    /// A page's writing, and his messages. Its line height follows its column (`ReadingType`).
    case writing
    /// A page's name in a row or card.
    case name
    /// A field's value.
    case value
    /// A preview line or a quote under a name.
    case line
    /// A page's name among the app's small text: in a note under a reply, under a change in
    /// Changes, at a screen's head, a page the box found.
    case chip

    // The app's own, in San Francisco.

    /// The title of one of World's own screens, Connections and Recently Deleted (`ScreenTitle`).
    case screenTitle
    /// The app's own sentences: an empty screen's, a waiting state's, the line where a reply
    /// failed. In `ink2`, so they are never taken for his words or the companion's.
    case body
    /// The companion's replies: `body` with more room between lines.
    case reply
    /// A heading in scrolling content.
    case heading
    /// A field's name, a page's kind, a date.
    case label
    /// Notes under replies: what was filed, looked up, thought.
    case note

    /// The role's numbers.
    var numbers: TextRole {
        switch self {
        case .title: .words.title
        case .writing: .words.body
        case .name: .words.name
        case .value: .words.value
        case .line: .words.line
        case .chip: .words.chip
        case .screenTitle: .ui.title
        case .body: .ui.body
        case .reply: .ui.reply
        case .heading: .ui.heading
        case .label: .ui.label
        case .note: .ui.note
        }
    }

    /// `ink` for his words, the companion's replies and a screen's title; `ink2` for what the
    /// app itself says (its sentences, headings, labels, notes) and a preview line.
    var color: UIColor {
        switch self {
        case .title, .writing, .name, .value, .chip, .screenTitle, .reply: Ink.ink
        case .line, .body, .heading, .label, .note: Ink.ink2
        }
    }

    /// The role's font at the current text size.
    var font: UIFont { font(at: nil) }

    /// The role's font at the text size `traits` have; at the app's own where they're nil. Made
    /// once for each role and text size (`FontCache`): it was made again at every pass of a
    /// view, and at every frame of a page's scrolling.
    func font(at traits: UITraitCollection?) -> UIFont {
        let size = (traits ?? UITraitCollection.current).preferredContentSizeCategory
        if let made = FontCache.fonts.withLock({ $0[FontCache.Key(role: self, size: size)] }) { return made }
        let numbers = numbers
        let base = numbers.face == .newYork ? UIFont.newYork(size: numbers.size, weight: numbers.weight.uiKit)
            : UIFont.systemFont(ofSize: numbers.size, weight: numbers.weight.uiKit)
        let font = UIFontMetrics(forTextStyle: numbers.scalesAs.uiKit).scaledFont(for: base, compatibleWith: traits)
        FontCache.fonts.withLock { $0[FontCache.Key(role: self, size: size)] = font }
        return font
    }

    /// Baseline to baseline at the current text size (or the one `traits` have), on a whole
    /// pixel of a screen with `displayScale` of them to the point (0, UIKit's "unspecified",
    /// leaves it unrounded). Nil for `writing`, whose line height follows its column
    /// (`ReadingType`).
    func lineHeight(displayScale: CGFloat, at traits: UITraitCollection? = nil) -> CGFloat? {
        guard let lineHeight = numbers.lineHeight else { return nil }
        let scaled = UIFontMetrics(forTextStyle: numbers.scalesAs.uiKit).scaledValue(for: lineHeight, compatibleWith: traits)
        return scaled.onPixel(of: displayScale)
    }

    /// Text in the role as UIKit sets it: its font and colour and, for a role with a line height
    /// of its own, lines exactly that far apart (a taller line's extra room above its text, where
    /// TextKit puts it: see `ReadingType` on why it isn't raised into the middle).
    func attributes(displayScale: CGFloat) -> [NSAttributedString.Key: Any] {
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        if let lineHeight = lineHeight(displayScale: displayScale) {
            let paragraph = NSMutableParagraphStyle()
            paragraph.minimumLineHeight = lineHeight
            paragraph.maximumLineHeight = lineHeight
            attributes[.paragraphStyle] = paragraph
        }
        return attributes
    }
}

/// Each role's font at each text size, once made.
private enum FontCache {
    struct Key: Hashable {
        let role: Role
        let size: UIContentSizeCategory
    }
    static let fonts = Mutex<[Key: UIFont]>([:])
}

// What the user writes is New York, wherever it's shown: their writing, page titles, the world's
// name, field values. The rest of the UI is San Francisco, type and field names included
// (CLAUDE.md, Conventions). Both scale with Dynamic Type.

extension UIFont {
    /// New York at `size` points: the one place the face is made from the system's.
    static func newYork(size: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        let system = UIFont.systemFont(ofSize: size, weight: weight)
        return system.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? system
    }

    /// The user's own words at a text style, in New York: at the phone's text size, or at
    /// that of `traits` where something is held to a size of its own (a bar's words).
    static func authored(_ style: UIFont.TextStyle, compatibleWith traits: UITraitCollection? = nil) -> UIFont {
        let base = UIFont.preferredFont(forTextStyle: style, compatibleWith: traits)
        return UIFont(descriptor: base.fontDescriptor.withDesign(.serif) ?? base.fontDescriptor, size: 0)
    }
}

extension Font {
    /// The user's own words (writing, titles, values) at a text style, in New York.
    static func authored(_ style: Font.TextStyle) -> Font {
        .system(style, design: .serif)
    }
}

extension CGFloat {
    /// On a whole pixel of a screen with `displayScale` of them to the point; as it is for 0,
    /// UIKit's "unspecified".
    func onPixel(of displayScale: CGFloat) -> CGFloat {
        displayScale > 0 ? (self * displayScale).rounded() / displayScale : self
    }
}

extension View {
    /// Sets text in a role: its font at the current text size, its exact line height and its
    /// colour.
    func role(_ role: Role) -> some View { modifier(RoleStyle(role: role)) }
}

private struct RoleStyle: ViewModifier {
    let role: Role
    /// The text size where this text stands: its font and line are made for that size, not for
    /// whatever size UIKit holds current while the screen is being laid out. (In a sheet's list
    /// a page's name was measured at one size and drawn at another, and lost its end: third
    /// render, 2026-11-29.)
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.displayScale) private var displayScale

    func body(content: Content) -> some View {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(textSize))
        content
            .font(Font(role.font(at: traits)))
            .lineHeight(role.lineHeight(displayScale: displayScale, at: traits).map { .exact(points: $0) })
            .foregroundStyle(Color(uiColor: role.color))
    }
}

private extension TextRole.Weight {
    var uiKit: UIFont.Weight {
        switch self {
        case .regular: .regular
        case .semibold: .semibold
        case .bold: .bold
        }
    }
}

private extension TextRole.TextStyle {
    var uiKit: UIFont.TextStyle {
        switch self {
        case .title1: .title1
        case .headline: .headline
        case .body: .body
        case .subheadline: .subheadline
        case .footnote: .footnote
        }
    }
}
