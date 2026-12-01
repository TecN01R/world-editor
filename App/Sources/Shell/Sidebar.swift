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
    /// The row chosen in the list, the list's own, as Apple's split views keep it: a tap sets it
    /// and iOS opens what was chosen; folded, coming back to the list lets go of it, as an
    /// iPhone's list does. (It was read straight from what's open, so the row stayed chosen after
    /// Back, and iOS's list does nothing when its chosen row is tapped again: Kevin, 2026-12-01,
    /// "Sometimes I tap an item in the conversation list and it doesn't open and I have to tap
    /// another one and go back for it to open"; "please make sure this selection is as vanilla
    /// as possible".)
    @State private var chosen: Navigation.Space?
    @State private var renaming: Conversation?
    @State private var newName = ""
    @State private var deleting: Conversation?
    @State private var renamingWorld = false
    @State private var deletingWorld = false
    @State private var worldName = ""
    @State private var worldError: String?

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
        // A row tapped: what it names opens (the same one again: iOS shows it, nothing to change).
        .onChange(of: chosen) { _, space in
            if let space, space != navigator.space { navigator.open(space) }
        }
        // What's open changed some other way (New Conversation, a search's result): its row.
        .onChange(of: navigator.space, initial: true) { _, space in
            if chosen != space { chosen = space }
        }
        // Folded, back at the list: no row chosen, so any of them can be tapped.
        .onChange(of: navigator.sidebarInFront) { _, inFront in
            if navigator.folded, inFront { chosen = nil }
        }
        .onChange(of: navigator.folded) { _, folded in
            chosen = folded && navigator.sidebarInFront ? nil : navigator.space
        }
        .navigationTitle(library.world.name)
        .menuTitle()
        .toolbarTitleMenu {
            WorldMenu(renamingWorld: $renamingWorld, deletingWorld: $deletingWorld,
                      worldName: $worldName, worldError: $worldError)
        }
        // iOS's own search, the sidebar's (Kevin, 2026-11-30: "Shouldn't the search be in the
        // sidebar"), as iOS 26's button at the foot beside compose, as Notes and Mail have it,
        // which opens the field (later the same day: "I'd still prefer a search be a native search
        // button that expands to show the search bar"; placed in the sidebar itself, iOS always
        // drew the whole field). It finds pages and conversations both.
        .searchable(text: $query, prompt: "Pages and Conversations")
        .searchToolbarBehavior(.minimize)
        .toolbar {
            DefaultToolbarItem(kind: .search, placement: .bottomBar)   // search alone at the foot
            // New Conversation at the top, under the clock (Kevin, 2026-11-30: "Keep the search all
            // the way at the bottom with the new page button at the top below the system icons").
            ToolbarItem(placement: .primaryAction) {
                Button("New Conversation", systemImage: Symbols.newConversation) {
                    navigator.open(.conversation(UUID()))
                }
            }
        }
        .modifier(WorldDialogs(renamingWorld: $renamingWorld, deletingWorld: $deletingWorld,
                               worldName: $worldName, worldError: $worldError))
        .renameAlert("Rename Conversation", presenting: $renaming, name: $newName) { talk, name in
            companion.renameWorldConversation(talk.page, to: name, in: library)
        }
        // iOS's centred alert, as Claude's and ChatGPT's "Delete chat?": it's asked from a swipe
        // or a menu, gone once tapped, and a dialog in a list's row comes from the list instead
        // (Kevin, 2026-11-30: "It's the same thing here (I was deleting the bottom row)").
        .alert("Delete Conversation?", isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } },
               presenting: deleting) { talk in
            Button("Delete", role: .destructive) { delete(talk) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("What it put into your pages stays in them.")
        }
    }

    /// A conversation: the name he gave it, or else his first words; when it was last added to.
    /// - Parameter line: what the search found in it, shown in place of when it was last added to.
    private func row(_ talk: Conversation, line: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: Spacing.tight) {
            Text(Typeset.printed(talk.title ?? "New Conversation")).lineLimit(1)
            if let line {
                Text(Typeset.printed(line)).role(.label).lineLimit(2)
            } else if let active = talk.lastActive {
                Text(active.formatted(.relative(presentation: .named))).role(.label)
            }
        }
        .tag(Navigation.Space.conversation(talk.page))
        .swipeActions {
            DeleteAction { deleting = talk }
        }
        .contextMenu {
            Button("Rename\u{2026}", systemImage: Symbols.rename) {
                newName = talk.name ?? ""
                renaming = talk
            }
            Button("Delete\u{2026}", systemImage: Symbols.delete, role: .destructive) { deleting = talk }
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
            VStack(alignment: .leading, spacing: Spacing.tight) {
                Text(Typeset.printed(found.page.map { "Talk about \($0.displayName)" } ?? found.talk.title ?? "New Conversation"))
                    .lineLimit(1)
                if let line = found.line { Text(Typeset.printed(line)).role(.label).lineLimit(2) }
            }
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
            VStack(alignment: .leading, spacing: Spacing.tight) {
                Text(Typeset.printed(page.displayName)).lineLimit(1)
                if let line { Text(Typeset.printed(line)).role(.label).lineLimit(2) }
            }
        }
        .buttonStyle(.plain)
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
