import SwiftUI
import DesignTokens
import WriterCore

/// A type's fields, from the type line's menu: stock list editing. Swipe or Edit
/// to remove one from every page of the type (what's filled in stays saved, and
/// comes back if it's added again), drag to reorder, tap to edit, Add Field below.
struct TypeFieldsSheet: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let type: UUID
    @State private var editing: FieldDefinition?
    @State private var adding = false

    var body: some View {
        let type = library.schema.type(type)
        let fields = library.schema.fields(of: type)
        NavigationStack {
            List {
                Section {
                    ForEach(fields) { field in
                        Button { editing = field } label: {
                            LabeledContent(field.name) { Text(field.kind.label) }
                        }
                        .tint(.primary)
                        .accessibilityHint("Edits this field.")
                    }
                    .onDelete { offsets in
                        for i in offsets { library.remove(fields[i].id, from: self.type) }
                    }
                    .onMove { library.moveFields(in: self.type, from: $0, to: $1) }
                } footer: {
                    let name = type?.name ?? ""
                    if fields.isEmpty {
                        Text("Add a field to give every \(name) page a place for it.")
                    } else {
                        Text("Removing a field takes it off every \(name) page. What’s filled in is kept, and comes back if you add the field again.")
                    }
                }
                Section {
                    Button("Add Field", systemImage: "plus") { adding = true }
                }
            }
            .surfaceBackground()
            .navigationTitle("\(type?.name ?? "") Fields")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Changes apply at once, so Close, and Edit for removing and reordering.
                ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { EditButton() }
            }
            .toolbarVerticalBehavior(.disabled)   // its bar across the top, not in the folded Duo's side column
            .sheet(item: $editing) { FieldSheet(editing: $0) }
            .sheet(isPresented: $adding) { FieldSheet(type: self.type) }
        }
    }
}

/// Adding a field to a type, either one already shared by other types or a
/// new one; or, given `editing`, changing a shared field for every type.
struct FieldSheet: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let type: UUID?
    let editing: FieldDefinition?
    @State private var name = ""
    @State private var kind = FieldDefinition.Kind.text
    @State private var options: [String] = [""]
    @State private var pageType: UUID?

    init(type: UUID? = nil, editing: FieldDefinition? = nil) {
        self.type = type
        self.editing = editing
        _name = State(initialValue: editing?.name ?? "")
        _kind = State(initialValue: editing?.kind ?? .text)
        _options = State(initialValue: (editing?.options ?? []) + [""])
        _pageType = State(initialValue: editing?.pageType)
    }

    var body: some View {
        NavigationStack {
            Form {
                if editing == nil, !shared.isEmpty {
                    Section("Shared Fields") {
                        ForEach(shared) { field in
                            Button { add(field) } label: {
                                LabeledContent(field.name) { Text(field.kind.label) }
                            }
                            .tint(.primary)
                        }
                    }
                }
                Section(editing == nil ? "New Field" : "Field") {
                    TextField("Name", text: $name)
                        .accessibilityLabel("Name")
                }
                // Its own section, titled Kind; each kind shows a sample of
                // how a page shows it.
                Picker("Kind", selection: $kind) {
                    ForEach(FieldDefinition.Kind.allCases, id: \.self) { KindRow(kind: $0).tag($0) }
                }
                .pickerStyle(.inline)
                .disabled(editing != nil)   // values already saved keep their kind
                if kind == .page {
                    Section {
                        Picker("Pages of Type", selection: $pageType) {
                            Text("Any").tag(UUID?.none)
                            ForEach(library.schema.types) { Text($0.name).tag(Optional($0.id)) }
                        }
                    }
                }
                if kind == .choice {
                    Section("Choices") {
                        ForEach(options.indices, id: \.self) { i in TextField("Choice", text: $options[i]).font(.authored(.body)) }
                        Button("Add Choice", systemImage: "plus") { options.append("") }
                    }
                }
            }
            .surfaceBackground()
            .navigationTitle(editing == nil ? "Add Field" : "Edit Field")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark", action: save).disabled(trimmed(name).isEmpty)
                }
            }
            .toolbarVerticalBehavior(.disabled)   // its bar across the top, not in the folded Duo's side column
        }
        .presentationDetents([.medium, .large])
    }

    /// Shared fields this type doesn't have yet.
    private var shared: [FieldDefinition] {
        let has = library.schema.type(type)?.fields ?? []
        return library.schema.fields.filter { !has.contains($0.id) }
    }

    private func add(_ field: FieldDefinition) {
        if let type { library.add(field, to: type) }
        dismiss()
    }

    private func save() {
        var field = editing ?? FieldDefinition(name: "", kind: kind)
        field.name = trimmed(name)
        field.options = kind == .choice ? options.map(trimmed).filter { !$0.isEmpty } : []
        field.pageType = kind == .page ? pageType : nil
        if editing != nil { library.updateField(field) } else { add(field) }
        dismiss()
    }

    private func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespaces) }
}

/// A kind in the Kind picker: its name, and a sample of how a page shows it.
/// Text kinds show their value as lists do (grey, on the right); the others
/// show their real control, for show only (not tappable). VoiceOver reads
/// just the name.
private struct KindRow: View {
    let kind: FieldDefinition.Kind
    private static let option = "Option"
    @FocusState private var focused: UUID?   // never set: the samples aren't tappable

    var body: some View {
        Group {
            switch kind {
            // Samples of what the user would write, so New York.
            case .text: LabeledContent(kind.label) { Text("A line").font(.authored(.body)) }
            case .longText:
                LabeledContent(kind.label) {
                    Text("A paragraph,\nover lines").font(.authored(.body)).multilineTextAlignment(.trailing)
                }
            case .number: LabeledContent(kind.label) { Text(42, format: .number).font(.authored(.body)) }
            default:
                LabeledContent(kind.label) {
                    FieldValueView(field: FieldDefinition(name: kind.label, kind: kind, options: [Self.option]),
                                   value: .constant(sample), focused: $focused)
                        .allowsHitTesting(false)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(kind.label)
    }

    private var sample: FieldValue? {
        switch kind {
        case .date: .date(.now)
        case .choice: .text(Self.option)
        case .toggle: .toggle(false)
        default: nil
        }
    }
}

extension FieldDefinition.Kind {
    var label: String {
        switch self {
        case .text: "Text"
        case .longText: "Long Text"
        case .number: "Number"
        case .date: "Date"
        case .choice: "Choice"
        case .toggle: "Yes or No"
        case .page: "Page"
        }
    }
}
