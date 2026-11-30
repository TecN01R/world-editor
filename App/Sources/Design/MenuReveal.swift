import SwiftUI
import DesignTokens

/// How far a finger has pulled a menu out, or a menu that's out back, so far. Its own object, so
/// that only the reveal (`RevealsMenus`) is set again as the finger moves, not the whole of the
/// leaves under it (it was, at every point of a swipe, and the reveal juddered: Kevin,
/// 2026-11-29, "A little juttery and glitchy but overall what I want").
@MainActor @Observable final class MenuPull {
    /// A menu being pulled out from its side, while none is out.
    var pages: CGFloat = 0
    var conversations: CGFloat = 0
    /// A menu that's out, being swiped back.
    var back: CGFloat = 0
}

/// The menus revealed by the content shrinking aside (docs/design.md, The two leaves; Kevin,
/// 2026-11-29: "the content sort of shrinks down and the menus reveal themselves", with a
/// picture of a scale-down drawer): the content, both leaves and the box, shrinks into a rounded
/// card that slides right to show all his pages on the ground at the left, or left to show his
/// conversations at the right, following the finger while pulled. A tap on the card, or a swipe
/// back, brings it home. While a menu is out, the card is out of VoiceOver's way.
struct RevealsMenus: ViewModifier {
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let pull: MenuPull
    /// How wide the content is.
    let across: CGFloat
    /// The side last shown, kept so the menu fades out with the card coming home rather than
    /// going at once.
    @State private var last = Side.none

    func body(content: Content) -> some View {
        let shown = revealed, side = drawn, width = Self.width(across)
        content
            // The card: the leaves' own grey from the display's top to its foot, so the strip
            // under the box goes with it, rounded as it shrinks.
            .background(Color(Look.background).ignoresSafeArea(edges: .vertical))
            .overlay {
                if router.drawer != nil {
                    Color.clear.contentShape(.rect)
                        .onTapGesture(perform: close)
                        .gesture(swipeBack(width: width))
                }
            }
            .mask {
                RoundedRectangle(cornerRadius: Radius.sheet * shown, style: .continuous)
                    .ignoresSafeArea(edges: .vertical)
            }
            .scaleEffect(1 - Self.shrinks * shown)
            .offset(x: side.sign * shown * (width + Spacing.gap - across * Self.shrinks / 2))
            // Cut where the content ends, as at the display's edge: slid right, the card went on
            // under the Duo's column, its clock and buttons over the page (Kevin's screenshot,
            // 2026-11-29: "Does this look professional or sloppy to you").
            .mask { Rectangle().ignoresSafeArea(edges: .vertical) }
            .accessibilityHidden(router.drawer != nil)
            .background { menu(side, width: width, shown: shown) }
            .onChange(of: side) { _, side in last = side }
    }

    /// The side a menu is out on or being pulled out on; else the side last shown.
    private var drawn: Side {
        switch router.drawer {
        case .pages?: .pages
        case .conversations?: .conversations
        case nil: pull.pages > 0 ? .pages : pull.conversations > 0 ? .conversations : last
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
        let width = Self.width(across)
        if router.drawer != nil { return max(0, 1 - pull.back / width) }
        return min(1, max(pull.pages, pull.conversations) / width)
    }

    /// The menu, on the ground the content has shrunk from: none at rest, where the leaves' own
    /// grey is.
    private func menu(_ side: Side, width: CGFloat, shown: CGFloat) -> some View {
        ZStack(alignment: side == .conversations ? .trailing : .leading) {
            Color(Look.ground).opacity(shown).ignoresSafeArea()
            Group {
                switch side {
                case .pages: PagesDrawer(width: width)
                case .conversations: ConversationsDrawer(width: width)
                case .none: EmptyView()
                }
            }
            .opacity(shown)
            .offset(x: -side.sign * (1 - shown) * Spacing.section)   // comes in a little as it's revealed
            .allowsHitTesting(router.drawer != nil)   // put away, it lets go of touches at once
            .accessibilityHidden(router.drawer == nil)
            .simultaneousGesture(swipeBack(width: width))   // beside the list's own scrolling, never over it
        }
    }

    /// A swipe back toward the menu's side, on it or on the card: the card follows the finger
    /// home, and comes back if let go a third of the way. Measured on the display, not on the
    /// card, which moves under the finger.
    private func swipeBack(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: Spacing.row, coordinateSpace: .global)
            .onChanged { drag in
                let back = -drawn.sign * drag.translation.width
                if back > 0, back > 1.5 * abs(drag.translation.height) { pull.back = back }
            }
            .onEnded { _ in
                if pull.back > width / 3 { close() } else { withAnimation(motion) { pull.back = 0 } }
            }
    }

    private func close() {
        withAnimation(motion) {
            router.drawer = nil
            pull.back = 0
        }
    }

    /// Slides and shrinks, or with Reduce Motion is there at once.
    private var motion: Animation? { reduceMotion ? nil : .smooth(duration: Motion.standard) }

    /// How wide a menu is: two thirds of a folded leaf, the card keeping a third in view beside
    /// it, enough to read as the page set aside (at a quarter it was chopped words).
    static func width(_ across: CGFloat) -> CGFloat { min(across * menuShare, widestMenu) }

    /// How much the content shrinks to show a menu; how much of a leaf a menu may take, and at
    /// most how wide it is.
    private static let shrinks: CGFloat = 0.18
    private static let menuShare: CGFloat = 0.66
    private static let widestMenu: CGFloat = 320
}
