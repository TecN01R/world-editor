import SwiftUI
import DesignTokens

/// The world's name as the front page's title (docs/design.md, World), which is its menu: iOS's
/// own menu, opened from the name. Set as a page's title is, in New York (the world's name is
/// his), on the pages' own left edge, with a small arrow that shows it opens.
struct TitleMenu<Items: View>: View {
    let title: String
    /// What the menu does, read by VoiceOver.
    let hint: String
    @ViewBuilder let items: () -> Items

    var body: some View {
        Menu(content: items) {
            // The arrow is part of the text, kept to the last word: the name has the whole
            // width, and wraps only between words. (Beside it in a row, at the large text size
            // in the drawer, "Breakwater" broke as "Breakwate-r": render, 2026-11-29.)
            Text("\(title)\u{00A0}\(Text(Image(systemName: Symbols.menu)).font(Font(Role.label.font)).foregroundStyle(.faint))")
                .role(.title)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: Sizing.minimumTarget, alignment: .leading)
            .contentShape(.rect)
        }
        .accessibilityLabel(title)
        .accessibilityHint(hint)
        .accessibilityAddTraits(.isHeader)
    }
}
