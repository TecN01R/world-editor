import CoreSpotlight
import SwiftUI
import WidgetKit   // NSUserActivityTypeLiveActivity
import DesignTokens
import WriterCore

/// The whole app (docs/design.md, The shell), as the Claude and ChatGPT apps are on the Duo, in
/// iOS's own parts (Kevin, 2026-11-30: "Completely stock, Liquid Glass"): a split view, the
/// sidebar beside what's open (a conversation, Pages or Connections, with the screens pushed over
/// it: a page, a page's own conversation); beside a conversation, in the inspector, the page it
/// opened, as Claude opens an artifact beside its chat. Folded, iOS makes the split view one stack,
/// the sidebar a screen of its own, and a page opened from a conversation covers it, as Claude's
/// artifact takes the display folded. iOS owns the split view's layout: the app writes only its two
/// bindings, never a column's width (the 2026-11-24 rotation crash came from writing both).
struct AppShell: View {
    @Environment(Library.self) private var library
    @Environment(Companion.self) private var companion
    @Environment(Navigator.self) private var navigator
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.horizontalSizeClass) private var width
    @State private var columns = NavigationSplitViewVisibility.automatic
    /// Folded, which column is in front: what's open (so the app opens in his conversation), or
    /// the sidebar. The split view's own state, as Apple's examples keep it (read through a
    /// computed binding, a change to it never reached the split view).
    @State private var compactColumn = NavigationSplitViewColumn.detail
    /// The page in Edit as it was when he began, to keep what he changed in its history.
    @State private var editBegan: WriterCore.Document?

    /// In Focus mode everything but the writing hides (the status bar, the home indicator)
    /// until a tap outside the text brings it back. VoiceOver users keep the controls.
    private var chromeHidden: Bool { navigator.focus && !navigator.focusControls && !voiceOver }

    var body: some View {
        @Bindable var navigator = navigator
        NavigationSplitView(columnVisibility: $columns, preferredCompactColumn: $compactColumn) {
            Sidebar()
        } detail: {
            NavigationStack(path: $navigator.path) {
                // The page beside belongs to the conversation in front: the world's, at the
                // stack's root, or a page's own, pushed. (On the stack itself it showed only
                // beside the root: render of 2026-11-30.)
                withBeside(space, when: navigator.path.isEmpty)
                    .navigationDestination(for: Navigation.Route.self, destination: screen)
            }
            // Made afresh for each place chosen in the sidebar: folded, a stack kept from one to the
            // next lost its screen's bar buttons (Kevin's screenshots, 2026-11-30: Pages with no +
            // or More, a conversation with no New Conversation).
            .id(navigator.space)
        }
        .navigationSplitViewStyle(.balanced)
        // (Trial, 2026-11-30: the inspector on the split view itself, not on a screen in it.)
        .inspector(isPresented: beside(when: Self.tries("outside") && width == .regular)) {
            NavigationStack { PageBeside() }.besideWidth()
        }
        .onChange(of: navigator.sidebarInFront, initial: true) { _, inFront in compactColumn = inFront ? .sidebar : .detail }
        .onChange(of: compactColumn) { _, column in navigator.sidebarInFront = column == .sidebar }
        .onChange(of: width, initial: true) { _, width in navigator.folded = width == .compact }
        // Unfolded, the sidebar steps out of the way while something is beside, as Claude's
        // does for an artifact, and comes back when it goes.
        .onChange(of: navigator.besideShown) { _, shown in
            guard width == .regular else { return }
            withAnimation(.smooth(duration: Motion.standard)) { columns = shown ? .detailOnly : .automatic }
        }
        // Focus mode takes the whole display, over everything.
        .fullScreenCover(isPresented: $navigator.focus) {
            FocusScreen()
                .statusBarHidden(chromeHidden)
                .persistentSystemOverlays(chromeHidden ? .hidden : .automatic)
        }
        // Open while the app is, so it has the model ready before he sends, and files what he
        // said (`Companion.isOpen`).
        .onAppear { companion.isOpen = true }
        // Each world has its own conversations, and its own place kept (`Navigator.enter`): it
        // opens in the conversation he was last in.
        .task(id: library.world.id) {
            companion.loadWorldConversations(in: library)
            let conversation = library.lastWorldConversation ?? companion.worldConversations.first?.page ?? UUID()
            let talks = Set(companion.worldConversations.map(\.page))
            navigator.enter(world: library.world.id, conversation: conversation,
                            hasPage: library.order.contains, hasConversation: { talks.contains($0) || $0 == conversation })
        }
        // A page deleted leaves where he is (`Navigation.prune`).
        .onChange(of: library.order) { _, order in
            let ids = Set(order)
            navigator.prune(hasPage: ids.contains, hasConversation: { _ in true })
        }
        // The page he's looking at is the library's open page, which the editors read and whose
        // leaving discards an empty page; a page the library opens itself (a new page) is pushed.
        .onChange(of: navigator.page, initial: true) { _, page in
            if library.selection != page { library.selection = page }
        }
        .onChange(of: library.selection) { _, page in
            if let page, page != navigator.page { navigator.push(.page(page)) }
            if page != navigator.editing { navigator.editing = nil }
        }
        // Coming back to the app opens nothing: it's where he left it. Only a tap on the
        // download's Live Activity shows the download, in the conversation (Kevin, 2026-11-24).
        .onContinueUserActivity(NSUserActivityTypeLiveActivity) { _ in
            guard companion.download != nil, !navigator.focus, let id = navigator.conversation else { return }
            navigator.open(.conversation(id))
        }
        // A page chosen in the system's Spotlight search opens here. A result's id is a
        // passage's, "<page>/<part>" (`Search.Item`).
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            if let id = (activity.userInfo?[CSSearchableItemActivityIdentifier] as? String)
                .flatMap(Search.Item.init(id:))?.page {
                library.open(page: id)   // switching to its world if need be
                navigator.reveal(page: id)
            }
        }
        // Files this version couldn't read (a newer version's, or damaged): said once, kept as they are.
        .alert("Some of This World Couldn\u{2019}t Be Read", isPresented: Binding { !library.unreadable.isEmpty } set: { shown in
            if !shown { library.unreadable = [] }
        }) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("World Editor couldn\u{2019}t read \(library.unreadable.formatted(.list(type: .and))). They may be from a newer version of the app, or damaged. They\u{2019}re kept exactly as they are and nothing is saved over them, so a version that reads them shows them again.")
        }
        .sheet(item: $navigator.showing) { sheet in
            switch sheet {
            case .changes: ChangesView().environment(library).environment(companion)
            case .instructions: CompanionInstructions().environment(companion)
            }
        }
        #if DEBUG
        .sceneShows(.changes) { navigator.showing = .changes }   // a scene's (Debug/Scenes/), as a tap would
        .sceneShows(.instructions) { navigator.showing = .instructions }
        .sceneShows(.conversations) { navigator.sidebarInFront = true }
        .sceneShows(.focusControls, $navigator.focusControls)
        #endif
        // The companion holds the conversation in view: a page's own when that's in front, else
        // the world's that's open. Followed from where he is, not from a screen appearing,
        // which folded didn't always happen (Kevin, 2026-11-30: "Conversations aren't loading").
        .onChange(of: talkInView, initial: true) { _, talk in open(talk) }
        // An edit of his, from Edit to done (Focus mode within it), is one entry in the page's
        // history (`PageHistory`).
        .onChange(of: navigator.editing, initial: true) { _, page in
            if let began = editBegan, began.id != page, let now = library.page(began.id)?.document {
                library.record(began, now, by: .you)
            }
            editBegan = page.flatMap { library.page($0)?.document }
        }
        // Entering Focus mode, its controls show and then fade on their usual timer.
        .onChange(of: navigator.focus) { _, focus in navigator.focusControls = focus }
    }

    /// The conversation in view.
    private var talkInView: Talk? {
        if let page = navigator.navigation.talkingAbout { return .page(page) }
        return navigator.conversation.map(Talk.world)
    }

    /// Opens `talk` in the one companion.
    private func open(_ talk: Talk?) {
        switch talk {
        case .world(let id)?:
            companion.open(library.worldSubject(id), in: library, aboutWorld: true)
            library.lastWorldConversation = id
        case .page(let id)?:
            guard let page = library.page(id)?.document else { return }
            companion.inView = nil
            companion.open(page, in: library)
        case nil: break
        }
    }

    /// What's open beside the sidebar.
    @ViewBuilder private var space: some View {
        switch navigator.space {
        case .conversation(let id)?: ConversationScreen(about: .world(id))
        case .pages?: PagesSpace()
        case .connections?:
            WorldMapView { navigator.push(.page($0)) }
                .navigationTitle("Connections")
        case nil: Color.clear
        }
    }

    /// A screen pushed over the space.
    @ViewBuilder private func screen(_ route: Navigation.Route) -> some View {
        switch route {
        case .page(let id): PageScreen(page: id)
        case .recentlyDeleted: RecentlyDeleted()
        case .talk(let page): withBeside(ConversationScreen(about: .page(page)), when: navigator.navigation.talkingAbout == page)
        }
    }

    /// `conversation` with the page beside it while it's the screen in front: unfolded in the
    /// inspector, a column beside it; folded over the whole display, its buttons in the Duo's side
    /// column, as Claude's artifact (Kevin, 2026-11-30: "Here's how an artifact opens in Claude,
    /// consuming the screen with buttons like close on the side"; "Tapping on links in the
    /// conversation no longer opens the page like Artifacts in Claude"). Only the cover has a
    /// navigation stack of its own, for its bar: iOS keeps the inspector's content alive while it's
    /// hidden, so a stack in it sat in the split view's column all along and crashed SwiftUI
    /// whenever a page or conversation opened; a cover is made only while it shows, in a
    /// presentation of its own.
    /// Folded, the conversation has no inspector at all: one attached, even closed, took every
    /// bar button but Back from the screen (CI's renders of 2026-11-30, the shell's parts left
    /// out one by one; Kevin: "The buttons are all fucked up throughout the app"). So folding
    /// makes the conversation's screen again.
    @ViewBuilder private func withBeside(_ conversation: some View, when inFront: Bool) -> some View {
        if width == .compact {
            conversation.fullScreenCover(isPresented: beside(when: inFront)) {
                NavigationStack { PageBeside() }
            }
        } else if Self.tries("outside") {
            conversation
        } else if Self.tries("row") {
            // (Trial: the page in a row with the conversation, no inspector.)
            HStack(spacing: 0) {
                conversation
                if inFront, navigator.besideShown {
                    Divider()
                    PageBeside().frame(minWidth: Layout.besideNarrowest, idealWidth: Layout.besideIdeal, maxWidth: Layout.besideWidest)
                }
            }
        } else {
            conversation.inspector(isPresented: beside(when: inFront)) {
                PageBeside().besideWidth()
            }
        }
    }

    /// A temporary experiment (2026-11-30): unfolded, the inspector on a stack's first screen takes
    /// that screen's bar buttons too (Kevin: "Where are any of the buttons for this chat???
    /// Unfolded???"). Debug scenes launched with `-shell <way>` try other ways to put the page
    /// beside. Release builds try none. Goes once it's found.
    private static func tries(_ way: String) -> Bool {
        #if DEBUG
        UserDefaults.standard.string(forKey: "shell") == way
        #else
        false
        #endif
    }

    /// Whether the page beside shows, where `here` holds; put away, it closes.
    private func beside(when here: Bool) -> Binding<Bool> {
        Binding { here && navigator.besideShown } set: { if !$0 { navigator.closeBeside() } }
    }
}
