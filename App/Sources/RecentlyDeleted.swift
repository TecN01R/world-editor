import SwiftUI
import DesignTokens
import WriterCore

/// Recently Deleted, one of World's own screens (docs/design.md, World), reached from the foot
/// of the front page: the pages he deleted, newest first, each kept for 30 days. Tapping one
/// offers to recover it or delete it now, and so does swiping it.
struct RecentlyDeleted: View {
    @Environment(Library.self) private var library
    @Environment(Router.self) private var router
    /// The page whose choices (recover, delete now) are showing.
    @State private var choosing: WriterCore.Document?

    var body: some View {
        List {
            Section {
                ForEach(library.recentlyDeleted) { row($0) }
            } header: {
                Text("Recently Deleted").contentsHeading()
            } footer: {
                Text("Pages are deleted for good after 30 days.").contentsHeading()
            }
        }
        .contentsList()
        // The last of them recovered or gone: nothing to stay for, so back the way he came.
        .onChange(of: library.recentlyDeleted.isEmpty, initial: true) { _, empty in
            if empty, router.place.world.last == .recentlyDeleted { router.back() }
        }
    }

    private func row(_ page: WriterCore.Document) -> some View {
        let name = Typeset.printed(page.displayName), days = page.daysLeft() ?? 0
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
        // Both from the trailing edge: a swipe the other way turns the leaf. Deleting for good
        // asks first, so it isn't iOS's delete here, which takes the row away at once.
        .swipeActions(allowsFullSwipe: false) {
            Button("Recover") { library.recover(page.id) }
            Button("Delete Now") { choosing = page }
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
