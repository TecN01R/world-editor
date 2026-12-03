import SwiftUI
import DesignTokens
import WriterCore

/// Pages (docs/design.md, Pages and a page), as Claude's Artifacts and ChatGPT's Space: tabs
/// across the top, All and one for each kind; every page as a card, the one most lately added to
/// first. A card opens its page, pushed. (Search is the sidebar's.)
struct PagesSpace: View {
    @Environment(Library.self) private var library
    @Environment(Companion.self) private var companion
    @Environment(Navigator.self) private var navigator
    @State private var query = ""
    @State private var renaming: PageType?
    @State private var deleting: PageType?
    @State private var newName = ""
    @State private var editingFields: PageType?
    @State private var renamingPage: WriterCore.Document?
    @State private var pageName = ""
    @State private var deletingPage: WriterCore.Document?

    var body: some View {
        let contents = WorldContents(pages: library.pagesAtRest, schema: library.schema, grown: grown)
        let kinds = contents.sections.compactMap(\.kind)
        let kind = kinds.first { $0.id == navigator.kind }
        let pages = (kind.flatMap { k in contents.sections.first { $0.kind?.id == k.id }?.pages } ?? contents.latestFirst)
            .filter { page in
                query.isEmpty || page.heading.localizedStandardContains(query)
                    || page.paragraphs.contains { $0.text.localizedStandardContains(query) }
            }
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: PageCard.narrowest), spacing: Spacing.gap)], spacing: Spacing.gap) {
                ForEach(pages) { card($0) }
            }
            .padding(Spacing.margin)
        }
        .overlay {
            if contents.latestFirst.isEmpty {
                EmptyState(missing: "No Pages Yet", fills: "They are made from what you say in the conversation.")
                    .readingColumn()
            } else if pages.isEmpty, !query.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .safeAreaBar(edge: .top) {
            if !kinds.isEmpty { tabs(kinds) }
        }
        .navigationTitle("Pages")
        // Its own search, by name and writing, as the sidebar's (Kevin, 2026-11-30: "Pages is
        // missing its own search"): iOS places it, button or field, for each width (2026-12-01:
        // "As always follow stock for the search").
        .searchable(text: $query, prompt: "Pages")
        .toolbar { bar(kind) }
        .renameAlert("Rename Type", presenting: $renaming, name: $newName) { kind, typed in
            let name = typed.trimmingCharacters(in: .whitespaces)
            if !name.isEmpty { library.renameType(kind.id, to: name) }
        }
        // Asked first in iOS's action sheet, as Apple's guidelines have a delete he chose confirmed
        // (Kevin, 2026-12-02: "Ok please do the preferred design everywhere"). From a menu, gone once tapped: from the screen.
        .confirmationDialog("Delete \u{201C}\(deleting?.name ?? "")\u{201D}?",
                            isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } },
                            titleVisibility: .visible, presenting: deleting) { kind in
            Button("Delete", role: .destructive) {
                navigator.kind = nil
                library.deleteType(kind.id)
            }
        } message: { kind in
            Text(Self.deletingTypeMessage(pages: library.pageCount(ofType: kind.id)))
        }
        // A page, asked first, as on the page itself; from the screen, not the card: the row's swipe or menu closes as Delete is tapped, and a sheet anchored to the row closed with it (Kevin, 2026-12-02: "The sheet immediately cancels out and the row that was swiped reappears").
        .confirmationDialog("Delete \u{201C}\(deletingPage?.displayName ?? "")\u{201D}?",
                            isPresented: Binding { deletingPage != nil } set: { if !$0 { deletingPage = nil } },
                            titleVisibility: .visible, presenting: deletingPage) { page in
            Button("Delete", role: .destructive) { library.delete(page.id) }
        } message: { _ in
            Text("It stays in Recently Deleted for 30 days.")
        }
        .sheet(item: $editingFields) { TypeFieldsSheet(type: $0.id) }
        .renameAlert("Rename Page", presenting: $renamingPage, name: $pageName, field: "Title") { page, title in
            library.rename(page: page.id, to: title)
        }
    }

    /// All, and a tab for each kind, the kind most lately added to first: a row of iOS's glass
    /// buttons, the chosen one filled, as ChatGPT's Space has its tabs. It scrolls sideways when
    /// there are more than fit, running on under the Duo's column to the display's edge, as the
    /// App Store's categories do (Kevin, 2026-11-30, of the App Store: "it's behind the UI with no
    /// substantial blur"), and brings the chosen one into view. (A
    /// segmented control, for a few fixed choices, ran off the edge with the chosen one
    /// half-hidden: Kevin, 2026-11-30, "should we change this so it's scrollable".)
    private func tabs(_ kinds: [PageType]) -> some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: Spacing.gap) {
                    tab("All", kind: nil)
                    ForEach(kinds) { kind in
                        // Held, the kind's own options, as its heading had them (Kevin, 2026-11-30:
                        // "there's no way to manage types anymore?").
                        tab(Self.plural(kind.name), kind: kind.id)
                            .contextMenu { kindOptions(kind) }
                    }
                }
                .padding(.horizontal, Spacing.margin)
            }
            .scrollIndicators(.hidden)
            .onChange(of: navigator.kind, initial: true) { _, kind in
                withAnimation(.smooth(duration: Motion.standard)) { reader.scrollTo(kind, anchor: .center) }
            }
        }
        .padding(.vertical, Spacing.tight)
    }

    @ViewBuilder private func tab(_ title: String, kind: UUID?) -> some View {
        let chosen = navigator.kind == kind
        let button = Button(title) { navigator.kind = kind }
            .id(kind)
            .accessibilityAddTraits(chosen ? .isSelected : [])
        if chosen { button.buttonStyle(.glassProminent) } else { button.buttonStyle(.glass) }
    }

    @ToolbarContentBuilder private func bar(_ kind: PageType?) -> some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            Button("New Page", systemImage: Symbols.newPage, action: newPage)
        }
        // The kind shown, its own options, in a More of its own island, as a conversation's is
        // (Kevin, 2026-12-01: "Can't they be discrete islands per function"). (Recently Deleted
        // is the sidebar's.)
        if let kind {
            ToolbarSpacer(.fixed, placement: .primaryAction)
            ToolbarItem(placement: .primaryAction) {
                Menu("More", systemImage: Symbols.more) {
                    Section(Self.plural(kind.name)) { kindOptions(kind) }
                }
            }
        }
    }

    /// A kind's own options: its fields, its name, deleting it.
    @ViewBuilder private func kindOptions(_ kind: PageType) -> some View {
        Button("Edit Fields\u{2026}", systemImage: Symbols.fields) { editingFields = kind }
        Button("Rename\u{2026}", systemImage: Symbols.rename) {
            newName = kind.name
            renaming = kind
        }
        Button("Delete\u{2026}", systemImage: Symbols.delete, role: .destructive) { deleting = kind }
    }

    private func card(_ page: WriterCore.Document) -> some View {
        Button { navigator.push(.page(page.id)) } label: {
            PageCard(page: page, kind: library.type(of: page)?.name, isNew: library.unseen.contains(page.id))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Rename\u{2026}", systemImage: Symbols.rename) {
                pageName = page.title
                renamingPage = page
            }
            Button("Delete\u{2026}", systemImage: Symbols.delete, role: .destructive) { deletingPage = page }
        }
    }

    /// When his words from the conversations last went into each page.
    private var grown: [UUID: Date] {
        FilingRecord.grown(by: companion.allConversations
            .lazy.flatMap(\.turns).compactMap(\.filed))
    }

    /// A new page, opened ready to write on, the keyboard in its title.
    private func newPage() {
        library.newPage()
        guard let page = library.selection else { return }
        navigator.push(.page(page))
        navigator.editing = page
    }

    /// "Characters" for Character: a kind's name as its tab's, its pages in the plural.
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
        case 1: "1 page uses it. It\u{2019}ll have no type; its field values stay saved."
        default: "\(count) pages use it. They\u{2019}ll have no type; their field values stay saved."
        }
    }
}

/// A page as a card in Pages, as Claude shows an artifact: its name in his words' face with the
/// dot while it's new, its kind, and the first lines of his writing on it, as many as fit (the
/// picture of it, once there are pictures). Every card the same size, as Claude's and ChatGPT's
/// are (Kevin, 2026-11-30: "why are these cards all different sizes?"), growing only with the
/// text size. iOS has no card: the app's own, on iOS's raised grey, in a stock grid.
struct PageCard: View {
    let page: WriterCore.Document
    let kind: String?
    var isNew = false
    /// How tall every card is: its name, its kind and a few lines of writing.
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 220

    /// The narrowest a card is: two across folded, three or more unfolded.
    static let narrowest: CGFloat = 160

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.tight) {
            EntityRow(name: Typeset.printed(page.displayName), line: kind, isNew: isNew)
            Text(Typeset.printed(opening))
                .role(.line)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)   // as many lines as fit
        }
        .multilineTextAlignment(.leading)
        .padding(Spacing.inset)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: height)
        .background(.raised, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .contentShape(.rect(cornerRadius: Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens this page")
    }

    /// How his writing on it begins: its first few paragraphs, run together.
    private var opening: String {
        page.paragraphs.lazy.map { $0.text.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            .prefix(3).joined(separator: " ")
    }
}
