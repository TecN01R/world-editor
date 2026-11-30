import SwiftUI
import WriterCore

/// The menu of worlds: switch to one, make one, rename or delete the one open. Its dialogs are
/// `WorldDialogs`, on the screen that hosts the menu, which holds their state.
///
/// New World asks nothing (docs/design.md, Principles 5: no name to give first): it makes a
/// world at once, called "My World" or the next such name free, and opens it. He renames it
/// from this menu when he likes.
struct WorldMenu: View {
    @Environment(Library.self) private var library
    @Binding var renamingWorld: Bool
    @Binding var deletingWorld: Bool
    @Binding var worldName: String
    @Binding var worldError: String?

    var body: some View {
        Picker("World", selection: Binding { library.world.id } set: { library.open(world: $0) }) {
            ForEach(library.worlds) { Text($0.name).tag($0.id) }
        }
        Button("New World", systemImage: "plus") {
            do { try library.newWorld() } catch { worldError = "A new world couldn\u{2019}t be made: \(error.localizedDescription)" }
        }
        Button("Rename World\u{2026}", systemImage: "pencil") { worldName = library.world.name; renamingWorld = true }
        if library.worlds.count > 1 {
            Button("Delete World\u{2026}", systemImage: "trash", role: .destructive) { deletingWorld = true }
        }
    }
}

/// The dialogs `WorldMenu` opens: Rename World, Delete World, and what went wrong.
struct WorldDialogs: ViewModifier {
    @Environment(Library.self) private var library
    @Binding var renamingWorld: Bool
    @Binding var deletingWorld: Bool
    @Binding var worldName: String
    @Binding var worldError: String?

    func body(content: Content) -> some View {
        content
        .alert("Rename World", isPresented: $renamingWorld) {
            TextField("Name", text: $worldName)
                .accessibilityLabel("Name")
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                let name = worldName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return }
                do { try library.renameWorld(library.world.id, to: name) } catch { worldError = "It couldn\u{2019}t be renamed: \(error.localizedDescription)" }
            }
        }
        .confirmationDialog("Delete \u{201C}\(library.world.name)\u{201D}?", isPresented: $deletingWorld, titleVisibility: .visible) {
            Button("Delete World", role: .destructive) { library.deleteWorld(library.world.id) }
        } message: {
            let count = library.pageCount(inWorld: library.world.id)
            Text(count == 0 ? "It has no pages. This can\u{2019}t be undone."
                 : "Its \(count == 1 ? "page" : "\(count) pages") will be deleted for good, with its types and fields. This can\u{2019}t be undone.")
        }
        .alert("Couldn\u{2019}t Save the World", isPresented: Binding { worldError != nil } set: { if !$0 { worldError = nil } }) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(worldError ?? "")
        }
    }
}
