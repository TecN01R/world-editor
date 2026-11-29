import SwiftUI
import WriterCore

/// The Duo's column (docs/design.md, The two leaves): the strip at the display's trailing edge that
/// iOS keeps in every pose, where the clock is, and where iOS itself puts a bar's buttons, one
/// under another from under the clock. The app's few controls that aren't words of his stand
/// there, placed by iOS: folded, the other leaf; New Page; and iOS's own overflow menu with
/// the rest. (The column stood empty, the controls crowded into the box and the foot of the
/// front page; Kevin, 2026-11-29: "The UI also makes horrible use of the side area on the
/// Duo".) Hidden in Focus mode, as every bar is.
struct ColumnBar: ViewModifier {
    @Environment(Library.self) private var library
    @Environment(Companion.self) private var companion
    @Environment(Router.self) private var router
    /// Both leaves show: there is no other leaf to turn to.
    let two: Bool

    func body(content: Content) -> some View {
        content
            .toolbar {
                if !two {
                    // The other leaf: how he turns, folded (the leaves no longer turn by a swipe,
                    // which a row's own swipe to delete needs).
                    let toWorld = router.place.tab == .talk
                    ToolbarItem(placement: .primaryAction) {
                        Button(toWorld ? "World" : "Talk", systemImage: toWorld ? Symbols.world : Symbols.talk) {
                            router.turn(to: toWorld ? .world : .talk)
                        }
                        .accessibilityHint(toWorld ? "Shows your world" : "Shows the conversation")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("New Page", systemImage: Symbols.newPage, action: newPage)
                        .keyboardShortcut("n")
                }
                // iOS's own overflow menu ("More"), in the order a reader needs them.
                ToolbarItemGroup(placement: .secondaryAction) {
                    Button("Connections", systemImage: Symbols.connections) { open(.connections) }
                    if !library.recentlyDeleted.isEmpty {
                        Button("Recently Deleted", systemImage: Symbols.delete) { open(.recentlyDeleted) }
                    }
                    Toggle(isOn: Binding { companion.looksUp } set: { companion.looksUp = $0 }) {
                        Label("Look Things Up", systemImage: Symbols.lookUp)
                    }
                    Button("Changes", systemImage: Symbols.changes) { router.showing = .changes }
                        .disabled(!companion.conversation.turns.contains { !($0.filed?.isEmpty ?? true) })
                    Button("Instructions\u{2026}", systemImage: Symbols.instructions) { router.showing = .instructions }
                    ShareLink("Share Conversation", item: transcript)
                        .disabled(companion.conversation.turns.isEmpty)
                }
            }
            .toolbar(removing: .title)
            .toolbar(router.focus ? .hidden : .automatic, for: .navigationBar)
    }

    /// One of World's own screens, in front.
    private func open(_ route: Place.WorldRoute) {
        router.open(route)
        router.turn(to: .world)
    }

    /// A new page, in World, open ready to write on: the keyboard in its title (`PageEditor.begin`).
    private func newPage() {
        library.newPage()
        guard let page = library.selection else { return }
        router.turn(to: .world)
        router.follow(to: page)   // which opens it to be read...
        router.editing = page     // ...so Edit is asked for after
    }

    /// The conversation as plain text, to paste anywhere: who said what, and which model replied.
    private var transcript: String {
        let header = "World Editor companion on \u{201C}\(library.world.name)\u{201D} (\(Companion.modelName))"
        let turns = companion.conversation.turns.flatMap { turn -> [String] in
            let files = (turn.attached ?? []).map { "[Attached: \($0.name)] " }.joined()
            return (turn.question.isEmpty ? [] : ["Companion: \(turn.question)"]) + (turn.answer.map { ["Me: " + files + $0] } ?? [])
        }
        return ([header] + turns).joined(separator: "\n\n")
    }
}

extension View {
    /// The app's controls in the Duo's column (`ColumnBar`).
    func columnBar(two: Bool) -> some View { modifier(ColumnBar(two: two)) }
}
