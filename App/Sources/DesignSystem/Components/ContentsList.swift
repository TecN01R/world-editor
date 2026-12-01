import SwiftUI
import DesignTokens

// A list set as a book's contents (Recently Deleted):
// iOS's own plain list, its rows on the page's left edge with no rules between them.

extension View {
    /// A list set as a book's contents: plain, over the screen's background, no wider than the
    /// reading column with its margins, and softened where it scrolls under the bar.
    func contentsList() -> some View {
        listStyle(.plain)
            .scrollEdgeEffectStyle(.soft, for: .bottom)
            .modifier(ContentsColumn())
    }

    /// A row of such a list: on the page's left edge, with no rule under it, `above` and `below`
    /// it (half the room between rows each, unless said), the margin the page's, on what the
    /// list lies on.
    func contentsRow(above: CGFloat = Spacing.row / 2, below: CGFloat = Spacing.row / 2) -> some View {
        listRowInsets(EdgeInsets(top: above, leading: Spacing.margin, bottom: below, trailing: Spacing.margin))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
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
