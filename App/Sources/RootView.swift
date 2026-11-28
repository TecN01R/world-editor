import Combine
import CoreSpotlight
import SwiftUI
import WidgetKit   // NSUserActivityTypeLiveActivity
import WriterCore

/// The world's conversation, its Connections or its Pages, or a page opened from one of them,
/// with the drawer beside it (`Drawer`). The conversation is where the author starts (Kevin,
/// 2026-11-27: "I want to write it conversationally or in any messy way ... and that populates
/// my pages"), and the last one they were in is where the app opens; the pages are where they
/// read their world. Folded, it's a stack (the drawer, then what's in front); unfolded, the
/// drawer slides over. Controls are standard toolbar items, so on iPhone Duo the system lays
/// them out in the side column.
struct RootView: View {
    /// What's in front when no page is open.
    enum Screen { case conversation, connections, pages }

    @Environment(Library.self) private var library
    @Environment(Companion.self) private var companion
    /// Where the author is: the screen, the conversation, the page and its mode (`Router`).
    @Environment(Router.self) private var router
    @State private var column: NavigationSplitViewColumn = Self.opensOnDrawer ? .sidebar : .detail
    /// Unfolded, the drawer is closed once the app has opened: the conversation (or page) in
    /// front, the drawer a tap away (open where a scene starts with it, `LaunchStart.drawer`).
    @State private var columns: NavigationSplitViewVisibility = Self.opensOnDrawer ? .all : .detailOnly
    /// `settleList` has run, or isn't wanted: a scene that opens elsewhere stays where it opens.
    @State private var listSettled = !Self.opensAsLeft
    /// The drawer as it was before Focus mode put it away, to put back after.
    @State private var columnsBeforeFocus: NavigationSplitViewVisibility?
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    /// Regular unfolded, where the drawer slides over; compact folded, where it's a stack.
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// The app opens on the drawer, for its first layout before the conversation takes its
    /// place (`settleList`). A scene that opens elsewhere opens where it's shown: on the drawer
    /// only if it shows the drawer.
    private static var opensOnDrawer: Bool { opensAsLeft || LaunchStart.current.drawer }
    /// The app opens as it was left: no scene, or one that starts where the app does.
    private static var opensAsLeft: Bool { LaunchStart.current == LaunchStart() }

    /// In Focus mode everything but the writing hides (bars, status, home
    /// indicator, drawer) until a tap outside the text brings it back.
    /// VoiceOver users keep the controls: hidden ones would be unreachable.
    private var chromeHidden: Bool { router.focus && !router.focusControls && !voiceOver }

    /// What's in front when no page is open, and what a page opened from it goes back to: the
    /// router's place, as this shell has it (Talk is the conversation; World is Connections when
    /// its trail starts there, else Pages).
    private var screen: Screen {
        switch router.place.tab {
        case .talk: .conversation
        case .world: router.place.world.first == .connections ? .connections : .pages
        }
    }

    /// The screen in front, or nil while a page is open.
    private var inFront: Screen? { library.selection == nil ? screen : nil }

    var body: some View {
        @Bindable var router = router
        // Focus mode takes the whole display: the drawer steps aside when unfolded.
        NavigationSplitView(columnVisibility: $columns, preferredCompactColumn: $column) {
            Drawer(titleInBar: sizeClass == .regular, current: inFront,
                   currentConversation: inFront == .conversation ? router.conversation : nil,
                   newConversation: startConversation,
                   openConversation: { id in open { router.showConversation(id) } },
                   openConnections: { open { router.showConnections() } }, openPages: { open { router.showPages() } })
            .onAppear(perform: settleList)
        } detail: {
            detail
        }
        // Unfolded, the drawer slides over the page, in portrait and landscape alike, never
        // squeezing it (Kevin, 2026-11-24: "the drawer would slide over instead").
        .navigationSplitViewStyle(.prominentDetail)
        // Coming back to the app (its icon, the app switcher) opens nothing: it's where
        // the author left it, even while the companion's download runs. Only a tap on the
        // download's Live Activity shows the download (Kevin, 2026-11-24), in the world's
        // conversation, where the companion is. That Live Activity is iOS's own (the
        // continued-processing task), which documents no signal for the tap; if iOS sends
        // the Live Activity user activity, as for any Live Activity without a link, this
        // catches it.
        .onContinueUserActivity(NSUserActivityTypeLiveActivity) { _ in
            trialLog("LIVE ACTIVITY tap, download \(companion.download != nil)")   // TRIAL: does iOS send it?
            guard companion.download != nil, !router.focus else { return }
            open { router.showConversation() }
        }
        // Each world has its own conversations; the last one open is shown, else the newest,
        // else a new one.
        .task(id: library.world.id) {
            companion.loadWorldConversations(in: library)
            router.setConversation(library.lastWorldConversation ?? companion.worldConversations.first?.page ?? UUID())
        }
        // The router says which page is shown; the library's `selection` is the page open, which
        // the editors read and whose leaving discards an empty page. So the one follows the other:
        // a page the router shows is opened in the library, and a page the library opens or
        // leaves itself (a new page, a Spotlight result, the open page deleted, another world
        // opened) is shown or left by the router. Each side is changed only when it differs from
        // the other, so once they agree neither fires again. The page on screen is the library's
        // (`detail`), so it is never shown with another page's contents.
        .onChange(of: router.pageShown, initial: true) { _, page in
            if library.selection != page { library.selection = page }
        }
        .onChange(of: library.selection, initial: true) { _, page in
            if page != router.pageShown { router.showPage(page) }
            // Another page opens to be read; the editor is for the page it was asked for on.
            if page != router.editing { router.editing = nil }
        }
        // Applied at the root: status bar visibility is decided by the top controller.
        .statusBarHidden(chromeHidden)
        // Files this version couldn't read (a newer version's, or damaged): said once, kept as they are.
        .alert("Some of This World Couldn’t Be Read", isPresented: Binding { !library.unreadable.isEmpty } set: { shown in
            if !shown { library.unreadable = [] }
        }) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("World Editor couldn’t read \(library.unreadable.formatted(.list(type: .and))). They may be from a newer version of the app, or damaged. They’re kept exactly as they are and nothing is saved over them, so a version that reads them shows them again.")
        }
        // A page chosen in the system's Spotlight search opens here.
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            if let id = (activity.userInfo?[CSSearchableItemActivityIdentifier] as? String).flatMap(UUID.init) {
                library.open(page: id)   // switching to its world if need be
                column = .detail
            }
        }
        .persistentSystemOverlays(chromeHidden ? .hidden : .automatic)
        #if DEBUG
        // A scene's revealed controls: revealed after launch, the way a tap would, rather
        // than starting revealed (a path no user ever takes).
        .sceneShows(.focusControls, $router.focusControls)
        #endif
        .onChange(of: router.focus) { _, focus in
            // Entering, the controls show and then fade on their usual timer
            // (or as soon as you type), so Exit Focus is in sight at first (Kevin).
            router.focusControls = focus
            // Unfolded, the drawer steps aside, and comes back only if it was out before
            // (always bringing it back opened the drawer over the page in portrait).
            if focus {
                columnsBeforeFocus = columns
                withAnimation { columns = .detailOnly }
            } else if let before = columnsBeforeFocus {
                withAnimation { columns = before }
            }
        }
    }

    /// What's beside the drawer (unfolded) or over it (folded): the open page, or else the
    /// screen in front.
    @ViewBuilder private var detail: some View {
        @Bindable var router = router
        if let id = library.selection {
            // Read as a wiki entry (Kevin, 2026-11-27: "I do love reading a good wiki"); Edit for
            // the editor, and Read back.
            Group {
                if router.editing == id {
                    EditorView(focusMode: $router.focus, focusControls: $router.focusControls, chromeHidden: chromeHidden) {
                        router.editing = nil
                    }
                } else {
                    EntryView(page: library.document) { router.editing = id }
                }
            }
            .id(id)
            .lookBackground()
            // Back to where it was opened from, named, rather than to the drawer.
            .navigationBarBackButtonHidden(true)
            .toolbar {
                if !router.focus {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(screenName, systemImage: "chevron.backward") { router.closePage() }
                    }
                }
            }
        } else {
            switch screen {
            case .conversation: conversation
            case .connections:
                WorldMapView { router.open(page: $0) }
                    .withDrawerButton(openDrawer, folded: sizeClass == .compact)
            case .pages:
                PageList {
                    library.newPage()
                    router.editing = library.selection   // a new page is for writing on
                }
                .withDrawerButton(openDrawer, folded: sizeClass == .compact)
            }
        }
    }

    /// What a page goes back to, by name.
    private var screenName: String {
        switch screen {
        case .conversation: "Conversation"
        case .connections: "Connections"
        case .pages: "Pages"
        }
    }

    /// The world conversation in front.
    @ViewBuilder private var conversation: some View {
        if let id = router.conversation {
            CompanionPanel(worldConversation: id, newConversation: startConversation)
            .task(id: id) {
                companion.open(library.worldSubject(id), in: library, aboutWorld: true)
                library.lastWorldConversation = id
            }
            // The one companion (Kevin, 2026-11-27: "radical enough or frictionless enough"):
            // open while its conversation is in front, so it has the model ready before the
            // author sends, and files what they said when they leave it (`Companion.isOpen`).
            .onAppear { companion.isOpen = true }
            .onDisappear { companion.isOpen = false }
            .withDrawerButton(openDrawer, folded: sizeClass == .compact)
        }
    }

    /// The drawer's rows grew and wobbled into place the first time it slid in after launch
    /// (Kevin, 2026-11-27: "all the menu entries wobble and grow and oscillate", the rows, the
    /// first time only): iOS sized them for the first time inside the slide's animation. So the
    /// app opens on the drawer, and once it's laid out (the next turn of the main loop, within
    /// the launch's own animation) the conversation takes its place at once.
    private func settleList() {
        guard !listSettled else { return }
        listSettled = true
        DispatchQueue.main.async {
            withTransaction(\.disablesAnimations, true) {
                column = .detail
                columns = .detailOnly
            }
        }
    }

    /// The screen `show` brings in front, leaving the page (an empty one is discarded).
    private func open(_ show: () -> Void) {
        show()
        column = .detail
        closeDrawer()
    }

    /// A new world conversation, in place of the one open (which stays in the drawer).
    private func startConversation() {
        open { router.newConversation() }
    }

    /// The drawer: folded, back to it; unfolded, sliding over.
    private func openDrawer() {
        if sizeClass == .regular { withAnimation { columns = .all } } else { column = .sidebar }
    }

    /// Unfolded, a choice in the drawer (a conversation, Connections, Pages, a new one)
    /// closes it to show what was chosen, as iOS's own drawer does in portrait (Kevin,
    /// 2026-11-24). Only the author's choices: the drawer is left where iOS and the author
    /// put it as the Duo folds, unfolds and rotates (moving it then too crashed iOS's split
    /// view, 2026-11-24).
    private func closeDrawer() {
        if sizeClass == .regular { withAnimation { columns = .detailOnly } }
    }
}

private extension View {
    /// Folded, the drawer's button where Back would be, as ChatGPT has it (Kevin, 2026-11-27:
    /// "an easy way to see all conversations"); unfolded, iOS's own sidebar button does it.
    @ViewBuilder func withDrawerButton(_ open: @escaping () -> Void, folded: Bool) -> some View {
        if folded {
            navigationBarBackButtonHidden(true)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Conversations and Pages", systemImage: "sidebar.leading", action: open)
                    }
                }
        } else {
            self
        }
    }
}
