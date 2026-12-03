import SwiftUI
import DesignTokens
import WriterCore

/// Recently Deleted (docs/design.md, Pages and a page), opened from the sidebar: the pages he
/// deleted, newest first, each kept for 30 days. Tapping one offers to recover it or delete it
/// now, and so do holding it and swiping it.
struct RecentlyDeleted: View {
    @Environment(Library.self) private var library
    @Environment(Navigator.self) private var navigator
    /// The page whose choices (recover, delete now) are showing.
    @State private var choosing: WriterCore.Document?
    /// Delete Now asked from a row's swipe: its own question, out of the swipe's button.
    @State private var swiped: WriterCore.Document?

    var body: some View {
        List {
            ForEach(library.recentlyDeleted) { row($0) }
            // A row as the pages are, not the list's footer: iOS rules a footer off, past the
            // column's edge, and there are no rules between rows here.
            Text("Pages are deleted for good after 30 days.")
                .role(.body)
                .contentsRow(above: Spacing.inset, below: Spacing.inset)
        }
        .contentsList()
        .navigationTitle("Recently Deleted")
        // The last of them recovered or gone: nothing to stay for, so back the way he came.
        .onChange(of: library.recentlyDeleted.isEmpty, initial: true) { _, empty in
            if empty, navigator.path.last == .recentlyDeleted { navigator.back() }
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
        // Held or swiped, the same two (Kevin, 2026-11-29: "there's no long press").
        .swipeActions {
            // Out of the swipe's own button, the row staying swiped, as Messages asks.
            DeleteAction("Delete Now") { swiped = page }
                .confirmationDialog(Text(name), isPresented: Binding { swiped?.id == page.id } set: { if !$0 { swiped = nil } },
                                    titleVisibility: .visible) {
                    Button("Delete Now", role: .destructive) { library.deleteForGood(page.id) }
                } message: {
                    Text("Deleting it now can\u{2019}t be undone.")
                }
            Button("Recover", systemImage: Symbols.recover) { library.recover(page.id) }
        }
        .contextMenu {
            Button("Recover", systemImage: Symbols.recover) { library.recover(page.id) }
            Button("Delete Now\u{2026}", systemImage: Symbols.delete, role: .destructive) { choosing = page }
        }
        // A tap, a swipe or a held menu: Recover or Delete Now, in iOS's action sheet out of the
        // row, which stays in place (as the sidebar's conversations).
        .confirmationDialog(Text(name), isPresented: Binding { choosing?.id == page.id } set: { if !$0 { choosing = nil } },
                            titleVisibility: .visible) {
            Button("Recover Page") { library.recover(page.id) }
            Button("Delete Now", role: .destructive) { library.deleteForGood(page.id) }
        } message: {
            Text("Deleting it now can\u{2019}t be undone.")
        }
    }
}
