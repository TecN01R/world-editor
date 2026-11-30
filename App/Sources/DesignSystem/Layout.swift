import DesignTokens
import SwiftUI
import UIKit

/// The one margin and reading column every screen shares (docs/design.md): the page, read or
/// edited, and the conversation with its message bar are set in it.
enum Layout {
    /// The one margin at the sides of every screen.
    static let margin = CGFloat(Spacing.margin)

    /// The reading column's greatest width: `Reading.measureCap` em of the page font, about 64
    /// characters a line.
    @MainActor static var measure: CGFloat { Reading.measureCap * Role.writing.font.pointSize }

    /// The one reading column in `width`: the page, read or edited, and the conversation with its
    /// message bar. The width less the margins, up to `measure`; centred.
    @MainActor static func column(_ width: CGFloat) -> CGFloat {
        Reading.column(width: width, fontSize: Role.writing.font.pointSize, margin: margin)
    }

    /// A link: underlined, not coloured (a text view's `linkTextAttributes`).
    static var link: [NSAttributedString.Key: Any] { [.underlineStyle: NSUnderlineStyle.single.rawValue] }
}

extension View {
    /// In the reading column (`Layout.column`): the margin at the sides, at most `Layout.measure`
    /// wide, centred.
    func readingColumn() -> some View { modifier(ReadingColumn()) }

    /// The surface behind this screen (`Ink.surface`): its whole navigation container, bars
    /// included, and whatever isn't one, with lists and forms showing it through.
    func surfaceBackground() -> some View {
        let background = Color(Ink.surface)
        return scrollContentBackground(.hidden)
            .containerBackground(background, for: .navigation)
            .background(background)
    }
}

private struct ReadingColumn: ViewModifier {
    /// Read so a new text size resizes the column with the page font.
    @Environment(\.dynamicTypeSize) private var size

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: Layout.measure)
            .padding(.horizontal, Layout.margin)
            .frame(maxWidth: .infinity)
    }
}
