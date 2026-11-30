import SwiftUI
import DesignTokens
import WriterCore

/// Which conversation: one of the world's (docs/design.md, Talk), or a page's own, which sees
/// that page and nothing else and files into it alone (The shell).
enum Talk: Hashable {
    case world(UUID)
    case page(UUID)

    var isWorld: Bool { if case .world = self { true } else { false } }

    /// What it's about, as the companion takes it: the world as a whole (a stand-in page,
    /// `Library.worldSubject`), or the page.
    @MainActor func subject(in library: Library) -> WriterCore.Document {
        switch self {
        case .world(let id): library.worldSubject(id)
        case .page(let id): library.page(id)?.document ?? WriterCore.Document(id: id)
        }
    }
}

/// A conversation with its field at the foot: one of the world's, or a page's own, pushed, with
/// the page beside it. Opened in the one companion whenever it comes into view, so the
/// conversation it holds is always the one in view.
struct ConversationScreen: View {
    @Environment(Library.self) private var library
    @Environment(Companion.self) private var companion
    @Environment(Navigator.self) private var navigator
    let about: Talk
    @State private var clearing = false

    var body: some View {
        CompanionPanel(about: about)
            .safeAreaBar(edge: .bottom) {
                // While a page's own writing has the keyboard the field steps aside (docs/design.md, The field).
                if navigator.editing == nil, !navigator.focus { Box(about: about) }
            }
            .toolbar { bar }
            .onAppear(perform: open)
            .onChange(of: about) { open() }
            // The page beside a world conversation goes with what he says (docs/design.md, The field).
            .onChange(of: navigator.navigation.pageBeside, initial: true) { _, page in
                if about.isWorld { companion.inView = page }
            }
            .confirmationDialog("Start this page\u{2019}s conversation again?", isPresented: $clearing, titleVisibility: .visible) {
                Button("New Conversation", role: .destructive) {
                    if case .page(let page) = about { companion.resetConversation(about: page, in: library) }
                }
            } message: {
                Text("What it put into the page stays in it.")
            }
    }

    private func open() {
        switch about {
        case .world(let id):
            companion.open(library.worldSubject(id), in: library, aboutWorld: true)
            library.lastWorldConversation = id
        case .page(let id):
            guard let page = library.page(id)?.document else { return }
            companion.inView = nil
            companion.open(page, in: library)
        }
    }

    @ToolbarContentBuilder private var bar: some ToolbarContent {
        // New Conversation in the bar itself, as Claude's and ChatGPT's compose button is (Kevin,
        // 2026-11-30, of it alone in a menu: "Why is this relegated to a menu item?").
        if case .page = about {
            ToolbarItem(placement: .primaryAction) {
                Button("New Conversation", systemImage: Symbols.newConversation) { clearing = true }
                    .disabled(companion.conversation.turns.isEmpty)
            }
        } else {
            ToolbarItem(placement: .primaryAction) {
                Button("New Conversation", systemImage: Symbols.newConversation) { navigator.open(.conversation(UUID())) }
            }
            ToolbarItemGroup(placement: .secondaryAction) {
                Toggle(isOn: Binding { companion.looksUp } set: { companion.looksUp = $0 }) {
                    Label("Look Things Up", systemImage: Symbols.lookUp)
                }
                Button("Changes", systemImage: Symbols.changes) { navigator.showing = .changes }
                    .disabled(!companion.conversation.turns.contains { !($0.filed?.isEmpty ?? true) })
                Button("Instructions\u{2026}", systemImage: Symbols.instructions) { navigator.showing = .instructions }
                ShareLink("Share Conversation", item: transcript)
                    .disabled(companion.conversation.turns.isEmpty)
            }
        }
    }

    /// The conversation as text, to share.
    private var transcript: String {
        let header = "World Editor companion on \u{201C}\(library.world.name)\u{201D} (\(Companion.modelName))"
        let turns = companion.conversation.turns.flatMap { turn -> [String] in
            let files = (turn.attached ?? []).map { "[Attached: \($0.name)] " }.joined()
            return (turn.question.isEmpty ? [] : ["Companion: \(turn.question)"]) + (turn.answer.map { ["Me: " + files + $0] } ?? [])
        }
        return ([header] + turns).joined(separator: "\n\n")
    }
}
