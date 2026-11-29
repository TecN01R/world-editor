import SwiftUI
import DesignTokens
import WriterCore

/// World (docs/design.md, World): his world as it stands, the right-hand leaf. It shows the end
/// of World's trail (`Router.place`): with no trail the front page, then whatever he has turned
/// to from it: a page, Connections, Recently Deleted. Each of those has a line at its head that
/// leads back the way he came (`RunningHead`).
///
/// The screens are laid one over another as he turns to them, as pushed screens are: the front
/// page always at the bottom, then the screen in front and the one it came from, so going back
/// uncovers a screen that is where he left it. A screen he turns to comes in from the trailing
/// edge and goes back out by it; another page taking a page's place pushes it out by the
/// leading edge. With Reduce Motion they fade.
struct WorldLeaf: View {
    @Environment(Library.self) private var library
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How far down each screen of the trail he is, kept while the screen isn't.
    @State private var scrolls = TrailScrolls()

    var body: some View {
        let trail = router.place.world
        // Focus mode is over both leaves: every screen here is under it.
        let underFocus = router.focus
        ZStack {
            FrontPage()
                .covered(underFocus || !trail.isEmpty)
            // Only the last two are kept as screens: a page under others is set again at every
            // change to the world, and a trail may be forty long (`Place.longestTrail`).
            ForEach(trail.indices.suffix(2), id: \.self) { depth in
                let scroll = scrolls.scroll(at: depth, of: trail)
                screen(trail[depth], scroll: scroll)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .id(trail[depth])
                    // Another screen taking this one's place at the same depth (the page his
                    // words just went to, beside the conversation): the new one in from the
                    // trailing edge, the old one out by the leading edge.
                    .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)))
                    .underRunningHead(name(before: depth, in: trail), scroll: scroll) { router.back() }
                    .lookBackground()   // over the screen it came from
                    .covered(underFocus || depth != trail.count - 1)
                    .zIndex(Double(depth + 1))
                    // The screen itself, with its head, turned to or gone back from: in from the
                    // trailing edge and back out by it. (Not the same transition as the one
                    // above: that one is the content's under the head, for a change of page at
                    // one depth; this is the whole element's, as the trail grows or shrinks.)
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing))
            }
        }
        .animation(.smooth(duration: Motion.standard), value: trail)
        // A screen on its way in or out is cut at the leaf's sides, so it never shows over the
        // conversation; top and bottom still run under the box and the edges.
        .mask { Rectangle().ignoresSafeArea(edges: .vertical) }
        // World is one thing to VoiceOver, its screens inside it: what is said of the leaf from
        // outside (`Leaves` hides the leaf that isn't in front) is then said of World as a
        // whole, and never of each screen in it, over what the screen says of itself (`covered`).
        .accessibilityElement(children: .contain)
        // A name in World is followed, so the line at the next page's head leads back here.
        .environment(\.openURL, OpenURLAction { [router] url in
            guard let id = RichText.page(url) else { return .systemAction }
            router.follow(to: id)
            return .handled
        })
    }

    /// One of World's screens.
    @ViewBuilder private func screen(_ route: Place.WorldRoute, scroll: PageScroll) -> some View {
        switch route {
        case .page(let id): PageScreen(page: id, scroll: scroll)
        case .connections: WorldMapView { router.follow(to: $0) }
        case .recentlyDeleted: RecentlyDeleted(scroll: scroll)
        }
    }

    /// Where back leads from the screen at `depth` of the trail: the screen before it, by name;
    /// from the first, the front page, which goes by the world's.
    private func name(before depth: Int, in trail: [Place.WorldRoute]) -> RunningHead.Name {
        guard depth > 0 else { return .his(Typeset.printed(library.world.name)) }
        switch trail[depth - 1] {
        case .page(let id):
            let page = library.pages.first { $0.id == id }
            return .his(Typeset.printed(page?.displayName ?? WriterCore.Document.untitled))
        case .connections: return .own("Connections")
        case .recentlyDeleted: return .own("Recently Deleted")
        }
    }
}

private extension View {
    /// A screen with another over it, or Focus mode: not for taps or VoiceOver until it's
    /// uncovered. It stays made, so it is where he left it when he goes back.
    ///
    /// The screen is one thing to VoiceOver, a container of what's on it, and it is that
    /// container which is hidden. Hidden without being one, the front page stayed in the
    /// accessibility tree under a page through two renders (2026-11-28), its menu and every
    /// row: said of a view that is no element itself, "hidden" is handed down to the elements
    /// SwiftUI finds in it, and a list's rows, which iOS makes, aren't among them. The same
    /// rows were gone from the tree whenever the whole leaf was hidden (`Leaves`), and the
    /// leaf is a container (`WorldLeaf.body`). It is hidden while it's covered and otherwise
    /// left alone (`isEnabled`), never told that it isn't hidden: `accessibilityHidden(false)`
    /// is handed down too, over what an element inside says of itself.
    func covered(_ covered: Bool) -> some View {
        allowsHitTesting(!covered)
            .accessibilityElement(children: .contain)
            .accessibilityHidden(true, isEnabled: covered)
    }
}

/// How far down each screen of World's trail he has scrolled, by its place in the trail. A
/// screen is let go once two others are over it; going back, a page is made again where he left it.
@MainActor private final class TrailScrolls {
    private var kept: [Int: (route: Place.WorldRoute, scroll: PageScroll)] = [:]

    /// The scroll of the screen at `depth` of `trail`: the one kept for it, or a new one where
    /// another screen has taken that place. What was kept past the trail's end is let go.
    func scroll(at depth: Int, of trail: [Place.WorldRoute]) -> PageScroll {
        kept = kept.filter { $0.key < trail.count }
        if let found = kept[depth], found.route == trail[depth] { return found.scroll }
        let scroll = PageScroll()
        kept[depth] = (trail[depth], scroll)
        return scroll
    }
}

/// A page in World (docs/design.md, World): read, or edited where he tapped it. Edit means the
/// keyboard is up on the same page, nothing moved; the keyboard leaving ends it (`PageEditor`).
private struct PageScreen: View {
    @Environment(Library.self) private var library
    @Environment(Router.self) private var router
    let page: UUID
    /// How far down the page he is, the same read and edited.
    let scroll: PageScroll
    /// Where the keyboard starts: what he tapped. Nil until he has (a scene opens a page in
    /// Edit mode, and its keyboard waits for a tap).
    @State private var start: EditStart?

    var body: some View {
        ZStack {
            // The page being edited is the library's open page, which its editor writes to
            // (`Leaves` keeps the router's page and the library's in step).
            if router.editing == page, library.selection == page {
                // In Focus mode the writing is over both leaves (`FocusScreen`). Stepping into
                // it and out of it fades, so the keyboard is handed straight from the one
                // editor to the other and never goes down between them.
                if !router.focus {
                    EditorView(start: start, scroll: scroll) {
                        withAnimation(.smooth(duration: Motion.standard)) { router.focus = true }
                    }
                    .transition(.opacity)
                }
            } else if let document = library.pages.first(where: { $0.id == page }) {
                // By its id, so a page under another is never shown with that one's contents.
                EntryView(page: document, scroll: scroll) { tapped in
                    start = tapped
                    router.editing = page
                }
            }
        }
        // Back from Focus mode the keyboard is in the writing, wherever Edit began.
        .onChange(of: router.focus, initial: true) { _, focus in
            if focus { start = .writing }
        }
    }
}
