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

    /// A bar at a screen's foot (the message field), `height` tall for its one line, set on the
    /// line iOS centres its bottom bar's buttons on, so the field and the Find button beside it
    /// read as one row, as Messages' field and buttons do (Kevin, 2026-12-01: "Still some
    /// significant space under this input rather than being bottom aligned or in line with the
    /// search button"). With the keyboard up, just above the keyboard.
    func onBottomBarLine(height: CGFloat) -> some View { modifier(BottomBarLine(height: height)) }
}

private struct BottomBarLine: ViewModifier {
    let height: CGFloat
    /// What iOS keeps clear under the bar: the home indicator's strip, or the keyboard.
    @State private var kept: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .padding(.bottom, under)
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { kept = $0 }
    }

    /// Under the bar: down into the home indicator's strip as far as the line asks, never
    /// higher than the hairline it otherwise keeps; over the keyboard, the hairline.
    private var under: CGFloat {
        guard kept < Sizing.bottomBarLine else { return Spacing.tight }   // the keyboard
        return min(Spacing.tight, Sizing.bottomBarLine - height / 2 - kept)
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
