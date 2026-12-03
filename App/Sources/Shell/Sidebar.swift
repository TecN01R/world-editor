import SwiftUI
import DesignTokens
import WriterCore

/// The sidebar (docs/design.md, The shell), as Claude's: the world's name as its title, which
/// is the menu of worlds; Pages and Connections; then his conversations, the one he was last in
/// first. Unfolded it stands beside what's open; folded, iOS makes it a screen of its own.
struct Sidebar: View {
    @Environment(Library.self) private var library
    @Environment(Companion.self) private var companion
    @Environment(Navigator.self) private var navigator
    @State private var query = ""
    /// The row chosen in the list, the list's own, as in Apple's examples of a split view: a tap
    /// sets it, and folded, iOS clears it when he goes back to the list. (It was read straight
    /// from what's open, and that clearing was thrown away, so the row stayed chosen after Back
    /// and iOS's list does nothing when its chosen row is tapped: Kevin, 2026-12-01, "Sometimes I
    /// tap an item in the conversation list and it doesn't open"; "please make sure this
    /// selection is as vanilla as possible".)
    @State private var chosen: Navigation.Space?
    @State private var renaming: Conversation?
    @State private var newName = ""
    @State private var renamingWorld = false
    /// A conversation being deleted, asked first (it can't be got back).
    @State private var deleting: Conversation?
    /// The same, asked from the row's swipe: its own question, out of the swipe's button.
    @State private var swiped: Conversation?
    @State private var deletingWorld = false
    @State private var worldName = ""
    @State private var worldError: String?

    /// Starts on what's open, so the list's choice doesn't change as the app opens: a change
    /// there makes iOS set the detail afresh, and a page opened at launch was dropped (CI's
    /// renders of 2026-12-01: a page's scene opened on Pages).
    init(open: Navigation.Space?) {
        _chosen = State(initialValue: open)
    }

    var body: some View {
        List(selection: $chosen) {
            if query.isEmpty {
                Section {
                    Label("Pages", systemImage: Symbols.pages).tag(Navigation.Space.pages)
                    Label("Connections", systemImage: Symbols.connections).tag(Navigation.Space.connections)
                    // While something's in it, as Notes and Photos list theirs (Kevin, 2026-11-30,
                    // having deleted a page by mistake: "shouldn't this screen have a recently
                    // deleted section or side bar button").
                    if !library.recentlyDeleted.isEmpty {
                        Button { navigator.openRecentlyDeleted() } label: {
                            Label("Recently Deleted", systemImage: Symbols.delete)
                        }
                    }
                }
                Section("Conversations") {
                    ForEach(companion.worldConversations, id: \.page) { row($0) }
                }
            } else {
                found
            }
        }
        .listStyle(.sidebar)
        // No frosted band at its foot under the search field floating over the keyboard, as
        // Messages' sidebar has none (Kevin's screenshots of both, 2026-12-01: "ours draws a
        // strange blur behind it in the drawer").
        .scrollEdgeEffectHidden(true, for: .bottom)
        // A row tapped: what it names opens.
        .onChange(of: chosen) { _, space in
            if let space, space != navigator.space { navigator.open(space) }
        }
        // Opened some other way (New Conversation, a search's result, launch): its row.
        .onChange(of: navigator.space) { _, space in chosen = space }
        .navigationTitle(library.world.name)
        .menuTitle()
        .toolbarTitleMenu {
            WorldMenu(renamingWorld: $renamingWorld, deletingWorld: $deletingWorld,
                      worldName: $worldName, worldError: $worldError)
        }
        // iOS's own search, the sidebar's, finding pages and conversations both (Kevin,
        // 2026-11-30: "Shouldn't the search be in the sidebar"). Unfolded it's said to be the
        // sidebar's (iOS's `.sidebar` placement), so iOS keeps its field in the sidebar. Left to
        // the automatic placement it was the window's search: laid across the foot of everything
        // left of the page beside, it ran out from under the sidebar slid over it (Kevin's
        // screenshots, 2026-12-01: "Is the search extending off the sidebar normal?", "You're
        // kidding me that this is stock iOS 27 search behavior on the Duo"). Folded, where the
        // sidebar is the whole screen, the automatic placement: iOS's button at the foot.
        .searchable(text: $query, placement: navigator.folded ? .automatic : .sidebar, prompt: "Pages and Conversations")
        .toolbar {
            // New Conversation: folded, at the top, under the clock (Kevin, 2026-11-30: "Keep the
            // search all the way at the bottom with the new page button at the top below the
            // system icons"); unfolded, beside the search at the sidebar's foot, as Messages has
            // its compose button (2026-12-01: "I'll take the new conversation button next to the
            // search when unfolded rather than in the 3 dot menu"). iOS's own search item names
            // the field's place among the bar's buttons: a button there alone took its place.
            if navigator.folded {
                ToolbarItem(placement: .primaryAction) { newConversation }
            } else {
                DefaultToolbarItem(kind: .search, placement: .bottomBar)   // beside New Conversation
                // A button of its own, not joined to the field (Kevin, 2026-12-01: "I want it as
                // a discrete button next to the search please").
                ToolbarSpacer(.fixed, placement: .bottomBar)
                ToolbarItem(placement: .bottomBar) { newConversation }
            }
        }
        .modifier(WorldDialogs(renamingWorld: $renamingWorld, deletingWorld: $deletingWorld,
                               worldName: $worldName, worldError: $worldError))
        .renameAlert("Rename Conversation", presenting: $renaming, name: $newName) { talk, name in
            companion.renameWorldConversation(talk.page, to: name, in: library)
        }
    }

    /// A conversation: the name he gave it, or else his first words; when it was last added to.
    private func row(_ talk: Conversation) -> some View {
        VStack(alignment: .leading, spacing: Spacing.tight) {
            Text(Typeset.printed(talk.title ?? "New Conversation")).lineLimit(1)
            if let active = talk.lastActive {
                Text(active.formatted(.relative(presentation: .named))).role(.label)
            }
        }
        .tag(Navigation.Space.conversation(talk.page))
        .swipeActions {
            // The question comes out of the swipe's own button, the row staying swiped under it,
            // as Messages asks of a conversation (Kevin's screenshot of it, 2026-12-03: "See how
            // the conversation stays swiped and then this type of dialog pops up?").
            DeleteAction { swiped = talk }
                .confirmationDialog("Delete Conversation?", isPresented: Binding { swiped?.page == talk.page } set: { if !$0 { swiped = nil } },
                                    titleVisibility: .visible) {
                    Button("Delete", role: .destructive) { delete(talk) }
                } message: {
                    Text("It can\u{2019}t be got back. What it put into your pages stays in them.")
                }
        }
        .contextMenu {
            Button("Rename\u{2026}", systemImage: Symbols.rename) {
                newName = talk.name ?? ""
                renaming = talk
            }
            Button("Delete\u{2026}", systemImage: Symbols.delete, role: .destructive) { deleting = talk }
        }
        // From the held menu, which has closed: out of the row.
        .confirmationDialog("Delete Conversation?", isPresented: Binding { deleting?.page == talk.page } set: { if !$0 { deleting = nil } },
                            titleVisibility: .visible) {
            Button("Delete", role: .destructive) { delete(talk) }
        } message: {
            Text("It can\u{2019}t be got back. What it put into your pages stays in them.")
        }
    }

    /// What the search finds: pages by their names, then by their writing (which holds what
    /// Connections draws, a page naming another); conversations, the world's and each page's own,
    /// by their names or anything said in them, his words or the companion's (Kevin, 2026-11-30:
    /// "This should show any conversation that contains the text too"; "Search everywhere"),
    /// each with the line it was found in, opening at that message ("Jump to message?").
    @ViewBuilder private var found: some View {
        let named = library.pagesAtRest.filter { $0.heading.localizedStandardContains(query) }
        let written = library.pagesAtRest.compactMap { page -> (WriterCore.Document, String)? in
            guard !named.contains(where: { $0.id == page.id }),
                  let text = page.paragraphs.lazy.map(\.text).first(where: { $0.localizedStandardContains(query) }) else { return nil }
            return (page, Self.excerpt(text, around: query))
        }
        let talks = foundConversations
        if !named.isEmpty || !written.isEmpty {
            Section("Pages") {
                ForEach(named) { page(found: $0, line: nil) }
                ForEach(written, id: \.0.id) { page(found: $0.0, line: $0.1) }
            }
        }
        if !talks.isEmpty {
            Section("Conversations") {
                ForEach(talks, id: \.talk.page) { found in conversation(found) }
            }
        }
        if named.isEmpty, written.isEmpty, talks.isEmpty {
            ContentUnavailableView.search(text: query)
        }
    }

    /// A conversation the search found, and where: the message it's in, and that message's line.
    private struct FoundConversation {
        var talk: Conversation
        /// Nil for a page's own conversation's, its page; else one of the world's.
        var page: WriterCore.Document?
        var message: UUID?
        var line: String?
    }

    /// Every conversation, the world's (the newest first) then each page's own, that the
    /// search finds.
    private var newConversation: some View {
        Button("New Conversation", systemImage: Symbols.newConversation) {
            navigator.open(.conversation(UUID()))
        }
    }

    private var foundConversations: [FoundConversation] {
        var all: [UUID: Conversation] = [:]
        for talk in companion.worldConversations + [companion.conversation] + companion.others
        where all[talk.page] == nil && !talk.turns.isEmpty {
            all[talk.page] = talk
        }
        let world = companion.worldConversations.map(\.page)
        let ordered = world.compactMap { all[$0] } + all.values.filter { !world.contains($0.page) && !$0.aboutWorld && $0.page != library.world.id }
        return ordered.compactMap { talk in
            let page = world.contains(talk.page) ? nil : library.page(talk.page)?.document
            if !world.contains(talk.page), page == nil { return nil }   // a page since deleted
            let name = page.map { "Talk about \($0.displayName)" } ?? talk.title ?? ""
            if name.localizedStandardContains(query) { return FoundConversation(talk: talk, page: page) }
            for turn in talk.turns {
                for said in [turn.answer, turn.question].compactMap({ $0 }) where said.localizedStandardContains(query) {
                    return FoundConversation(talk: talk, page: page, message: turn.id, line: Self.excerpt(said, around: query))
                }
            }
            return nil
        }
    }

    /// A conversation the search found: opened at the message it was found in.
    private func conversation(_ found: FoundConversation) -> some View {
        Button {
            navigator.open(conversation: found.talk.page, ofPage: found.page?.id, at: found.message)
            query = ""
        } label: {
            foundRow(found.page.map { "Talk about \($0.displayName)" } ?? found.talk.title ?? "New Conversation",
                     line: found.line)
        }
        .buttonStyle(.plain)
    }

    /// A page the search found, with the line of its writing it was found in.
    private func page(found page: WriterCore.Document, line: String?) -> some View {
        Button {
            navigator.open(.pages)
            navigator.push(.page(page.id))
            query = ""
        } label: {
            foundRow(page.displayName, line: line)
        }
        .buttonStyle(.plain)
    }

    /// What the search found: its name, and the line it was found in.
    private func foundRow(_ name: String, line: String?) -> some View {
        VStack(alignment: .leading, spacing: Spacing.tight) {
            Text(Typeset.printed(name)).lineLimit(1)
            if let line { Text(Typeset.printed(line)).role(.label).lineLimit(2) }
        }
    }

    /// The part of `text` around what was searched for: a few words before it and the rest of its line.
    private static func excerpt(_ text: String, around query: String) -> String {
        guard let found = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) else { return text }
        let start = text.index(found.lowerBound, offsetBy: -40, limitedBy: text.startIndex) ?? text.startIndex
        let from = start == text.startIndex ? start : (text[start...].firstIndex(of: " ").map { text.index(after: $0) } ?? start)
        let line = text[from...].replacingOccurrences(of: "\n", with: " ")
        return (from == text.startIndex ? "" : "\u{2026}") + line
    }

    private func delete(_ talk: Conversation) {
        let wasOpen = talk.page == navigator.conversation
        companion.deleteWorldConversation(talk.page, in: library)
        // The one open gone: the next one, or a new one.
        if wasOpen { navigator.open(.conversation(companion.worldConversations.first?.page ?? UUID())) }
    }
}
