import Combine
import SwiftUI
import WriterCore

/// One page, in Edit mode or Focus mode.
struct EditorView: View {
    @Environment(Library.self) private var library
    @State private var showMentions = false
    @State private var typeName = ""
    @State private var pageName = ""
    @Binding var focusMode: Bool
    @Binding var focusControls: Bool
    let chromeHidden: Bool
    /// Back to reading the page (`EntryView`).
    let read: () -> Void

    private var newType: Binding<Bool> {
        Binding { library.fieldsRequest == .newType } set: { if !$0 { library.fieldsRequest = nil } }
    }

    /// The keyboard is up (in Focus mode, only ever its writing's).
    @State private var typing = false
    /// The page has the keyboard (its writing, title or a field), not anything else (search
    /// in the pages list, an alert): the toolbar is for editing then.
    @State private var editing = false
    /// The page's writing has the keyboard (not its title or a field).
    @State private var writing = false

    /// Closes the keyboard (the iPhone keyboard has no key for it) and, in
    /// Focus, leaves it: Focus is for editing, so there's nothing to stay for.
    private var doneButton: some View {
        Button("Done", systemImage: "checkmark") {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            // Done now, not when the keyboard's notice arrives: the page coming
            // back from Focus would otherwise take the keyboard straight back.
            typing = false
            if focusMode { withAnimation(.smooth(duration: 0.3)) { focusMode = false } }
        }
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
        ZStack {
            if focusMode {
                FocusEditor(showsControls: $focusControls)
                    .ignoresSafeArea()   // the whole display; bars appear over it
                    .transition(.opacity)
            } else {
                PageEditor(keepsKeyboard: typing, onWriting: { writing = $0 }, onEditing: { editing = $0 }) {   // stops at the keyboard, as iOS lays pages out
                    withAnimation(.smooth(duration: 0.3)) { focusMode = true }
                }
                    .transition(.opacity)
                    .onDisappear { (editing, writing) = (false, false) }   // to Focus mode, which has its own
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        // Focus is a mode you step into, so revealing its controls shows only
        // a close button, as full-screen modes do on iOS; no back arrow or
        // sidebar button. The bar draws over the writing, which ignores the
        // safe area and so never reflows.
        .toolbar(chromeHidden ? .hidden : .automatic, for: .navigationBar)
        .navigationBarBackButtonHidden(focusMode)
        .toolbar(removing: focusMode ? .sidebarToggle : nil)
        // While the page has the keyboard, Done shows, as in Notes. Focus is for
        // writing, so the keyboard going down (Done, or swiped away) leaves it (Kevin).
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            typing = false
            if focusMode { withAnimation(.smooth(duration: 0.3)) { focusMode = false } }
        }
        .sheet(isPresented: $showMentions) { MentionsView() }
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
        } message: { field in
            Text("It becomes this page’s \(field.name).")
        }
        #if DEBUG
        .sceneShows(.mentions, $showMentions)   // a scene's (Scenes/), as a tap would
        #endif
        .toolbar {
            if focusMode {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Exit Focus", systemImage: "arrow.down.right.and.arrow.up.left") {
                        withAnimation(.smooth(duration: 0.3)) { focusMode = false }
                    }
                    .keyboardShortcut(.cancelAction)
                }
                // Done here also leaves Focus, an editing-only mode (Kevin).
                if typing { ToolbarItem(placement: .confirmationAction) { doneButton } }
            } else if editing {
                // Editing the page, folded and unfolded alike (Kevin, 2026-11-24): Back or the
                // sidebar button, Focus, and Done (the iPhone keyboard has no key to close it),
                // each its own button, never in "•••". Read and More wait for
                // the keyboard to go down: folded, the side column above the keyboard holds
                // only three buttons (with a menu as well, iOS put Done in a "•••" of its own;
                // "just looks terrible"). (Swapping the bar while any keyboard was up, search's
                // or an alert's, hid the sidebar button.)
                // Focus is for the writing: offered only while it has the keyboard, not the
                // title or a field (Kevin). Where iOS puts the bar's buttons, with Done (Kevin,
                // 2026-11-24).
                if writing {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Focus Mode", systemImage: "arrow.up.left.and.arrow.down.right") {
                            withAnimation(.smooth(duration: 0.3)) { focusMode = true }
                        }
                    }
                    .visibilityPriority(.high)
                }
                ToolbarItem(placement: .confirmationAction) { doneButton }
            } else {
                // Read is the screen's one main action, pinned; the rest in More (docs/design.md).
                ToolbarItem(placement: .topBarPinnedTrailing) { Button("Read", systemImage: "book", action: read) }
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Mentions", systemImage: "at") { showMentions = true }
                    } label: { Label("More", systemImage: "ellipsis") }
                }
            }
        }
    }
}
