import SwiftUI
import DesignTokens
import WriterCore

/// Recently Deleted, one of World's own screens (docs/design.md, World), reached from the
/// drawer of pages (`PagesDrawer`) or the page's More, in the Duo's column (`ColumnBar`): its title where a page has one, then the pages he deleted, newest first,
/// each kept for 30 days. Tapping one offers to recover it or delete it now, and so does
/// holding it.
struct RecentlyDeleted: View {
    @Environment(Library.self) private var library
    @Environment(Router.self) private var router
    /// How far down the list is, for the fade under the line at its head.
    let scroll: PageScroll
    /// The page whose choices (recover, delete now) are showing.
    @State private var choosing: WriterCore.Document?

    var body: some View {
        List {
            // Where a page's title is, under the line at the screen's head.
            ScreenTitle("Recently Deleted")
                .contentsRow(above: PageMetrics.aboveTitle, below: Spacing.row)
            ForEach(library.recentlyDeleted) { row($0) }
            // A row as the pages are, not the list's footer: iOS rules a footer off, past the
            // column's edge, and there are no rules between rows here.
            Text("Pages are deleted for good after 30 days.")
                .role(.body)
                .contentsRow(above: Spacing.inset, below: Spacing.inset)
        }
        .contentsList()
        .tracking(scroll)
        // The last of them recovered or gone: nothing to stay for, so back the way he came.
        .onChange(of: library.recentlyDeleted.isEmpty, initial: true) { _, empty in
            if empty, router.place.world.last == .recentlyDeleted { router.back() }
        }
    }

    private func row(_ page: WriterCore.Document) -> some View {
        let name = Typeset.printed(page.displayTitle), days = page.daysLeft() ?? 0
        return Button { choosing = page } label: {
            VStack(alignment: .leading, spacing: Spacing.tight) {
                Text(name).role(.name)
                Text(days == 1 ? "1 day left" : "\(days) days left").role(.label)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: Sizing.minimumTarget, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Recover it, or delete it now")
        .contentsRow()
        // Held, the same two (Kevin, 2026-11-29: "there's no long press"). Never swiped: a
        // swipe on a page's screen turns the leaves ("We can't have the delete swipe in the menu
        // anymore because it fights the gesture").
        .contextMenu {
            Button("Recover", systemImage: Symbols.recover) { library.recover(page.id) }
            Button("Delete Now", systemImage: Symbols.delete, role: .destructive) { choosing = page }
        }
        .confirmationDialog(name, isPresented: Binding { choosing?.id == page.id } set: { if !$0 { choosing = nil } },
                            titleVisibility: .visible) {
            Button("Recover Page") { library.recover(page.id) }
            Button("Delete Now", role: .destructive) { library.deleteForGood(page.id) }
        } message: {
            Text("Deleting it now can’t be undone.")
        }
    }
}
