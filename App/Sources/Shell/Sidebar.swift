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
    @State private var renaming: Conversation?
    @State private var newName = ""
    @State private var deleting: Conversation?
    @State private var renamingWorld = false
    @State private var deletingWorld = false
    @State private var worldName = ""
    @State private var worldError: String?

    var body: some View {
        List(selection: Binding { navigator.space } set: { if let space = $0 { navigator.open(space) } }) {
            if query.isEmpty {
                Section {
                    Label("Pages", systemImage: Symbols.pages).tag(Navigation.Space.pages)
                    Label("Connections", systemImage: Symbols.connections).tag(Navigation.Space.connections)
                }
                Section("Conversations") {
                    ForEach(companion.worldConversations, id: \.page) { row($0) }
                }
            } else {
                found
            }
        }
        .listStyle(.sidebar)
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
        .confirmationDialog("Delete this conversation?", isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } },
                            titleVisibility: .visible, presenting: deleting) { talk in
            Button("Delete Conversation", role: .destructive) { delete(talk) }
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

    /// What the search finds: pages by their names, then by their writing; conversations by
    /// their names or anything said in them, his words or the companion's (Kevin, 2026-11-30:
    /// "This should show any conversation that contains the text too"), each with the line it
    /// was found in.
    @ViewBuilder private var found: some View {
        let named = library.pagesAtRest.filter { $0.heading.localizedStandardContains(query) }
        let written = library.pagesAtRest.compactMap { page -> (WriterCore.Document, String)? in
            guard !named.contains(where: { $0.id == page.id }),
                  let text = page.paragraphs.lazy.map(\.text).first(where: { $0.localizedStandardContains(query) }) else { return nil }
            return (page, Self.excerpt(text, around: query))
        }
        let talks = companion.worldConversations.compactMap { talk -> (Conversation, String?)? in
            if (talk.title ?? "").localizedStandardContains(query) { return (talk, nil) }
            let said = talk.turns.lazy.flatMap { [$0.answer, $0.question].compactMap { $0 } }
            return said.first { $0.localizedStandardContains(query) }.map { (talk, Self.excerpt($0, around: query)) }
        }
        if !named.isEmpty || !written.isEmpty {
            Section("Pages") {
                ForEach(named) { page(found: $0, line: nil) }
                ForEach(written, id: \.0.id) { page(found: $0.0, line: $0.1) }
            }
        }
        if !talks.isEmpty {
            Section("Conversations") {
                ForEach(talks, id: \.0.page) { row($0.0, line: $0.1) }
            }
        }
        if named.isEmpty, written.isEmpty, talks.isEmpty {
            ContentUnavailableView.search(text: query)
        }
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
