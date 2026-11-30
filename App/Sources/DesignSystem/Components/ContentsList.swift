import SwiftUI
import DesignTokens

// A list set as a book's contents (Recently Deleted):
// iOS's own plain list, its rows on the page's left edge with no rules between them.

extension View {
    /// A list set as a book's contents: plain, over the look's background, no wider than the
    /// reading column with its margins, and softened where it scrolls under the bar.
    func contentsList() -> some View {
        listStyle(.plain)
            .scrollEdgeEffectStyle(.soft, for: .bottom)
            .modifier(ContentsColumn())
            .surfaceBackground()
    }

    /// A row of such a list: on the page's left edge, with no rule under it, `above` and `below`
    /// it (half the room between rows each, unless said), the margin the page's. Its background
    /// is what the list lies on, or a rounded mark where it's `marked` (`RowMark`).
    func contentsRow(above: CGFloat = Spacing.row / 2, below: CGFloat = Spacing.row / 2, marked: Bool = false) -> some View {
        listRowInsets(EdgeInsets(top: above, leading: Spacing.margin, bottom: below, trailing: Spacing.margin))
            .listRowSeparator(.hidden)
            .listRowBackground(RowMark(marked: marked))
    }
}

private struct ContentsColumn: ViewModifier {
    /// Read so a new text size resizes the column with the page font.
    @Environment(\.dynamicTypeSize) private var size

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: Layout.measure + 2 * Layout.margin)
            .frame(maxWidth: .infinity)
    }
}

/// A row's mark, where one is marked (the conversation in front): a rounded highlight inset from
/// the list's sides, as iOS 26 marks the item chosen in a sidebar, not a square block running
/// the row's width (Kevin, 2026-11-29, of the square one: "Does this look professional or
/// sloppy to you").
private struct RowMark: View {
    let marked: Bool

    var body: some View {
        if marked {
            RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                .fill(.raised2)
                .padding(.horizontal, Spacing.gap)
        } else {
            Color.clear
        }
    }
}
