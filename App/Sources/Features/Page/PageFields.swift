import SwiftUI
import DesignTokens
import WriterCore

/// The open page's type and its fields, under the title in Edit mode. The
/// type is a small line under the title, as Contacts puts a company under a
/// name ("Add Type" on a plain page). Fields float on the page, without a
/// card: a quiet name, then its value, stacked when the two columns don't fit.
/// Only fields with something in them show, as Contacts shows a contact (Kevin,
/// 2026-11-24: not every field of a type fits every page); the kind's menu
/// lists the empty ones. Stock controls throughout, without glass: the HIG
/// keeps Liquid Glass out of the content layer. They sit down the page as where
/// it is read (`EntryView`), and each thing tapped is a touch target tall
/// (`pageKindLine`, `inFactRow`, `FactBlock`).
struct PageFields: View {
    /// Where the fields end, for the writing under them: how tall they are, and the room to
    /// leave between them and it.
    struct Extent: Equatable {
        var height: CGFloat = 0
        var gapBelow: CGFloat = PageMetrics.aboveWriting
    }

    @Environment(Library.self) private var library
    /// The fact the keyboard starts in: the one he tapped, where the page was read, to edit it.
    var startsIn: UUID?
    /// Where it ends, so the writing below starts after it.
    let onExtent: (Extent) -> Void
    /// Empty fields shown anyway until the page closes: picked from the kind's menu,
    /// added to the type here, or emptied here (so none vanishes under the cursor).
    @State private var shown: Set<UUID> = []
    @FocusState private var focused: UUID?

    var body: some View {
        let page = library.document
        let type = library.type(of: page)
        let all = library.fields(of: page)
        let filled = Set(all.lazy.map(\.id).filter { page.values[$0] != nil })
        let visible = filled.union(shown)
        let fields = all.filter { visible.contains($0.id) }
        // The writing starts `aboveWriting` under the last row; under the kind's line alone,
        // which keeps part of that room under itself (`pageKindLine`).
        let gapBelow = fields.isEmpty ? PageMetrics.kindLineToWriting : PageMetrics.aboveWriting
        VStack(alignment: .leading, spacing: 0) {
            // A kind's name sits where the read view has it, with no symbol before it (it
            // stood 26 pt further right edited than read); a page without one offers Add Type.
            typeMenu(Group {
                if let type {
                    Text(type.name)
                        #if DEBUG
                        .sceneMeasuresKind()   // measured in a scene (Debug/Scenes/)
                        #endif
                } else {
                    Label("Add Type", systemImage: Symbols.kind)
                }
            }, empty: all.filter { !visible.contains($0.id) })
            if let type, !fields.isEmpty {
                ViewThatFits(in: .horizontal) {   // HIG layout: stack only where the columns don't fit
                    // Each row a touch target tall, its name and value centred on it.
                    Grid(alignment: .leading, horizontalSpacing: PageMetrics.factColumnSpacing,
                         verticalSpacing: PageMetrics.factRowSpacing) {
                        ForEach(fields) { field in
                            GridRow { name(field); valueView(field) }
                                .modifier(FieldRow(field: field, type: type))
                        }
                    }
                    // Stacked, a fact is one block, its name over its value, and all of it is the
                    // value's control (`FactBlock`): a tap on its name changes the value too. The
                    // field itself is edited from the kind's menu, or the fact's own when held.
                    VStack(alignment: .leading, spacing: PageMetrics.factRowSpacing) {
                        ForEach(fields) { field in
                            FieldValueView(field: field, value: value(field), focused: $focused, place: .block)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .modifier(FieldRow(field: field, type: type))
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: filled, initial: true) { shown.formUnion(filled) }
        .onChange(of: type) { old, new in   // a field just added to this type, not a type just chosen
            if let old, let new, old.id == new.id { shown.formUnion(Set(new.fields).subtracting(old.fields)) }
        }
        // Not animated: the page's writing below moves to the fields' new height at once, so
        // rows growing or fading in overlapped it until they settled.
        .fixedSize(horizontal: false, vertical: true)   // its own height, whatever the frame
        .onGeometryChange(for: Extent.self) { Extent(height: $0.size.height, gapBelow: gapBelow) } action: { onExtent($0) }
        .task { if let startsIn { focused = startsIn } }   // once its row exists
    }

    /// The kind's line, a menu: the page's type, and its fields. Adding a field is here and
    /// not a row of its own under the facts, so the page's writing is where it was read when
    /// the keyboard comes up (docs/design.md, World: "the same page with the keyboard up,
    /// nothing moved"): the type's empty fields (one picked shows, ready to fill in), then
    /// New Field….
    private func typeMenu(_ label: some View, empty: [FieldDefinition]) -> some View {
        Menu {
            // Chooses this page's type, ticked; types are renamed and deleted
            // on the front page, from their headings.
            Picker("Type", selection: Binding { library.document.type } set: { new in library.update { $0.type = new } }) {
                ForEach(library.schema.types) { Text($0.name).tag(Optional($0.id)) }   // menus keep the system font
                Text("No Type").tag(UUID?.none)
            }
            Button("New Type…", systemImage: Symbols.add) { library.fieldsRequest = .newType }
            if let type = library.type(of: library.document) {
                Section("Add Field") {
                    ForEach(empty) { field in
                        Button(field.name) {
                            shown.insert(field.id)
                            Task { focused = field.id }   // once its row exists
                        }
                    }
                    Button("New Field…", systemImage: Symbols.add) { library.fieldsRequest = .addField(type: type.id) }
                }
                // Removing, reordering and editing a type's fields, for all its pages (Kevin,
                // 2026-11-24: removing one was hidden in a field name's long-press menu).
                Button("Edit \(type.name) Fields…", systemImage: Symbols.fields) {
                    library.fieldsRequest = .editFields(type: type.id)
                }
            }
        } label: {
            label.role(.label).pageKindLine().contentShape(.rect)
        }
        .accessibilityLabel("Type")
        .sensoryFeedback(.selection, trigger: library.document.type)
    }

    /// The field's name beside its value: tap to edit the field (Kevin, 2026-11-24); hold for
    /// the row's menu, which also removes it from the type.
    private func name(_ field: FieldDefinition) -> some View {
        Button { library.fieldsRequest = .editField(field.id) } label: {
            Text(field.name).role(.label).inFactRow()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(field.name)
        .accessibilityHint("Edits this field. Touch and hold for more.")
    }

    /// The field's value beside its name.
    private func valueView(_ field: FieldDefinition) -> some View {
        FieldValueView(field: field, value: value(field), focused: $focused, place: .row)
            .inFactRow()
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func value(_ field: FieldDefinition) -> Binding<FieldValue?> {
        Binding { library.document.values[field.id] } set: { value in library.update { $0.values[field.id] = value } }
    }
}

/// A field row's menu: edit, or remove from the type.
private struct FieldRow: ViewModifier {
    @Environment(Library.self) private var library
    let field: FieldDefinition
    let type: PageType

    func body(content: Content) -> some View {
        content
            .contextMenu {
                Button("Edit Field…", systemImage: Symbols.edit) { library.fieldsRequest = .editField(field.id) }
                Button("Remove from \(type.name)", systemImage: Symbols.removeField, role: .destructive) {
                    library.remove(field.id, from: type.id)
                }
            }
    }
}
