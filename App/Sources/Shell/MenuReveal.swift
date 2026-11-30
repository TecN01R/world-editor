import SwiftUI
import DesignTokens

/// The menus revealed by the content sliding aside (docs/design.md, The two leaves): the
/// content, both leaves and the box, as it is, from the display's top to its foot, slides right
/// to show all his pages on the ground at the left, or left to show his conversations at the
/// right, following the finger while pulled. Nothing about it changes but where it is and its
/// corners, the curve of the display's own (`DisplayShape`), so it reads as the screen itself
/// moved aside (Kevin, 2026-11-30: "no margin at the top or the bottom, no zoom out, just the
/// outer curve ok? So it looks like the curve of the duo screen"; shrunk to 82%, then to 85%,
/// it read as a window cut from the content). It stops at the menu's edge, its far side running
/// off the display (Kevin: "the far edge away from the drawer should continue off screen"). A tap
/// on it, or a swipe back, brings it home. While a menu is out, it is out of VoiceOver's way.
struct RevealsMenus: ViewModifier {
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let swipe: Swipe
    /// How wide a menu is (`width(two:)`).
    let menuWidth: CGFloat
    /// What iOS keeps at the display's sides: on the Duo, the clock's column at the trailing edge.
    let beside: EdgeInsets
    /// The side last shown, kept so the menu fades out with the card coming home rather than
    /// going at once.
    @State private var last = Side.none
    /// A swipe back is under way: once it isn't and its end wasn't reported, it was taken away.
    @GestureState private var swiping = false
    /// The card has been home a while, its return over: the menus under it are hidden, so
    /// nothing is drawn under the card at rest. (Kept under it until it's home, the menu never
    /// goes at once.)
    @State private var settled = true
    /// The display at its full rate as a menu comes out, is pulled and goes back.
    @State private var fullRate = FullFrameRate()

    func body(content: Content) -> some View {
        let shown = revealed, side = drawn, width = menuWidth
        content
            // The card: the leaves' own grey from the display's top to its foot, so the strip
            // under the box goes with it, rounded.
            .background(Color(Look.background).ignoresSafeArea(edges: .vertical))
            // While a menu is out, the card is put away by a tap or a swipe back. Always there,
            // taking touches only while a menu is out: made only then, it was taken away with the
            // card's return and kept taking touches until it had gone, and the first swipe after
            // a menu closed went to it (Kevin, 2026-11-29: "the first swipe after either drawer
            // closes ... tends to be missed if done right after closing the drawer").
            .overlay {
                Color.clear.contentShape(.rect)
                    .onTapGesture(perform: close)
                    .gesture(swipeBack(width: width))
                    .allowsHitTesting(router.drawer != nil)
            }
            // Rounded from the display's top to its foot with the display's own curve. A mask,
            // not a clip of the view's shape: a clip cut it square at what iOS keeps at the top
            // and foot, flat across under the clock's line and the box (Kevin's screenshot,
            // 2026-11-29: "Can you polish the way all of this looks?"). The curve grows as the
            // card leaves and is gone as it arrives, in the same spring as its slide, as iOS
            // rounds a screen stepping back for a sheet: kept whole until the menu under it was
            // hidden, it showed the menu's title through the corner and then snapped (Kevin's
            // screenshot, 2026-11-30: "the removal of the curve should be part of the animation,
            // not a snap at the end"). At rest it is square, and the display's own corners round it.
            .mask {
                RoundedRectangle(cornerRadius: DisplayShape.shared.corner * shown, style: .continuous)
                    .ignoresSafeArea(edges: .vertical)
            }
            .offset(x: side.sign * shown * width)   // to the menu's edge
            // Cut where the content ends, as at the display's edge: slid right, the card went on
            // under the Duo's column, its clock and buttons over the page (Kevin's screenshot,
            // 2026-11-29: "Does this look professional or sloppy to you"). The column covered,
            // not the card masked, so nothing is drawn twice: the leaves' grey at rest, over the
            // leaf that isn't in front; the ground as a menu comes out.
            .overlay(alignment: .trailing) { cover(shown).frame(width: beside.trailing).offset(x: beside.trailing) }
            .overlay(alignment: .leading) { cover(shown).frame(width: beside.leading).offset(x: -beside.leading) }
            .accessibilityHidden(router.drawer != nil)
            .background { menus(side, shown: shown) }
            .background { DisplayShape.Probe().ignoresSafeArea() }   // over the whole display
            .onChange(of: side) { _, side in last = side }
            .onChange(of: router.drawer) { fullRate.hold(for: Self.homeTime) }
            // Out or coming out, the menus show at once; home, once the card has had time to get
            // there.
            .task(id: shown == 0) {
                guard shown == 0 else {
                    settled = false
                    if router.drawer == nil { fullRate.hold(for: Self.longestPull) }   // pulled, until it's let go
                    return
                }
                try? await Task.sleep(for: .seconds(Self.homeTime))
                settled = true
            }
            .onChange(of: swiping) { _, swiping in
                if !swiping { swipe.comeBack(motion) }
            }
    }

    /// What covers the display's sides beside the content: the leaves' grey, turning to the
    /// ground as a menu comes out.
    private func cover(_ shown: CGFloat) -> some View {
        ZStack {
            Color(Look.background)
            Color(Look.ground).opacity(shown)
        }
        .ignoresSafeArea(edges: .vertical)
        .accessibilityHidden(true)
    }

    /// The side a menu is out on or being pulled out on; else the side last shown.
    private var drawn: Side {
        switch router.drawer {
        case .pages?: .pages
        case .conversations?: .conversations
        case nil: swipe.pages > 0 ? .pages : swipe.conversations > 0 ? .conversations : last
        }
    }

    enum Side {
        case pages, conversations, none
        /// Which way the content goes to show it.
        var sign: CGFloat {
            switch self {
            case .pages: 1
            case .conversations: -1
            case .none: 0
            }
        }
    }

    /// How far a menu is revealed, from none to all of it (0 to 1): all while it's out, less a
    /// swipe back; as far as the finger has pulled it while it's being pulled.
    private var revealed: CGFloat {
        let width = menuWidth
        if router.drawer != nil { return max(0, 1 - swipe.back / width) }
        return min(1, max(swipe.pages, swipe.conversations) / width)
    }

    /// Both menus, on the ground the content has shrunk from: none at rest, where the leaves' own
    /// grey is. Both are always made, the one not drawn unseen, so pulling one out never waits on
    /// its list being built (it was, at the first point of each pull, and whenever the side
    /// changed).
    private func menus(_ side: Side, shown: CGFloat) -> some View {
        ZStack {
            Color(Look.ground).opacity(shown).ignoresSafeArea()
            menu(.pages, drawn: side, shown: shown) { PagesDrawer(width: menuWidth) }
                .frame(maxWidth: .infinity, alignment: .leading)
            menu(.conversations, drawn: side, shown: shown) { ConversationsDrawer(width: menuWidth) }
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func menu<Drawer: View>(_ side: Side, drawn: Side, shown: CGFloat,
                                    @ViewBuilder _ drawer: () -> Drawer) -> some View {
        let shown = side == drawn ? shown : 0
        let out = side == drawn && router.drawer != nil
        return drawer()
            // Uncovered as the card goes aside, on the ground fading in under it: not faded in
            // itself, which had the whole list drawn a second time at every frame. The one last
            // shown stays under the card as it comes home, so it never goes at once, and is
            // hidden once it's there (`settled`).
            .opacity(side == drawn && (shown > 0 || !settled) ? 1 : 0)
            .animation(nil, value: side == drawn && (shown > 0 || !settled))
            .offset(x: -side.sign * (1 - shown) * Spacing.section)   // comes in a little as it's revealed
            .allowsHitTesting(out)   // put away, it lets go of touches at once
            .accessibilityHidden(!out)
            .simultaneousGesture(swipeBack(width: menuWidth))   // beside the list's own scrolling, never over it
            .scrollDisabled(swipe.moving)   // the list holds still while a swipe takes it away
    }

    /// A swipe back toward the menu's side, on it or on the card: the card follows the finger
    /// home, and goes home if let go where it would come to rest past halfway. Measured on the
    /// display, not on the card, which moves under the finger.
    private func swipeBack(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: Spacing.row, coordinateSpace: .global)
            .updating($swiping) { _, swiping, _ in swiping = true }
            .onChanged { drag in
                guard let across = swipe.across(drag) else { return }
                swipe.moves()
                swipe.back = max(0, -drawn.sign * across)
            }
            .onEnded { drag in
                defer { swipe.ended() }
                guard let across = swipe.across(drag) else { return }
                let back = -drawn.sign * across
                let closes = Settle.goesOn(across, drag, toward: -drawn.sign, half: width / 2)
                let speed = -drawn.sign * drag.velocity.width
                withAnimation(Settle.fromFinger(speed, over: closes ? width - back : -back, reduceMotion: reduceMotion)) {
                    if closes { router.drawer = nil }
                    swipe.back = 0
                }
            }
    }

    private func close() {
        withAnimation(motion) {
            router.drawer = nil
            swipe.back = 0
        }
    }

    /// Slides, or with Reduce Motion is there at once.
    private var motion: Animation? { reduceMotion ? nil : .spring(Settle.spring) }

    /// How wide a menu is. Where both leaves show, as wide as iOS's own sidebar (Kevin,
    /// 2026-11-30, of his pages at 390 pt, as wide as the page's leaf left them: "Please make the
    /// sidebar only take as much as a native sidebar would take"): the leaf beside it is whole,
    /// the other running off the display past it. Folded, where iOS has no sidebar, as narrow as
    /// its title allows (at a quarter of a leaf, the menu was chopped words).
    static func width(two: Bool) -> CGFloat { two ? sidebar : narrowest }

    /// How long the card takes to come home, with room to spare, in seconds: twice the spring's.
    private static let homeTime = 2 * Motion.standard
    /// The longest a pull is held at the display's full rate, in seconds, should its end be lost.
    private static let longestPull = 5.0
    /// The narrowest a menu is, its title on one line at the usual text size: "Conversations" is
    /// 189 pt in `ui.title`, and its margins 20 either side.
    private static let narrowest: CGFloat = 236
    /// iOS's own sidebar: the first column of a split view on an iPad.
    private static let sidebar: CGFloat = 320
}
