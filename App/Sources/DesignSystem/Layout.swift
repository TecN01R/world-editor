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

    /// The page beside a conversation (`besideWidth`): half the unfolded Duo's 951 pt, at
    /// least iOS's own sidebar's width, at most a reading column and its margins.
    static let besideIdeal: CGFloat = 475
    static let besideNarrowest: CGFloat = 320
    static let besideWidest: CGFloat = 640

    /// How far over the bottom safe area the middle of iOS's button at the foot of a screen is
    /// (the search button: 48 pt over the display's foot on the Duo, whose safe area is 34;
    /// Kevin's screenshot, 2026-11-30). `atBarFoot` sets the app's own bars level with it.
    static let footButtonMiddle: CGFloat = 14

    /// The one reading column in `width`: the page, read or edited, and the conversation with its
    /// message bar. The width less the margins, up to `measure`; centred.
    @MainActor static func column(_ width: CGFloat) -> CGFloat {
        Reading.column(width: width, fontSize: Role.writing.font.pointSize, margin: margin)
    }
}

extension View {
    /// In the reading column (`Layout.column`): the margin at the sides, at most `Layout.measure`
    /// wide, centred.
    func readingColumn() -> some View { modifier(ReadingColumn()) }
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
