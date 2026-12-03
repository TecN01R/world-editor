import SwiftUI

extension View {
    /// Renaming by a name he types: iOS's own alert with one field, Cancel and Rename, for a
    /// world, a kind, a page or a conversation, while `item` is set. Rename is the alert's main
    /// action, which iOS fills with the accent as its own alerts' are (Kevin, 2026-12-03, asked
    /// whether to: "Yes sure"). `rename` gets the name as typed: what an empty one means is the
    /// renamed thing's own (a conversation's name goes, and its first words name it again; a
    /// page keeps its title).
    func renameAlert<Item>(_ title: LocalizedStringKey, presenting item: Binding<Item?>, name: Binding<String>,
                           field: LocalizedStringKey = "Name", rename: @escaping (Item, String) -> Void) -> some View {
        alert(title, isPresented: Binding { item.wrappedValue != nil } set: { if !$0 { item.wrappedValue = nil } },
              presenting: item.wrappedValue) { presented in
            TextField(field, text: name).accessibilityLabel(Text(field))
            Button("Cancel", role: .cancel) {}
            Button("Rename") { rename(presented, name.wrappedValue) }.keyboardShortcut(.defaultAction)
        }
    }

    /// The same, while `isPresented`, its field called Name.
    func renameAlert(_ title: LocalizedStringKey, isPresented: Binding<Bool>, name: Binding<String>,
                     rename: @escaping (String) -> Void) -> some View {
        alert(title, isPresented: isPresented) {
            TextField("Name", text: name).accessibilityLabel(Text("Name"))
            Button("Cancel", role: .cancel) {}
            Button("Rename") { rename(name.wrappedValue) }.keyboardShortcut(.defaultAction)
        }
    }
}
