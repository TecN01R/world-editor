import SwiftUI
import DesignTokens
import WriterCore

/// World (docs/design.md, World): the page open, the left-hand leaf. It shows the end of
/// World's trail (`Router.place`): a page, and whatever he has turned to from it: another page,
/// Connections, Recently Deleted. Each has a line at its head that leads back the way he came,
/// and from the first to all his pages (`RunningHead`, `PagesDrawer`). The trail is empty only
/// where the world has no pages (`Leaves.openSomePage`), and then says so.
///
/// The screens are laid one over another as he turns to them, as pushed screens are: the empty
/// state always at the bottom, then the screen in front and the one it came from, so going back
/// uncovers a screen that is where he left it. A screen he turns to comes in from the trailing
/// edge and goes back out by it; another page taking a page's place pushes it out by the
/// leading edge. With Reduce Motion they fade.
struct WorldLeaf: View {
    @Environment(Library.self) private var library
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Whether World is a leaf he can see: the one in front where one shows, or beside Talk.
    /// Out of sight, its screens are out of VoiceOver's way as covered ones are (`covered`).
    let inFront: Bool
    /// How far down each screen of the trail he is, kept while the screen isn't.
    @State private var scrolls = TrailScrolls()

    var body: some View {
        let trail = router.place.world
        // Focus mode is over both leaves, and the leaf in front is over the other where one
        // shows: every screen here is then under something.
        let allCovered = router.focus || !inFront
        ZStack {
            // No page open yet: the world has none. (Where it has any, one is always open:
            // the drawer of pages lists them all, `Leaves`.)
            EmptyState(missing: "No Pages Yet", fills: "They are made from what you say in the conversation.")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .readingColumn()
                .covered(allCovered || !trail.isEmpty)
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
                    // Back the way he came; from the first, all his pages (the drawer from the left).
                    .underRunningHead(name(before: depth, in: trail)) {
                        withAnimation(.smooth(duration: Motion.standard)) {
                            if depth == 0 { router.toggle(.pages) } else { router.back() }
                        }
                    }
                    .lookBackground()   // over the screen it came from
                    .covered(allCovered || depth != trail.count - 1)
                    .zIndex(Double(depth + 1))
                    // The screen itself, with its head, turned to or gone back from: in from the
                    // trailing edge and back out by it. (Not the same transition as the one
                    // above: that one is the content's under the head, for a change of page at
                    // one depth; this is the whole element's, as the trail grows or shrinks.)
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing))
            }
        }
        .animation(.smooth(duration: Motion.standard), value: trail)
        // A screen on its way in or out passes under the conversation, which lies over this
        // leaf (`Leaves`), and under the clock's column, which is covered: not cut by a mask
        // here, which inside the card's had the page drawn three times at every frame of a
        // drawer coming out (Kevin, 2026-11-29: "pretty clear frame drops or frame halving when
        // opening especially the left side drawer").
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
    /// from the first, all his pages, which go by the world's.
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
