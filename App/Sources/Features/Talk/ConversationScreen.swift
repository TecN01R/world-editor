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
    /// Finding in the conversation (Kevin, 2026-11-30: "I want the search in the conversation
    /// itself to do the same jump"): what's looked for, and which of its matches is shown.
    @State private var finding = ""
    @State private var match = 0

    var body: some View {
        CompanionPanel(about: about)
            .safeAreaBar(edge: .bottom) {
                // While a page's own writing has the keyboard the field steps aside (docs/design.md, The field).
                if navigator.editing == nil, !navigator.focus { Box(about: about) }
            }
            .toolbar { bar }
            // iOS's search, as a button at the foot that opens its field (docs/design.md, Search
            // at the foot): each match jumped to and marked, the newest first, as the sidebar's
            // search opens a message (`Navigator.revealingMessage`).
            // Declared from behind the screen, so it can go while he types a message without the
            // conversation being made again: with the keyboard up iOS lifts its button over the
            // keyboard, into the bar's other buttons, their glass running together (Kevin,
            // 2026-11-30: "What's this mutant sidebar"; leaving out only the button's place in
            // the bar changed nothing, CI's renders of the same day).
            .background {
                if !navigator.composing {
                    Color.clear
                        .searchable(text: $finding, prompt: "Find in Conversation")
                        .searchToolbarBehavior(.minimize)
                }
            }
            .onChange(of: finding) {
                match = max(0, matches.count - 1)
                show()
            }
            .onSubmit(of: .search) { step(-1) }
            // The page beside a world conversation goes with what he says (docs/design.md, The field).
            .onChange(of: navigator.navigation.pageBeside, initial: true) { _, page in
                if about.isWorld { companion.inView = page }
            }
    }

    /// The messages where what's looked for is said, his or the companion's, oldest first.
    private var matches: [UUID] {
        guard !finding.trimmingCharacters(in: .whitespaces).isEmpty else { return [] }
        return companion.conversation.turns.filter { turn in
            [turn.answer, turn.question].compactMap { $0 }.contains { $0.localizedStandardContains(finding) }
        }.map(\.id)
    }

    /// The match shown, jumped to and marked.
    private func show() {
        let found = matches
        guard found.indices.contains(match) else { return }
        navigator.revealingMessage = found[match]
    }

    /// The match `by` away: back to older messages, or on to newer, going round.
    private func step(_ by: Int) {
        let count = matches.count
        guard count > 0 else { return }
        match = (match + by + count) % count
        show()
    }

    @ToolbarContentBuilder private var bar: some ToolbarContent {
        // Not while he's typing a message, as the search itself.
        if !navigator.composing {
            DefaultToolbarItem(kind: .search, placement: .bottomBar)
        }
        if matches.count > 1 {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Previous Match", systemImage: Symbols.previousMatch) { step(-1) }
                Button("Next Match", systemImage: Symbols.nextMatch) { step(1) }
            }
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
