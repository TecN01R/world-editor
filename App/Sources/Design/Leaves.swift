import CoreSpotlight
import SwiftUI
import WidgetKit   // NSUserActivityTypeLiveActivity
import DesignTokens
import WriterCore

/// The whole app: two leaves and the box under them (docs/design.md, The two leaves). World, his
/// world as it stands, on the left; Talk, the conversation, on the right, with the world's
/// conversations in a drawer over it from the right (`ConversationsDrawer`). Folded, one leaf
/// shows and a swipe or the column's button turns to the other (`ColumnBar`); unfolded, both
/// show, meeting at the fold. There is no bar across the screen and no tab bar: what he can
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
    /// The leaf the row is scrolled to, where one shows at a time: set from the router's
    /// (`place.tab`), as the row isn't scrolled by hand.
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
        // A stack with nothing pushed: iOS puts its toolbar's buttons in the Duo's column, where
        // a bar's go (`ColumnBar`). (Without it they were nowhere: rendered 2026-11-29.)
        NavigationStack { leaves }
    }

    private var leaves: some View {
        @Bindable var router = router
        return GeometryReader { display in
            // The leaves have the display less what iOS keeps at its sides: on the Duo, the column
            // at the trailing edge, where the clock is (measured in the first render of this
            // shell, 2026-11-28: 84 pt, folded and unfolded, bars or no bars).
            let across = display.size.width
            let whole = across + display.safeAreaInsets.leading + display.safeAreaInsets.trailing
            let two = whole >= Self.widthForTwo
            // Both in view, they meet on the fold, the middle of the display: World, his pages,
            // has the display's left half, and Talk what is left beside the column (Kevin,
            // 2026-11-29: "I'd actually prefer conversation on the right page on the left").
            let worldWidth = two ? whole / 2 - display.safeAreaInsets.leading : across
            let talkWidth = two ? across - worldWidth : across
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 0) {
                    // Where one leaf shows, the other is out of VoiceOver's way as well as out of
                    // sight. (World says so of its own screens: said of the leaf from here, nothing
                    // its screens say of themselves is heard, `covered`.)
                    WorldLeaf(inFront: two || router.place.tab == .world)
                        .scrollDisabled(false)   // see `.scrollDisabled(true)` below
                        .frame(width: worldWidth)
                        // Beside the conversation World has no box over its foot: what scrolls
                        // down to the display's edge fades out there too, as it does behind the
                        // box, so a row is never cut through at the edge (review, 2026-11-28).
                        .overlay(alignment: .bottom) {
                            if two { Self.fade.frame(height: Self.footFade).ignoresSafeArea(edges: .bottom) }
                        }
                        .overlay(alignment: .leading) {
                            if router.editing == nil, !router.focus { edgeBack }
                        }
                        .simultaneousGesture(worldSwipe(two: two))
                        .id(Place.Tab.world)
                    // Talk is hidden while it isn't in front and otherwise left alone: saying "not
                    // hidden" of a leaf is handed down to every element in it, over what each says
                    // of itself.
                    talk
                        .scrollDisabled(false)
                        .frame(width: talkWidth)
                        .simultaneousGesture(talkSwipe(two: two))
                        .overlay {
                            if router.conversationsOpen || drawerPull > 0 {
                                ConversationsDrawer(width: min(talkWidth - Self.talkPeeks, Self.drawerWidth), pull: drawerPull)
                            }
                        }
                        .accessibilityHidden(true, isEnabled: !two && router.place.tab != .talk)
                        .id(Place.Tab.talk)
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $shown)
            // Where he left off, before the first frame.
            .defaultScrollAnchor(router.place.tab == .world ? .leading : .trailing)
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            // The leaves turn by swipes that no row wants, and by the column's button, never by
            // the row scrolling under the finger: a swipe left in World is a row's, to delete it
            // (Kevin, 2026-11-29: "I can't seem to delete anything by swiping because it just
            // changes to chat"). In Talk, which has no rows, a swipe right brings World in from
            // the left and a swipe left pulls the conversations out from the right
            // (`talkSwipe`); in World, a flick left on a page (`worldSwipe`), and a swipe in from
            // the leading edge goes back (`edgeBack`). Turned by the router,
            // the row slides to the leaf. SwiftUI hands this down to every scroll view inside:
            // each leaf turns it back on for its own.
            .scrollDisabled(true)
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
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            // The router says which leaf is in front.
            .onChange(of: router.place.tab) { _, leaf in
                if shown != leaf { withAnimation(.smooth(duration: Motion.standard)) { shown = leaf } }
            }
            // (Not the other way: the row is never scrolled by hand, and unfolded, where both
            // leaves fit, it reports World, the first, as its place, which would turn the folded
            // leaf to World. The router alone says which leaf is in front.)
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
        // Each world has its own conversations, and its own place kept (`Router.enter`): it opens
        // in the conversation he was last in.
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
        .sceneShows(.conversations) { router.conversationsOpen = true }
        .sceneShows(.focusControls, $router.focusControls)
        #endif
        // Entering Focus mode, its controls show and then fade on their usual timer.
        .onChange(of: router.focus) { _, focus in router.focusControls = focus }
    }

    /// World's leading edge, the margin's width, where nothing of a page stands: a swipe right
    /// in from it goes back along World's trail, as iOS's Back does from a screen's edge.
    /// VoiceOver goes back by its own gesture (`underRunningHead`).
    private var edgeBack: some View {
        Color.clear
            .frame(width: Spacing.margin)
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: Spacing.row).onEnded { drag in
                let across = drag.translation.width
                guard across > Spacing.section, across > abs(drag.translation.height), !router.place.world.isEmpty else { return }
                withAnimation(.smooth(duration: Motion.standard)) { router.back() }
            })
            .accessibilityHidden(true)
    }

    /// A flick left on a page in World, folded, brings Talk in from the right, where it lies.
    /// Only on a page: on the front page and in Recently Deleted a swipe left is a row's, to
    /// delete it, wherever it starts (a strip at the trailing edge took the row's swipe in the
    /// render of 2026-11-29: a thumb starts there), and Talk is the column's first button. Only a
    /// flick, quick and more across than down, so dragging over his words to select them never
    /// turns the leaf.
    private func worldSwipe(two: Bool) -> some Gesture {
        DragGesture(minimumDistance: Spacing.row).onEnded { drag in
            let (across, down) = (drag.translation.width, drag.translation.height)
            guard !two, router.editing == nil, !router.focus, case .page? = router.place.world.last,
                  across < -Spacing.section, -across > 1.5 * abs(down),
                  drag.predictedEndTranslation.width < Self.flick * across else { return }
            withAnimation(.smooth(duration: Motion.standard)) { router.turn(to: .talk) }
        }
    }

    /// How much further than it went a swipe must be thrown to be a flick.
    private static let flick: CGFloat = 2

    /// A sideways swipe on Talk: right, World comes in from the left (folded); left, the
    /// conversations come out from the right, following the finger (`ConversationsDrawer`).
    /// Only a swipe more across than down: the conversation still scrolls under it.
    private func talkSwipe(two: Bool) -> some Gesture {
        DragGesture(minimumDistance: Spacing.row)
            .onChanged { drag in
                let (across, down) = (drag.translation.width, drag.translation.height)
                guard router.editing == nil, !router.focus, !router.conversationsOpen,
                      across < 0, -across > 1.5 * abs(down) else { return }
                drawerPull = -across
            }
            .onEnded { drag in
                let (across, down) = (drag.translation.width, drag.translation.height)
                let pulled = drawerPull
                withAnimation(.smooth(duration: Motion.standard)) {
                    drawerPull = 0
                    guard router.editing == nil, !router.focus, abs(across) > 1.5 * abs(down) else { return }
                    if across < 0, pulled > Spacing.section { router.conversationsOpen = true }
                    if across > Spacing.section, !two, !router.conversationsOpen { router.turn(to: .world) }
                }
            }
    }

    /// How far a swipe on Talk has pulled the conversations out, before they're open.
    @State private var drawerPull: CGFloat = 0
    /// How wide the drawer of conversations is, at most: Talk beside it keeps `talkPeeks`.
    private static let drawerWidth: CGFloat = 340
    private static let talkPeeks: CGFloat = 56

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

    /// Talk: the world's conversation in front, once it has been found.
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
