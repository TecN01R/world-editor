import SwiftUI
import DesignTokens
import WriterCore

/// World's front page (docs/design.md, World): the world at a glance, set as a book's contents
/// (Kevin, 2026-11-27, of a list with a Types section: "This looks awful and not inviting or
/// relaxing or frictionless"). Its name, as a title, which is the menu of worlds; then his pages
/// under each kind, the kind most lately added to first (`WorldContents`): a page's name, and
/// under it one line of his own writing, with a dot while it has grown since he last opened it;
/// then, quietly at the foot, New Page, Connections and Recently Deleted. iOS's own plain list,
/// so a page is deleted by swiping it; the box under the leaves finds one by its name.
struct FrontPage: View {
    @Environment(Library.self) private var library
    @Environment(Companion.self) private var companion
    @Environment(Router.self) private var router
    /// The world's menu's dialogs (`WorldDialogs`).
    @State private var renamingWorld = false
    @State private var deletingWorld = false
    @State private var worldName = ""
    @State private var worldError: String?
    /// A kind being renamed or deleted, or its fields edited, from its heading's menu.
    @State private var renaming: PageType?
    @State private var deleting: PageType?
    @State private var newName = ""
    @State private var editingFields: PageType?

    var body: some View {
        let sections = WorldContents(pages: library.pages, schema: library.schema, grown: grown).sections
        List {
            TitleMenu(title: Typeset.printed(library.world.name), hint: "Switches, creates and manages worlds") {
                WorldMenu(renamingWorld: $renamingWorld, deletingWorld: $deletingWorld,
                          worldName: $worldName, worldError: $worldError)
            }
            // Where a page's title is, under the line at its head.
            .contentsRow(above: Sizing.minimumTarget + PageMetrics.aboveTitle, below: Spacing.gap)
            if sections.isEmpty {
                // (Not the conversation's own line over again: unfolded, that stands beside this.)
                EmptyState(missing: "No Pages Yet", fills: "They are made from what you say in the conversation.")
                    .contentsRow(above: Spacing.section, below: Spacing.section)
            }
            ForEach(sections, id: \.kind?.id) { section in
                if let heading = heading(of: section, among: sections) {
                    Section {
                        ForEach(section.pages) { row($0) }
                    } header: {
                        // Each kind's own options, on its heading (Kevin, 2026-11-27: "shouldn't the
                        // edit character fields be also in the header label for each").
                        if let kind = section.kind {
                            Text(heading).contextMenu { kindMenu(kind) }.contentsHeading()
                        } else {
                            Text(heading).contentsHeading()
                        }
                    }
                } else {
                    ForEach(section.pages) { row($0) }
                }
            }
            Section {
                foot("New Page", above: Spacing.section, action: newPage)
                    .keyboardShortcut("n")
                foot("Connections") { router.open(.connections) }
                    .accessibilityHint("How the people, places and things of your world connect")
                if !library.recentlyDeleted.isEmpty {
                    foot("Recently Deleted") { router.open(.recentlyDeleted) }
                }
            }
        }
        .contentsList()
        .modifier(WorldDialogs(renamingWorld: $renamingWorld, deletingWorld: $deletingWorld,
                               worldName: $worldName, worldError: $worldError))
        .alert("Rename Type", isPresented: Binding { renaming != nil } set: { if !$0 { renaming = nil } },
               presenting: renaming) { kind in
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                let name = newName.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { library.renameType(kind.id, to: name) }
            }
        }
        // Deleting a kind asks first.
        .confirmationDialog("Delete “\(deleting?.name ?? "")”?",
                            isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } },
                            titleVisibility: .visible, presenting: deleting) { kind in
            Button("Delete Type", role: .destructive) { library.deleteType(kind.id) }
        } message: { kind in
            Text(Self.deletingTypeMessage(pages: library.pageCount(ofType: kind.id)))
        }
        .sheet(item: $editingFields) { TypeFieldsSheet(type: $0.id) }
    }

    /// When his words last went into each page, from every conversation of the world: what he
    /// has just talked about stands first (`WorldContents`).
    private var grown: [UUID: Date] {
        FilingRecord.grown(by: ([companion.conversation] + companion.others + companion.worldConversations)
            .lazy.flatMap(\.turns).compactMap(\.filed))
    }

    /// A page: its name and how it begins, as print sets them. All of its name (`displayTitle`):
    /// the row wraps it, to two lines and then an ellipsis, or to as many as it takes at the
    /// accessibility text sizes. Tapped, World turns to it; swiped, it goes to Recently Deleted.
    private func row(_ page: WriterCore.Document) -> some View {
        Button { router.follow(to: page.id) } label: {
            EntityRow(name: Typeset.printed(page.displayTitle), line: Typeset.printed(page.preview),
                      isNew: library.unseen.contains(page.id))
        }
        .buttonStyle(.plain)
        .contentsRow()
        .swipeActions {
            Button("Delete", systemImage: Symbols.delete, role: .destructive) { library.delete(page.id) }
        }
    }

    /// One of the plain buttons at the foot, quietly (docs/design.md, World): the app's own
    /// words in its small label, not a control's white; the row's whole width, a touch target tall.
    private func foot(_ title: LocalizedStringKey, above: CGFloat = 0, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .role(.label)
                .frame(maxWidth: .infinity, minHeight: Sizing.minimumTarget, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)   // its words keep their own colour
        .contentsRow(above: above, below: 0)
    }

    /// A new page, open ready to write on: the keyboard in its title (`PageEditor.begin`).
    private func newPage() {
        library.newPage()
        guard let page = library.selection else { return }
        router.follow(to: page)   // which opens it to be read...
        router.editing = page     // ...so Edit is asked for after
    }

    /// The heading over a section: its kind in the plural; over the pages of no kind, "Other
    /// Pages" where some pages have one, and none where none has.
    private func heading(of section: WorldContents.Section, among sections: [WorldContents.Section]) -> String? {
        if let kind = section.kind { return Self.plural(kind.name) }
        return sections.count > 1 ? "Other Pages" : nil
    }

    /// A kind of page's own options, from its heading: its fields, its name, or it gone.
    @ViewBuilder private func kindMenu(_ kind: PageType) -> some View {
        Button("Edit Fields\u{2026}", systemImage: Symbols.fields) { editingFields = kind }
        Button("Rename\u{2026}", systemImage: Symbols.rename) {
            newName = kind.name
            renaming = kind
        }
        Button("Delete\u{2026}", systemImage: Symbols.delete, role: .destructive) { deleting = kind }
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
}
