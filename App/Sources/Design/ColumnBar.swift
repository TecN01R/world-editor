import SwiftUI
import DesignTokens
import WriterCore

/// The Duo's column (docs/design.md, The two leaves): the strip at the display's trailing edge
/// that iOS keeps in every pose, where the clock is, and where iOS itself puts a bar's buttons,
/// one under another from under the clock. What stands there follows what he's looking at
/// (Kevin, 2026-11-29: "these buttons in the sidebar should be aware of the screen you're
/// looking at not always the same"):
/// - the conversation: (folded) the page, the conversations, and More: New Conversation, Look
///   Things Up, Changes, Instructions…, Share Conversation;
/// - the page: (folded) the conversation, all his pages, and More: New Page, Connections,
///   Recently Deleted, Delete Page;
/// - the drawer of pages: New Page, Select; the drawer of conversations: New Conversation,
///   Select; and while rows are being chosen, Delete and Done.
/// Unfolded, where both leaves show, the phone can't tell which he's looking at, and buttons
/// that changed with the last leaf touched would change under him beside the conversation for
/// a tap on the page: there the column holds both, and stays the same: all his pages, the
/// conversations, and More with the page's part and the conversation's. Three at most, as
/// many as the folded column holds over the keyboard. Hidden in Focus mode, as every bar is.
struct ColumnBar: ViewModifier {
    @Environment(Library.self) private var library
    @Environment(Companion.self) private var companion
    @Environment(Router.self) private var router
    /// Both leaves show: there is no other leaf to turn to.
    let two: Bool

    func body(content: Content) -> some View {
        content
            .toolbar {
                switch router.drawer {
                case _? where router.selecting:
                    // Several rows of a drawer chosen, to delete them together.
                    ToolbarItem(placement: .primaryAction) {
                        Button("Delete", systemImage: Symbols.delete, role: .destructive, action: deleteChosen)
                            .disabled(router.chosen.isEmpty)
                            .accessibilityValue(router.chosen.count == 1 ? "1 chosen" : "\(router.chosen.count) chosen")
                    }
                    item("Done", Symbols.done) { router.selecting = false }
                case .pages?:
                    // As the drawer's own rows do (`PagesDrawer`): what's opened from all his
                    // pages starts a new trail, its Back the drawer again. Connections and
                    // Recently Deleted are the drawer's own rows.
                    item("New Page", Symbols.newPage) { newPage(fresh: true) }
                    item("Select", Symbols.select) { router.selecting = true }
                case .conversations?:
                    item("New Conversation", Symbols.newConversation) { router.open(conversation: UUID()) }
                    item("Select", Symbols.select) { router.selecting = true }
                case nil where two:
                    item("Pages", Symbols.pages) { router.toggle(.pages) }
                    item("Conversations", Symbols.conversations) { router.toggle(.conversations) }
                    ToolbarItemGroup(placement: .secondaryAction) {
                        Section("Page") { pageActions }
                        Section("Conversation") { conversationActions }
                    }
                case nil where router.place.tab == .talk:
                    item("Page", Symbols.world) { router.turn(to: .world) }
                    item("Conversations", Symbols.conversations) { router.toggle(.conversations) }
                    ToolbarItemGroup(placement: .secondaryAction) { conversationActions }
                case nil:
                    item("Conversation", Symbols.talk) { router.turn(to: .talk) }
                    item("Pages", Symbols.pages) { router.toggle(.pages) }
                    ToolbarItemGroup(placement: .secondaryAction) { pageActions }
                }
            }
            .toolbar(removing: .title)
            .toolbar(router.focus ? .hidden : .automatic, for: .navigationBar)
            .animation(.smooth(duration: Motion.quick), value: router.drawer)
    }

    /// One of the column's buttons.
    private func item(_ title: LocalizedStringKey, _ symbol: String, action: @escaping () -> Void) -> some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button(title, systemImage: symbol) {
                withAnimation(.smooth(duration: Motion.standard), action)
            }
        }
    }

    /// The page's part of More: what makes or opens pages.
    @ViewBuilder private var pageActions: some View {
        Button("New Page", systemImage: Symbols.newPage) { newPage(fresh: false) }
            .keyboardShortcut("n")
        Button("Connections", systemImage: Symbols.connections) { open(.connections) }
        if !library.recentlyDeleted.isEmpty {
            Button("Recently Deleted", systemImage: Symbols.delete) { open(.recentlyDeleted) }
        }
        if let page = router.page {
            Button("Delete Page", systemImage: Symbols.delete, role: .destructive) { library.delete(page) }
        }
    }

    /// The conversation's part of More.
    @ViewBuilder private var conversationActions: some View {
        Button("New Conversation", systemImage: Symbols.newConversation) { router.open(conversation: UUID()) }
        Toggle(isOn: Binding { companion.looksUp } set: { companion.looksUp = $0 }) {
            Label("Look Things Up", systemImage: Symbols.lookUp)
        }
        Button("Changes", systemImage: Symbols.changes) { router.showing = .changes }
            .disabled(!companion.conversation.turns.contains { !($0.filed?.isEmpty ?? true) })
        Button("Instructions\u{2026}", systemImage: Symbols.instructions) { router.showing = .instructions }
        ShareLink("Share Conversation", item: transcript)
            .disabled(companion.conversation.turns.isEmpty)
    }

    /// The chosen rows deleted: pages to Recently Deleted at once, as one held and deleted is;
    /// conversations once he says so, as there is no taking one back (`ConversationsDrawer`).
    private func deleteChosen() {
        switch router.drawer {
        case .pages?:
            for id in router.chosen { library.delete(id) }
            router.selecting = false
        case .conversations?: router.deletingChosen = true
        case nil: break
        }
    }

    /// One of World's own screens, in front, from the page: Back returns to it.
    private func open(_ route: Place.WorldRoute) {
        router.open(route)
        router.turn(to: .world)
    }

    /// A new page, in the page's leaf, open ready to write on: the keyboard in its title
    /// (`PageEditor.begin`). `fresh`, from all his pages, it starts a new trail; else Back
    /// returns to the page he was on.
    private func newPage(fresh: Bool) {
        library.newPage()
        guard let page = library.selection else { return }
        if fresh {
            router.show(page: page)
        } else {
            router.turn(to: .world)
            router.follow(to: page)
        }
        router.editing = page     // it opens to be read, so Edit is asked for after
    }

    /// The conversation as plain text, to paste anywhere: who said what, and which model replied.
    private var transcript: String {
        let header = "World Editor companion on \u{201C}\(library.world.name)\u{201D} (\(Companion.modelName))"
        let turns = companion.conversation.turns.flatMap { turn -> [String] in
            let files = (turn.attached ?? []).map { "[Attached: \($0.name)] " }.joined()
            return (turn.question.isEmpty ? [] : ["Companion: \(turn.question)"]) + (turn.answer.map { ["Me: " + files + $0] } ?? [])
        }
        return ([header] + turns).joined(separator: "\n\n")
    }
}

extension View {
    /// The app's controls in the Duo's column (`ColumnBar`).
    func columnBar(two: Bool) -> some View { modifier(ColumnBar(two: two)) }
}
