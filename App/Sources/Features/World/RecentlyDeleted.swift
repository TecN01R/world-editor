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
        // iOS's action sheet, as Apple's guidelines have a choice he made confirmed; from the
        // list, not the row: the row's swipe or menu closes as Delete is tapped, and a sheet anchored to the row closed with it (Kevin, 2026-12-02: "The sheet immediately cancels out and the row that was swiped reappears").
        .confirmationDialog(Text(Typeset.printed(choosing?.displayTitle ?? "")),
                            isPresented: Binding { choosing != nil } set: { if !$0 { choosing = nil } },
                            titleVisibility: .visible, presenting: choosing) { page in
            Button("Recover Page") { library.recover(page.id) }
            Button("Delete Now", role: .destructive) { library.deleteForGood(page.id) }
        } message: { _ in
            Text("Deleting it now can\u{2019}t be undone.")
        }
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
            DeleteAction("Delete Now") { choosing = page }
            Button("Recover", systemImage: Symbols.recover) { library.recover(page.id) }
        }
        .contextMenu {
            Button("Recover", systemImage: Symbols.recover) { library.recover(page.id) }
            Button("Delete Now", systemImage: Symbols.delete, role: .destructive) { choosing = page }
        }
    }
}
