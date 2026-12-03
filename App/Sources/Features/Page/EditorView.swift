import SwiftUI
import WriterCore

/// One page in Edit mode (docs/design.md, Pages and a page): the page with the keyboard up
/// (`PageEditor`), and the sheets and alerts its fields ask for. Focus and Done are in the page's
/// bar (`PageScreen`), and the keyboard leaving ends Edit.
struct EditorView: View {
    @Environment(Library.self) private var library
    /// Where the keyboard starts: what he tapped where the page was read.
    let start: EditStart?
    /// How far down the page was scrolled while read, and is now.
    let scroll: PageScroll
    /// Steps into Focus mode.
    let onFocus: () -> Void
    @State private var typeName = ""
    @State private var pageName = ""

    private var newType: Binding<Bool> {
        Binding { library.fieldsRequest == .newType } set: { if !$0 { library.fieldsRequest = nil } }
    }

    /// A page field's "New Place…": the field it fills.
    private var newPageField: FieldDefinition? {
        guard case .newPage(let id)? = library.fieldsRequest else { return nil }
        return library.schema.fields.first { $0.id == id }
    }
    private var newPage: Binding<Bool> {
        Binding { newPageField != nil } set: { if !$0 { library.fieldsRequest = nil } }
    }

    /// Adding or editing a field (New Type and New Page are alerts).
    private var fieldSheet: Binding<Library.FieldsRequest?> {
        Binding {
            switch library.fieldsRequest {
            case .addField?, .editField?, .editFields?: library.fieldsRequest
            default: nil
            }
        } set: { library.fieldsRequest = $0 }
    }

    /// "New Place", or "New Page" for a field that takes any page.
    private var newPageTitle: String {
        "New \(library.schema.type(newPageField?.pageType)?.name ?? "Page")"
    }

    var body: some View {
        PageEditor(start: start, scroll: scroll, onFocus: onFocus)   // stops at the keyboard, as iOS lays pages out
            .sheet(item: fieldSheet) { request in
                switch request {
                case .addField(let type): FieldSheet(type: type)
                case .editField(let id): FieldSheet(editing: library.schema.fields.first { $0.id == id })
                case .editFields(let type): TypeFieldsSheet(type: type)
                case .newType, .newPage: EmptyView()
                }
            }
            .alert("New Type", isPresented: newType) {
                TextField("Name, such as Character or Place", text: $typeName)
                Button("Cancel", role: .cancel) { typeName = "" }
                Button("Create") {
                    let name = typeName.trimmingCharacters(in: .whitespaces)
                    if !name.isEmpty { library.addType(named: name) }
                    typeName = ""
                }
                .keyboardShortcut(.defaultAction)   // the main action, filled, as Rename's (`renameAlert`)
            } message: {
                Text("Pages of a type share its fields.")
            }
            .alert(newPageTitle, isPresented: newPage, presenting: newPageField) { field in
                TextField("Title", text: $pageName)
                Button("Cancel", role: .cancel) { pageName = "" }
                Button("Create") {
                    let title = pageName.trimmingCharacters(in: .whitespaces)
                    if !title.isEmpty {
                        let page = library.addPage(titled: title, type: field.pageType)
                        library.update { $0.values[field.id] = .page(page) }
                    }
                    pageName = ""
                }
                .keyboardShortcut(.defaultAction)
            } message: { field in
                Text("It becomes this page’s \(field.name).")
            }
    }
}
