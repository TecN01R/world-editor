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
            DefaultToolbarItem(kind: .search, placement: .bottomBar)
            ToolbarSpacer(.flexible, placement: .bottomBar)
            ToolbarItem(placement: .bottomBar) {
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
    private func row(_ talk: Conversation) -> some View {
        VStack(alignment: .leading, spacing: Spacing.tight) {
            Text(Typeset.printed(talk.title ?? "New Conversation")).lineLimit(1)
            if let active = talk.lastActive {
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

    /// What the search finds: pages by their names, conversations by theirs.
    @ViewBuilder private var found: some View {
        let pages = library.pagesAtRest.filter { $0.heading.localizedStandardContains(query) }
        let talks = companion.worldConversations.filter { ($0.title ?? "").localizedStandardContains(query) }
        if !pages.isEmpty {
            Section("Pages") {
                ForEach(pages) { page in
                    Button(Typeset.printed(page.displayName)) {
                        navigator.open(.pages)
                        navigator.push(.page(page.id))
                        query = ""
                    }
                }
            }
        }
        if !talks.isEmpty {
            Section("Conversations") {
                ForEach(talks, id: \.page) { row($0) }
            }
        }
    }

    private func delete(_ talk: Conversation) {
        let wasOpen = talk.page == navigator.conversation
        companion.deleteWorldConversation(talk.page, in: library)
        // The one open gone: the next one, or a new one.
        if wasOpen { navigator.open(.conversation(companion.worldConversations.first?.page ?? UUID())) }
    }
}
