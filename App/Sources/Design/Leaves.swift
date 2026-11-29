import CoreSpotlight
import SwiftUI
import WidgetKit   // NSUserActivityTypeLiveActivity
import DesignTokens
import WriterCore

/// The whole app: two leaves and the box under them (docs/design.md, The two leaves). Talk, the
/// world's one conversation, on the left; World, his world as it stands, on the right. Folded,
/// one leaf shows and the column's button turns to the other (`ColumnBar`); unfolded, both
/// show, meeting at the fold. There is no bar across the screen, no tab or drawer: what he can
/// press is in the box, in the Duo's column, or is one of his own words (Kevin, 2026-11-27: "I
/// can't know I'm using an app"; 2026-11-28: "radical, new, zero cognitive load, doesn't feel
/// like an app").
///
/// The two leaves are the same two views in both poses, side by side in one row that scrolls
/// across by pages: folding and unfolding change only how wide a leaf is, so nothing is made
/// again and the conversation's place, the text being typed and the keyboard all stay.
struct Leaves: View {
    @Environment(Library.self) private var library
    @Environment(Companion.self) private var companion
    @Environment(Router.self) private var router
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    /// The leaf the row has scrolled to, where one shows at a time.
    @State private var shown: Place.Tab?

    /// The least width of display that shows both leaves: unfolded and turned upright is too
    /// narrow for two reading columns, and shows one, as folded.
    static let widthForTwo: CGFloat = 900

    /// Behind the box, from a little above it to the foot of the display: clear at its top,
    /// the leaf's own background by the field's top edge (`fadeRamp` down) and from there on,
    /// so no line reads through the glass or beside it. The same fade, shorter, ends World at
    /// the display's foot where no box stands over it (`footFade`).
    private static var fade: some View {
        let background = Color(Look.background)
        return VStack(spacing: 0) {
            LinearGradient(colors: [background.opacity(0), background], startPoint: .top, endPoint: .bottom)
                .frame(height: fadeRamp)
            background
        }
        .allowsHitTesting(false)
    }

    /// How far the fade behind the box takes from clear to the leaf's background: from its top,
    /// `Spacing.block` above the box, to the field's top edge, the box's own padding further
    /// down. In points and not a share of the fade's height: at the large text sizes the field
    /// is taller than the buttons beside it, a share of the way down fell inside the box, and
    /// a line showed beside the buttons (second review, 2026-11-28).
    private static let fadeRamp: CGFloat = Spacing.block + Spacing.inset

    /// How tall the fade at World's foot is where no box stands over it: the room iOS keeps at
    /// the foot of the display, and a little above it.
    private static let footFade: CGFloat = Spacing.section + Spacing.block

    /// In Focus mode everything but the writing hides (the status bar, the home indicator)
    /// until a tap outside the text brings it back. VoiceOver users keep the controls.
    private var chromeHidden: Bool { router.focus && !router.focusControls && !voiceOver }

    var body: some View {
        @Bindable var router = router
        GeometryReader { display in
            // The leaves have the display less what iOS keeps at its sides: on the Duo, the column
            // at the trailing edge, where the clock is (measured in the first render of this
            // shell, 2026-11-28: 84 pt, folded and unfolded, bars or no bars).
            let across = display.size.width
            let whole = across + display.safeAreaInsets.leading + display.safeAreaInsets.trailing
            let two = whole >= Self.widthForTwo
            // Both in view, they meet on the fold, the middle of the display: Talk has the
            // display's left half, and World what is left beside the column.
            let talkWidth = two ? whole / 2 - display.safeAreaInsets.leading : across
            let worldWidth = two ? across - talkWidth : across
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    // Where one leaf shows, the other is out of VoiceOver's way as well as out of
                    // sight: the column's first button turns to it. Talk is hidden while it isn't in
                    // front and otherwise left alone: saying "not hidden" of a leaf is handed
                    // down to every element in it, over what each says of itself.
                    talk
                        .scrollDisabled(false)   // see `.scrollDisabled(true)` below
                        .frame(width: talkWidth)
                        .accessibilityHidden(true, isEnabled: !two && router.place.tab != .talk)
                        .id(Place.Tab.talk)
                    // (World says of its own screens that they are out of VoiceOver's way while
                    // it isn't in front: said of the leaf from here, nothing its screens say of
                    // themselves is heard, `covered`.)
                    WorldLeaf(inFront: two || router.place.tab == .world)
                        .scrollDisabled(false)
                        .frame(width: worldWidth)
                        // Beside the conversation World has no box over its foot: what scrolls
                        // down to the display's edge fades out there too, as it does behind the
                        // box, so a row is never cut through at the edge (review, 2026-11-28).
                        .overlay(alignment: .bottom) {
                            if two { Self.fade.frame(height: Self.footFade).ignoresSafeArea(edges: .bottom) }
                        }
                        .overlay(alignment: .leading) {
                            if !two, router.editing == nil, !router.focus { edgeBack }
                        }
                        .id(Place.Tab.world)
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $shown)
            // Where he left off, before the first frame.
            .defaultScrollAnchor(router.place.tab == .world ? .trailing : .leading)
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            // Folded, a swipe turns the leaves only where no row wants it (Kevin, 2026-11-29: "I
            // can't seem to delete anything by swiping because it just changes to chat", then "I
            // liked the idea of swiping between pages and chat as long as it seems more
            // discoverable"). From Talk, which has no rows to delete, a swipe anywhere brings
            // World in, following the finger. In World the row stands still, so a swipe left is a
            // row's again, to delete it; a swipe right from the leading edge goes back, as iOS's
            // Back does (`edgeBack`). The column's button turns them too, sliding the row across,
            // which shows where the other leaf lies. SwiftUI hands this down to every scroll view
            // inside: each leaf turns it back on for its own (the conversation, the pages).
            .scrollDisabled(two || router.place.tab == .world || router.editing != nil || router.focus)
            .columnBar(two: two)
            // A scroll view draws past its sides: the leaf not in front would show under the
            // clock. Cut at the sides only; top and bottom still run under the box and the edges.
            .mask { Rectangle().ignoresSafeArea(edges: .vertical) }
            .safeAreaBar(edge: .bottom) {
                // While a page's own writing has the keyboard the box steps aside (docs/design.md, The box).
                if router.editing == nil, !router.focus {
                    Box()
                        // What scrolls under the box fades out before it reaches the field, as
                        // under ChatGPT's (first render, 2026-11-28: a page's lines ran on behind
                        // the glass and below it, and neither could be read).
                        .background { Self.fade.padding(.top, -Spacing.block).ignoresSafeArea(edges: .bottom) }
                        .frame(width: talkWidth)   // under Talk when both show
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            // The router says which leaf is in front.
            .onChange(of: router.place.tab) { _, leaf in
                if shown != leaf { withAnimation(.smooth(duration: Motion.standard)) { shown = leaf } }
            }
            .onChange(of: shown) { _, leaf in
                if let leaf, leaf != router.place.tab { router.turn(to: leaf) }
            }
            // Folded again: the leaf he last acted in is the one in front.
            .onChange(of: two) { shown = router.place.tab }
            // Both in view, World follows the conversation: the page his words just went to
            // turns up beside them as they land (docs/design.md, The two leaves).
            .onChange(of: landed) { _, landed in
                if two, let landed { router.showBeside(page: landed.page) }
            }
        }
        .lookBackground()
        // Focus mode takes the whole display, over both leaves.
        .overlay {
            if router.focus { FocusScreen().ignoresSafeArea().transition(.opacity) }
        }
        // Each world has its own conversation, and its own place kept (`Router.enter`).
        .task(id: library.world.id) {
            companion.loadWorldConversations(in: library)
            let conversation = library.lastWorldConversation ?? companion.worldConversations.first?.page ?? UUID()
            router.enter(world: library.world.id, conversation: conversation) { id in
                library.pages.contains { $0.id == id }
            }
        }
        // The router says which page World shows; the library's `selection` is the page open,
        // which the editors read and whose leaving discards an empty page. So the one follows the
        // other: a page the router shows is opened in the library, and a page the library opens
        // or leaves itself (a new page, the open page deleted, another world opened) is shown or
        // left by the router. Each side is changed only when it differs from the other.
        .onChange(of: router.page, initial: true) { _, page in
            companion.inView = page   // the page he's looking at goes with what he says
            if library.selection != page { library.selection = page }
        }
        .onChange(of: library.selection, initial: true) { _, page in
            if page != router.page {
                if let page { router.show(page: page) } else { router.back() }
            }
            if page != router.editing { router.editing = nil }
        }
        // Coming back to the app opens nothing: it's where he left it. Only a tap on the
        // download's Live Activity shows the download, in the conversation (Kevin, 2026-11-24).
        .onContinueUserActivity(NSUserActivityTypeLiveActivity) { _ in
            trialLog("LIVE ACTIVITY tap, download \(companion.download != nil)")   // TRIAL: does iOS send it?
            guard companion.download != nil, !router.focus else { return }
            router.turn(to: .talk)
        }
        // A page chosen in the system's Spotlight search opens here.
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            if let id = (activity.userInfo?[CSSearchableItemActivityIdentifier] as? String).flatMap(UUID.init) {
                library.open(page: id)   // switching to its world if need be
                router.show(page: id)
            }
        }
        // Files this version couldn't read (a newer version's, or damaged): said once, kept as they are.
        .alert("Some of This World Couldn’t Be Read", isPresented: Binding { !library.unreadable.isEmpty } set: { shown in
            if !shown { library.unreadable = [] }
        }) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("World Editor couldn’t read \(library.unreadable.formatted(.list(type: .and))). They may be from a newer version of the app, or damaged. They’re kept exactly as they are and nothing is saved over them, so a version that reads them shows them again.")
        }
        .sheet(item: $router.showing) { sheet in
            switch sheet {
            case .changes: ChangesView().environment(library).environment(companion)
            case .instructions: CompanionInstructions().environment(companion)
            }
        }
        .statusBarHidden(chromeHidden)
        .persistentSystemOverlays(chromeHidden ? .hidden : .automatic)
        #if DEBUG
        .sceneShows(.changes) { router.showing = .changes }   // a scene's (Scenes/), as a tap would
        .sceneShows(.instructions) { router.showing = .instructions }
        .sceneShows(.focusControls, $router.focusControls)
        #endif
        // Entering Focus mode, its controls show and then fade on their usual timer.
        .onChange(of: router.focus) { _, focus in router.focusControls = focus }
    }

    /// World's leading edge, folded: a swipe right from it goes back, as iOS's Back does from
    /// a screen's edge: along World's trail, and from its front page to Talk, which lies to its
    /// left. The margin's width, where nothing of a page stands; VoiceOver goes back by its own
    /// gesture (`underRunningHead`) and turns by the column's button.
    private var edgeBack: some View {
        Color.clear
            .frame(width: Spacing.margin)
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: Spacing.row).onEnded { drag in
                let across = drag.translation.width
                guard across > Spacing.section, across > abs(drag.translation.height) else { return }
                withAnimation(.smooth(duration: Motion.standard)) {
                    if router.place.world.isEmpty { router.turn(to: .talk) } else { router.back() }
                }
            })
            .accessibilityHidden(true)
    }

    /// Where the words of his newest message went, once they have been read into his pages: the
    /// first page they reached that is still there. Only what was read just now counts, so
    /// opening a world, or a conversation whose last message landed long ago, turns nothing.
    private var landed: Landed? {
        guard let turn = companion.conversation.turns.last(where: { $0.answer != nil }), let record = turn.filed,
              let date = record.date, date.timeIntervalSinceNow > -Self.justNow,
              let page = record.actions.lazy.compactMap(\.page).first(where: { id in library.pages.contains { $0.id == id } })
        else { return nil }
        return Landed(turn: turn.id, page: page)
    }

    private struct Landed: Equatable {
        var turn: UUID
        var page: UUID
    }

    /// How lately a message must have been read for World to turn to where it went, in seconds.
    private static let justNow: TimeInterval = 30

    /// Talk: the world's one conversation, once it has been found.
    @ViewBuilder private var talk: some View {
        if let id = router.conversation {
            CompanionPanel(worldConversation: id)
                .task(id: id) {
                    companion.open(library.worldSubject(id), in: library, aboutWorld: true)
                    library.lastWorldConversation = id
                }
                // The one companion: open while the app is, so it has the model ready before he
                // sends, and files what he said (`Companion.isOpen`).
                .onAppear { companion.isOpen = true }
                .onDisappear { companion.isOpen = false }
        } else {
            Color.clear
        }
    }
}
