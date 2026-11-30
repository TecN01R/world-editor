import CoreSpotlight
import SwiftUI
import UIKit
import WidgetKit   // NSUserActivityTypeLiveActivity
import DesignTokens
import WriterCore

/// The whole app: two leaves and the box under them (docs/design.md, The two leaves). World, the
/// page open, on the left; Talk, the conversation, on the right; all his pages in a drawer from
/// the left and his conversations in one from the right (`SideDrawer`). Folded, one leaf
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The leaf the row is slid to, where one shows at a time: set from the router's
    /// (`place.tab`), animated as it turns; nil until the first turn, the router's then.
    @State private var shown: Place.Tab?

    /// The least width of display that shows both leaves: unfolded and turned upright is too
    /// narrow for two reading columns, and shows one, as folded.
    static let widthForTwo: CGFloat = 900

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
            // The two leaves side by side, the row slid to the one in front where one shows at a
            // time: turned by a swipe, following the finger, and by the column's button (Kevin,
            // 2026-11-29: "swipe left and right you can go between your open conversation and your
            // open page. Swipe all the way left it opens a drawer of all your different pages.
            // Swipe all the way right it opens a drawer of all your different conversations").
            // On the page, a swipe right brings out the pages and a swipe left, folded, brings
            // Talk in; in Talk, a swipe right, folded, brings the page in and a swipe left pulls
            // the conversations out (`leafSwipe`). A row slid, not a paging scroll view:
            // shrinking a scroll view to show a menu could leave it stopped between the leaves,
            // the conversation a third of the way across with the page's edge beside it (Kevin's
            // screenshot, 2026-11-29: "This happens when I open the right drawer sometimes").
            let front = shown ?? router.place.tab
            let menuWidth = RevealsMenus.width(two: two)
            HStack(alignment: .top, spacing: 0) {
                // Where one leaf shows, the other is out of VoiceOver's way as well as out of
                // sight. (World says so of its own screens: said of the leaf from here, nothing
                // its screens say of themselves is heard, `covered`.)
                WorldLeaf(inFront: two || router.place.tab == .world)
                    .frame(width: worldWidth)
                    .simultaneousGesture(leafSwipe(on: .world, two: two, leafWidth: worldWidth, menuWidth: menuWidth))
                    // Unfolded, the leaf he touches is the one he's looking at (`ColumnBar`).
                    .simultaneousGesture(TapGesture().onEnded { if two { router.place.tab = .world } })
                // Talk is hidden while it isn't in front and otherwise left alone: saying "not
                // hidden" of a leaf is handed down to every element in it, over what each says
                // of itself.
                // Over the page's leaf: a screen of World on its way in or out passes under it.
                talk
                    .frame(width: talkWidth)
                    .zIndex(1)
                    .simultaneousGesture(leafSwipe(on: .talk, two: two, leafWidth: talkWidth, menuWidth: menuWidth))
                    .simultaneousGesture(TapGesture().onEnded { if two { router.place.tab = .talk } })
                    .accessibilityHidden(true, isEnabled: !two && router.place.tab != .talk)
            }
            .modifier(Turned(swipe: swipe, at: !two && front == .talk ? -worldWidth : 0))
            .frame(width: across, alignment: .leading)
            // As the paging scroll view handed down to the scroll views in the leaves before.
            .scrollIndicators(.hidden)
            .columnBar(two: two)
            .safeAreaBar(edge: .bottom) {
                // While a page's own writing has the keyboard the box steps aside (docs/design.md, The box).
                if router.editing == nil, !router.focus {
                    // What scrolls under it is softened by iOS's own edge effect, as under any
                    // bar: the box is glass, and shows what's under it.
                    Box()
                        .frame(width: talkWidth)   // under Talk when both show
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            // The menus, revealed by the content sliding aside, and the clock's column covered
            // over the leaf not in front, which lies past the side (`RevealsMenus`).
            .modifier(RevealsMenus(swipe: swipe, menuWidth: menuWidth, beside: display.safeAreaInsets))
            // Rows in the leaves and drawers hold their taps while a swipe moves (`RowButtonStyle`).
            .environment(swipe)
            // The page's leaf always has a page where the world has any: the one he last talked
            // about, or else the first.
            .onChange(of: library.pages.map(\.id), initial: true) { _, _ in openSomePage() }
            .onChange(of: router.place.world.isEmpty) { _, _ in openSomePage() }
            // The router says which leaf is in front.
            .onChange(of: router.place.tab) { _, leaf in
                if shown != leaf { withAnimation(motion) { shown = leaf } }
            }
            // A drawer coming out ends typing (Kevin, 2026-11-30: "the input should not remain
            // selected and the keyboard should collapse when the sidebar opens"). The box's field
            // lets go itself (`Box`); a page in Edit gives up the keyboard here, and
            // `PageEditor`'s `keyboardLeft` then ends Edit as when the keyboard is swiped away.
            .onChange(of: router.drawer) { _, drawer in
                guard drawer != nil, router.editing != nil else { return }
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            }
            // A swipe iOS took away goes home (`Swipe.comeBack`).
            .onChange(of: swiping) { _, swiping in
                if !swiping { swipe.comeBack(motion) }
            }
            // Folded again: the leaf he last acted in is the one in front.
            .onChange(of: two) { shown = router.place.tab }
            // Both in view, World follows the conversation: the page his words just went to
            // turns up beside them as they land (docs/design.md, The two leaves).
            .onChange(of: landed) { _, landed in
                if two, let landed { router.showBeside(page: landed.page) }
            }
        }
        .surfaceBackground()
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
        .onChange(of: library.selection, initial: true) { old, page in
            if page != router.page {
                // Back only for a page the library has left: at first, with nothing selected
                // yet, it would take away the page `openSomePage` has just opened.
                if let page { router.show(page: page) } else if old != nil { router.back() }
            }
            if page != router.editing { router.editing = nil }
        }
        // Coming back to the app opens nothing: it's where he left it. Only a tap on the
        // download's Live Activity shows the download, in the conversation (Kevin, 2026-11-24).
        .onContinueUserActivity(NSUserActivityTypeLiveActivity) { _ in
            guard companion.download != nil, !router.focus else { return }
            router.turn(to: .talk)
        }
        // A page chosen in the system's Spotlight search opens here.
        // A result's id is a passage's, "<page>/<part>" (`Search.Item`): read as a page's id
        // whole, it named no page, and a result opened nothing (the rebuild's audit, 2026-11-30).
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            if let id = (activity.userInfo?[CSSearchableItemActivityIdentifier] as? String)
                .flatMap(Search.Item.init(id:))?.page {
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
        .sceneShows(.changes) { router.showing = .changes }   // a scene's (Debug/Scenes/), as a tap would
        .sceneShows(.instructions) { router.showing = .instructions }
        .sceneShows(.conversations) { router.drawer = .conversations }
        .sceneShows(.pages) { router.drawer = .pages }
        .sceneShows(.focusControls, $router.focusControls)
        #endif
        // Entering Focus mode, its controls show and then fade on their usual timer.
        .onChange(of: router.focus) { _, focus in router.focusControls = focus }
    }

    /// A sideways swipe on a leaf. Outward, toward the leaf's own edge, it pulls that side's
    /// drawer out under the finger (all his pages from the left, his conversations from the
    /// right); inward, folded, the other leaf comes in under it. Let go, each goes where the swipe
    /// would have come to rest, carried on at the finger's speed (`Settle`). Only a swipe more
    /// across than down at its start (`Swipe.across`): the leaves still scroll under it. Measured
    /// on the display, not on the leaf, which moves under the finger (measured on the leaf, the
    /// two fed each other and the reveal juddered). Connections pans under the finger: there
    /// only a flick outward brings his pages out. No row is swiped (docs/design.md, The two leaves).
    private func leafSwipe(on leaf: Place.Tab, two: Bool, leafWidth: CGFloat, menuWidth: CGFloat) -> some Gesture {
        // Which way is toward the leaf's own edge, where its drawer is.
        let outward: CGFloat = leaf == .world ? 1 : -1
        let pans = { leaf == .world && router.place.world.last == .connections }
        return DragGesture(minimumDistance: Spacing.row, coordinateSpace: .global)
            .updating($swiping) { _, swiping, _ in swiping = true }
            .onChanged { drag in
                guard let across = swipe.across(drag), swipes(on: leaf), !pans() else { return }
                swipe.moves()
                let pulled = max(0, outward * across)
                if leaf == .world { swipe.pages = pulled } else { swipe.conversations = pulled }
                swipe.turn = two ? 0 : -outward * min(max(0, -outward * across), leafWidth)
            }
            .onEnded { drag in
                defer { swipe.ended() }
                guard let across = swipe.across(drag), swipes(on: leaf) else {
                    // Nothing to turn now (a page taken up for typing, Focus mode, a drawer out):
                    // what it moved goes home, never left part way, the drawer showing beside it.
                    withAnimation(motion) {
                        swipe.pages = 0
                        swipe.conversations = 0
                        swipe.turn = 0
                    }
                    return
                }
                let speed = drag.velocity.width
                if pans() {
                    if outward * across > Spacing.section, outward * speed > Settle.flick {
                        withAnimation(motion) { router.drawer = .pages }
                    }
                } else if outward * across > 0 {
                    let opens = Settle.goesOn(across, drag, toward: outward, half: menuWidth / 2)
                    let animation = Settle.fromFinger(outward * speed, over: (opens ? menuWidth : 0) - outward * across,
                                                      reduceMotion: reduceMotion)
                    withAnimation(animation) {
                        swipe.pages = 0
                        swipe.conversations = 0
                        if opens { router.drawer = leaf == .world ? .pages : .conversations }
                    }
                } else if !two {
                    let other: Place.Tab = leaf == .world ? .talk : .world
                    let turns = Settle.goesOn(across, drag, toward: -outward, half: leafWidth / 2)
                    let to = turns ? -outward * leafWidth : 0
                    withAnimation(Settle.fromFinger(speed, over: to - swipe.turn, reduceMotion: reduceMotion)) {
                        swipe.turn = 0
                        if turns {
                            shown = other
                            router.turn(to: other)
                        }
                    }
                }
            }
    }

    /// Whether a sideways swipe on `leaf` moves anything: not while a page is typed in, in Focus
    /// mode, or with a drawer out (the card takes the swipe then); on the page, not with words of
    /// it selected, so dragging over them to select more never moves the page.
    private func swipes(on leaf: Place.Tab) -> Bool {
        router.editing == nil && !router.focus && router.drawer == nil
            && !(leaf == .world && ReadingTextView.wordsSelected)
    }

    /// Turns and slides, or with Reduce Motion is there at once.
    private var motion: Animation? { reduceMotion ? nil : .spring(Settle.spring) }

    /// Opens a page in the page's leaf where none is and the world has some: the one his words
    /// last went to, or else the first.
    private func openSomePage() {
        guard router.place.world.isEmpty, !library.pages.isEmpty else { return }
        let grown = FilingRecord.grown(by: ([companion.conversation] + companion.worldConversations)
            .lazy.flatMap(\.turns).compactMap(\.filed))
        let page = library.pages.max { (grown[$0.id] ?? .distantPast) < (grown[$1.id] ?? .distantPast) } ?? library.pages[0]
        router.place.world = [.page(page.id)]
    }

    /// How far a swipe has moved the leaves or a menu (`RevealsMenus`, `Turned`).
    @State private var swipe = Swipe()
    /// A swipe on the leaves is under way: once it isn't and its end wasn't reported, it was
    /// taken away.
    @GestureState private var swiping = false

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
            Color(Ink.surface)   // as the conversation's own, over the page's leaf
        }
    }
}
