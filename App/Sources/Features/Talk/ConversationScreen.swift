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
/// the page beside it. Which conversation the one companion holds follows where he is
/// (`AppShell`), not this screen's appearing.
struct ConversationScreen: View {
    @Environment(Library.self) private var library
    @Environment(Companion.self) private var companion
    @Environment(Navigator.self) private var navigator
    let about: Talk
    @State private var clearing = false
    /// Find in Conversation's bar is up, and the messages saying what's typed in it, oldest first.
    @State private var finding = false
    @State private var found: [UUID] = []
    /// The room the find bar takes at the top, where iOS sets it there.
    @State private var findBar: CGFloat = 0

    var body: some View {
        CompanionPanel(about: about)
            .safeAreaPadding(.top, findBar)
            .safeAreaBar(edge: .bottom) {
                // While a page's own writing has the keyboard the field steps aside (docs/design.md,
                // The field), and while the find bar has it.
                if navigator.editing == nil, !navigator.focus, !finding { Box(about: about) }
            }
            .toolbar { bar }
            // Its name, for iOS's list of the screens behind when Back is held, not drawn in the bar.
            .navigationTitle(Text(verbatim: name))
            .toolbar(removing: .title)
            // Find in Conversation: iOS's find bar, each match jumped to and marked, as the
            // sidebar's search opens a message (`Navigator.revealingMessage`).
            .overlay {
                ConversationFind(isShown: $finding) { query in
                    navigator.findingText = query
                    found = matches(query)
                    return found.count
                } show: { index in
                    navigator.revealingMessage = index.flatMap { found.indices.contains($0) ? found[$0] : nil }
                } room: { findBar = $0 }
            }
            .onChange(of: finding) { _, finding in
                if !finding { navigator.findingText = "" }
            }
            #if DEBUG
            .sceneShows(.find, $finding)   // a scene's (Debug/Scenes/), as a tap would
            #endif
            // The page beside a world conversation goes with what he says (docs/design.md, The field).
            .onChange(of: navigator.navigation.pageBeside, initial: true) { _, page in
                if about.isWorld { companion.inView = page }
            }
    }

    /// What the conversation is called: the name he gave it or his first words, as the sidebar
    /// lists it; a page's own, by its page.
    private var name: String {
        switch about {
        case .world(let id):
            companion.worldConversations.first { $0.page == id }?.title ?? "New Conversation"
        case .page(let id):
            "Talk about \(library.page(id)?.document.displayName ?? "")"
        }
    }

    /// The messages where `query` is said, his or the companion's, oldest first.
    private func matches(_ query: String) -> [UUID] {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        return companion.conversation.turns.filter { turn in
            [turn.answer, turn.question].compactMap { $0 }.contains { $0.localizedStandardContains(query) }
        }.map(\.id)
    }

    @ToolbarContentBuilder private var bar: some ToolbarContent {
        // Find in More, as Notes' Find in Note is: a search button at the foot is for screens that
        // list things, and here the message field is at the foot (docs/design.md, Search).
        ToolbarItemGroup(placement: .secondaryAction) {
            Button("Find in Conversation", systemImage: Symbols.find) { finding = true }
                .disabled(companion.conversation.turns.isEmpty)
        }
        // New Conversation in the bar itself, as Claude's and ChatGPT's compose button is (Kevin,
        // 2026-11-30, of it alone in a menu: "Why is this relegated to a menu item?").
        if case .page = about {
            ToolbarItem(placement: .primaryAction) {
                Button("New Conversation", systemImage: Symbols.newConversation) { clearing = true }
                    .disabled(companion.conversation.turns.isEmpty)
                    // On the button, so iOS's dialog comes from it (Kevin, 2026-11-30, of it
                    // pointing at the field: "This placement makes no sense").
                    .confirmationDialog("Start this page\u{2019}s conversation again?", isPresented: $clearing, titleVisibility: .visible) {
                        Button("New Conversation", role: .destructive) {
                            if case .page(let page) = about { companion.resetConversation(about: page, in: library) }
                        }
                    } message: {
                        Text("What it put into the page stays in it.")
                    }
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
