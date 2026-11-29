import SwiftUI
import WriterCore

/// The menu of worlds: switch to one, make one, rename or delete the one open. Its dialogs are
/// `WorldDialogs`, on the screen that hosts the menu, which holds their state.
struct WorldMenu: View {
    @Environment(Library.self) private var library
    @Binding var creatingWorld: Bool
    @Binding var renamingWorld: Bool
    @Binding var deletingWorld: Bool
    @Binding var worldName: String

    var body: some View {
        Picker("World", selection: Binding { library.world.id } set: { library.open(world: $0) }) {
            ForEach(library.worlds) { Text($0.name).tag($0.id) }
        }
        Button("New World\u{2026}", systemImage: "plus") { worldName = ""; creatingWorld = true }
        Button("Rename World\u{2026}", systemImage: "pencil") { worldName = library.world.name; renamingWorld = true }
        if library.worlds.count > 1 {
            Button("Delete World\u{2026}", systemImage: "trash", role: .destructive) { deletingWorld = true }
        }
    }
}

/// The dialogs `WorldMenu` opens: New World, Rename World, Delete World, and what went wrong.
struct WorldDialogs: ViewModifier {
    @Environment(Library.self) private var library
    @Binding var creatingWorld: Bool
    @Binding var renamingWorld: Bool
    @Binding var deletingWorld: Bool
    @Binding var worldName: String
    @Binding var worldError: String?

    func body(content: Content) -> some View {
        content
        .alert("New World", isPresented: $creatingWorld) {
            TextField("Name, such as a book or a setting", text: $worldName)
                .accessibilityLabel("Name")
            Button("Cancel", role: .cancel) {}
            Button("Create") {
                let name = worldName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return }
                do { try library.newWorld(named: name) } catch { worldError = "\u{201C}\(name)\u{201D} couldn\u{2019}t be created: \(error.localizedDescription)" }
            }
        } message: {
            Text("A world has its own pages, types and fields.")
        }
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
        #if DEBUG
        .sceneShows(.newWorld, $creatingWorld)   // a scene's (Scenes/)
        #endif
    }
}
