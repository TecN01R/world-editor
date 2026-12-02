import SwiftUI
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
    /// Beside its page (the inspector, unfolded), not the screen in front.
    var beside = false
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
            .nameForBack(beside ? "" : name)   // for iOS's list of the screens behind when Back is held; beside, nothing's behind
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
        // Find in the foot's trailing corner, as a page's is (Kevin, 2026-12-01: "Search can't be
        // at the bottom here?"; docs/design.md, The shell). Not while a page is beside it unfolded:
        // the page's own Find is in that corner, and the two were side by side (CI's render).
        if !beside, navigator.folded || !navigator.besideShown {
            ToolbarSpacer(.flexible, placement: .bottomBar)
            ToolbarItem(placement: .bottomBar) {
                Button("Find in Conversation", systemImage: Symbols.find) { finding = true }
                    .disabled(companion.conversation.turns.isEmpty)
            }
        }
        // No New Conversation in a conversation (Kevin, 2026-12-01: "I don't want or need a new
        // conversation button from within an existing one"): a new one of the world's is the
        // sidebar's compose button. A page's one conversation is reset, asking first ("and reset
        // conversation in a pages"); it has nothing else, so no More.
        if beside {
            // Beside its page it's put away, as the page beside a conversation is; and Find is in
            // its bar, an island of its own: at the inspector's foot it lay over the field's
            // Send (CI's render, 2026-12-02).
            ToolbarItem(placement: .cancellationAction) {
                Button("Close", systemImage: Symbols.close) { navigator.closeBeside() }
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Find in Conversation", systemImage: Symbols.find) { finding = true }
                    .disabled(companion.conversation.turns.isEmpty)
            }
            ToolbarSpacer(.fixed, placement: .primaryAction)
        }
        if case .page = about {
            ToolbarItem(placement: .primaryAction) {
                Button("Reset Conversation", systemImage: Symbols.resetConversation, role: .destructive) { clearing = true }
                    .disabled(companion.conversation.turns.isEmpty)
                    // On the button, so iOS's dialog grows out of it in its glass (Kevin, 2026-12-01:
                    // "Can't this be one of those dynamic Liquid Glass button dialogs", "The reset").
                    .confirmationDialog("Reset this page\u{2019}s conversation?", isPresented: $clearing, titleVisibility: .visible) {
                        Button("Reset", role: .destructive) {
                            if case .page(let page) = about { companion.resetConversation(about: page, in: library) }
                        }
                    } message: {
                        Text("What it put into the page stays in it.")
                    }
            }
        } else {
            // More as a menu button of its own, not iOS's own overflow (`.secondaryAction`), which
            // joined the island of the button before it, Find's while Find was in this bar,
            // whatever the space between (Kevin's screenshot, 2026-12-01).
            ToolbarItem(placement: .primaryAction) {
                Menu("More", systemImage: Symbols.more) {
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
