import SwiftUI
import WriterCore

/// The world's pages, by kind, with search and Recently Deleted: for now, World's front page
/// (`WorldLeaf`).
struct PageList: View {
    @Environment(Library.self) private var library
    @Environment(Router.self) private var router
    let newPage: () -> Void
    @State private var searching = false
    /// Showing Recently Deleted in place of the pages.
    @State private var showingDeleted = false
    /// A deleted page whose choices (recover, delete now) are showing.
    @State private var choosing: WriterCore.Document?
    @State private var renaming: PageType?
    @State private var deleting: PageType?
    @State private var newName = ""
    /// A kind of page whose fields are being edited, from its heading.
    @State private var editingFields: PageType?

    var body: some View {
        @Bindable var library = library
        let query = library.searchQuery
        // Searching: Spotlight's results, in its order, each with the line that matched.
        let results: [(page: WriterCore.Document, paragraph: Int?)] = library.searchResults.compactMap { found in
            guard let page = library.pages.first(where: { $0.id == found.page }) else { return nil }
            return (page, found.paragraph.flatMap { p in page.paragraphs.firstIndex { $0.id == p } })
        }
        // A page chosen is followed through the router (`Router.follow`).
        List(selection: Binding { router.page } set: { page in if let page { router.follow(to: page) } }) {
            if query.isEmpty {
                if showingDeleted, !library.recentlyDeleted.isEmpty {
                    Section {
                        ForEach(library.recentlyDeleted) { deletedRow($0) }
                    } header: {
                        Text("Recently Deleted")
                    } footer: {
                        Text("Pages are deleted for good after 30 days.")
                    }
                } else {
                    // The pages, under their kind (Characters, Places…), as a book's contents
                    // rather than a database (Kevin, 2026-11-27, of the list with its Types section:
                    // "This looks awful and not inviting or relaxing or frictionless").
                    ForEach(groups, id: \.type?.id) { group in
                        Section {
                            ForEach(group.pages) { row($0, snippet: nil) }
                        } header: {
                            if let heading = group.heading {
                                // Each kind's own options, on its heading (Kevin, 2026-11-27: "shouldn't
                                // the edit character fields be also in the header label for each").
                                if let type = group.type {
                                    Text(heading).contextMenu { kindMenu(type) }
                                } else {
                                    Text(heading)
                                }
                            }
                        }
                    }
                }
                // Out of the way at the bottom, as Notes and Photos keep it (Kevin, 2026-11-24: cluttered).
                if !library.recentlyDeleted.isEmpty {   // tapped again, back to the pages
                    Section {
                        Button {
                            withAnimation { showingDeleted.toggle() }
                        } label: {
                            HStack {
                                Label("Recently Deleted", systemImage: "trash")
                                Spacer()
                                if showingDeleted { Image(systemName: "checkmark").foregroundStyle(.tint) }
                            }
                        }
                        .tint(.secondary)
                        .selectionDisabled()
                        .accessibilityAddTraits(showingDeleted ? .isSelected : [])
                        .accessibilityHint(showingDeleted ? "Shows your pages" : "Shows the pages you deleted")
                        .calmRow()
                    }
                }
            } else {
                ForEach(results, id: \.page.id) { found in
                    row(found.page, snippet: found.paragraph.map { i in
                        found.page.excerpt(paragraph: i, at: found.page.offset(of: query, inParagraph: i) ?? 0)
                    })
                }
            }
        }
        .listStyle(.plain)
        .searchable(text: $library.searchQuery, prompt: "Search Pages")
        .searchSuggestions {
            ForEach(library.searchSuggestions, id: \.self) { Text($0).searchCompletion($0) }
        }
        .overlay {
            if !query.isEmpty {
                if !searching, results.isEmpty { ContentUnavailableView.search(text: query) }
            } else if library.pages.isEmpty, !showingDeleted {
                ContentUnavailableView("No Pages Yet", systemImage: "books.vertical",
                                       description: Text("Your world’s pages appear here as you talk about it in the conversation."))
            }
        }
        .task(id: query) {
            searching = true
            guard !query.isEmpty else { library.searchResults = []; library.searchSuggestions = []; return }
            try? await Task.sleep(for: .milliseconds(150))   // let typing settle
            guard !Task.isCancelled else { return }
            library.searchResults = []
            await PageIndex.search(query) { results, suggestions in
                library.searchResults = results
                library.searchSuggestions = suggestions
            }
            searching = false
        }
        .alert("Rename Type", isPresented: Binding { renaming != nil } set: { if !$0 { renaming = nil } },
               presenting: renaming) { type in
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                let name = newName.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { library.renameType(type.id, to: name) }
            }
        }
        .onChange(of: library.recentlyDeleted.isEmpty) { _, empty in
            if empty { showingDeleted = false }   // its row is gone; back to the pages
        }
        .onChange(of: library.world.id) { showingDeleted = false }   // it belongs to the world it was shown in
        // From a kind's heading: deleting it asks first.
        .confirmationDialog("Delete “\(deleting?.name ?? "")”?",
                            isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } },
                            titleVisibility: .visible, presenting: deleting) { type in
            Button("Delete Type", role: .destructive) { library.deleteType(type.id) }
        } message: { type in
            Text(Self.deletingTypeMessage(pages: library.pageCount(ofType: type.id)))
        }
        .lookBackground()
        .navigationTitle("Pages")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editingFields) { TypeFieldsSheet(type: $0.id) }
        #if DEBUG
        .sceneShows(.deleted, $showingDeleted)   // a scene's (Scenes/), as a tap would
        #endif
        .toolbar {
            // Kevin, 2026-11-24: search at the very bottom, New Page in its usual place at the
            // top. Search where iOS puts it (he asked for the Duo's best practice): in the
            // bottom bar, which the folded Duo's side column shows as a button.
            // New Page is the screen's one main action, pinned (docs/design.md): as a primary
            // action, even at high priority, iOS put it alone unfolded in a "•••" menu the same
            // size as the button (Kevin, 2026-11-24); a pinned item goes there only while
            // searching with no room.
            ToolbarItem(placement: .topBarPinnedTrailing) {
                Button("New Page", systemImage: "doc.badge.plus") {
                    showingDeleted = false   // the new page shows in the list
                    newPage()
                }
                .keyboardShortcut("n")
            }
            DefaultToolbarItem(kind: .search, placement: .bottomBar)
        }
    }

    /// A page; searching, with the line that matched in place of how it begins.
    private func row(_ page: WriterCore.Document, snippet: String?) -> some View {
        PageRow(page: page, line: snippet, marking: Search.terms(library.searchQuery))
            .calmRow()
            .swipeActions {
                Button("Delete", systemImage: "trash", role: .destructive) { library.delete(page.id) }
            }
    }

    /// A kind of page's own options, from its heading: its fields, its name, or it gone.
    @ViewBuilder private func kindMenu(_ type: PageType) -> some View {
        Button("Edit Fields\u{2026}", systemImage: "list.bullet.rectangle") { editingFields = type }
        Button("Rename\u{2026}", systemImage: "pencil") { rename(type) }
        Button("Delete\u{2026}", systemImage: "trash", role: .destructive) { deleting = type }
    }

    /// A section of the pages list: one type's pages under its heading, or the rest's.
    private typealias PageGroup = (type: PageType?, heading: String?, pages: [WriterCore.Document])

    /// The pages by kind: each type's, in the types' order, under its name in the plural;
    /// then the rest, headed "Other Pages" only when some pages are typed. Empty kinds are
    /// left out.
    private var groups: [PageGroup] {
        let typed = library.schema.types.compactMap { type -> PageGroup? in
            let pages = library.pages.filter { $0.type == type.id }
            return pages.isEmpty ? nil : (type, Self.plural(type.name), pages)
        }
        let known = Set(library.schema.types.map(\.id))
        let others = library.pages.filter { $0.type.map { !known.contains($0) } ?? true }
        guard !others.isEmpty else { return typed }
        return typed + [(nil, typed.isEmpty ? nil : "Other Pages", others)]
    }

    /// A kind of page in the plural ("Character", "Characters"), by Foundation's grammar
    /// agreement; as it is where that doesn't know the word.
    private static func plural(_ name: String) -> String {
        var morphology = Morphology()
        morphology.number = .plural
        var text = AttributedString(name)
        text.inflect = InflectionRule(morphology: morphology)
        return String(text.inflected().characters)
    }

    private static func deletingTypeMessage(pages count: Int) -> String {
        switch count {
        case 0: "No pages use it."
        case 1: "1 page uses it. It’ll have no type; its field values stay saved."
        default: "\(count) pages use it. They’ll have no type; their field values stay saved."
        }
    }

    /// A page in Recently Deleted: tap for Recover or Delete Now; swipe
    /// right to recover.
    private func deletedRow(_ page: WriterCore.Document) -> some View {
        let title = page.displayName, days = page.daysLeft() ?? 0
        return Button { choosing = page } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.authored(.headline)).lineLimit(1)
                Text(days == 1 ? "1 day left" : "\(days) days left").font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
        }
        .tint(.primary)
        .selectionDisabled()
        .accessibilityHint("Recover it, or delete it now")
        .calmRow()
        .swipeActions(edge: .leading) {
            Button("Recover", systemImage: "arrow.uturn.backward") { library.recover(page.id) }.tint(.gray)
        }
        .swipeActions(allowsFullSwipe: false) {
            Button("Delete Now", systemImage: "trash") { choosing = page }.tint(.red)
        }
        .confirmationDialog(title, isPresented: Binding { choosing?.id == page.id } set: { if !$0 { choosing = nil } },
                            titleVisibility: .visible) {
            Button("Recover Page") { library.recover(page.id) }
            Button("Delete Now", role: .destructive) { library.deleteForGood(page.id) }
        } message: {
            Text("Deleting it now can’t be undone.")
        }
    }

    private func rename(_ type: PageType) {
        newName = type.name
        renaming = type
    }
}

extension View {
    /// A pages-list row with no line between it and the next: the list as a book's contents
    /// rather than a settings screen (Kevin, 2026-11-27).
    func calmRow() -> some View {
        listRowSeparator(.hidden)
    }
}
