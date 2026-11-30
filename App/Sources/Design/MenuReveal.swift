import SwiftUI
import DesignTokens

/// A sideways swipe as it goes: how far it has pulled a menu out, or a menu that's out back, or
/// turned the leaves. Its own object, so that only what moves (`RevealsMenus`, `Turned`) is set
/// again as the finger moves, not the whole of the leaves under it (it was, at every point of a
/// swipe, and the reveal juddered: Kevin, 2026-11-29, "A little juttery and glitchy but overall
/// what I want").
@MainActor @Observable final class Swipe {
    /// A menu being pulled out from its side, while none is out.
    var pages: CGFloat = 0
    var conversations: CGFloat = 0
    /// A menu that's out, being swiped back.
    var back: CGFloat = 0
    /// The leaves being turned, folded: how far the row has followed the finger, toward Talk
    /// below nought.
    var turn: CGFloat = 0

    /// Whether the swipe under way is sideways, decided once at its start (so drifting up or down
    /// as it goes never stops it under the finger), and how far across it had gone then.
    private enum Lock { case undecided, sideways(from: CGFloat), other }
    @ObservationIgnored private var lock = Lock.undecided

    /// How far a drag has gone across since it was found to be sideways; nil if it isn't one.
    /// Measured from where it began following, so the content doesn't jump by the distance a drag
    /// goes before it starts.
    func across(_ drag: DragGesture.Value) -> CGFloat? {
        if case .undecided = lock {
            let (across, down) = (drag.translation.width, drag.translation.height)
            lock = abs(across) > Self.sideways * abs(down) ? .sideways(from: across) : .other
        }
        guard case .sideways(let from) = lock else { return nil }
        return drag.translation.width - from
    }

    /// The swipe is over: the next is decided afresh.
    func letGo() { lock = .undecided }

    /// A swipe iOS took away (a drag's end isn't reported then): what it moved goes home. Called
    /// once its touch has gone; does nothing where its end was reported, which let it go.
    func comeBack(_ animation: Animation?) {
        if case .undecided = lock { return }
        letGo()
        withAnimation(animation) {
            pages = 0
            conversations = 0
            back = 0
            turn = 0
        }
    }

    /// How much more across than down a swipe must go to be sideways.
    private static let sideways: CGFloat = 1.5
}

/// How what follows the finger comes to rest when let go: the app's spring for a larger change
/// (`Motion.standard`, without bounce), starting at the finger's speed, so letting go never
/// stops it dead before it moves on.
enum Settle {
    static let spring = Spring(duration: Motion.standard, bounce: 0)

    /// `speed` in points a second, toward where it comes to rest; `distance` the points left to go
    /// there. With Reduce Motion, nothing: it's there at once.
    static func fromFinger(_ speed: CGFloat, over distance: CGFloat, reduceMotion: Bool) -> Animation? {
        guard !reduceMotion else { return nil }
        guard abs(distance) >= 1 else { return .spring(spring) }
        // No faster than the spring itself starts back: faster, it would run past its place.
        let fastest = 2 * .pi / Motion.standard
        return .interpolatingSpring(spring, initialVelocity: min(max(speed / distance, 0), fastest))
    }

    /// Where a drag would come to rest if let go now, across: `across` thrown on by its speed.
    static func ahead(_ across: CGFloat, _ drag: DragGesture.Value) -> CGFloat {
        across + drag.predictedEndTranslation.width - drag.translation.width
    }
}

/// The leaves' row slid to the one in front, and on under the finger while a swipe turns it.
struct Turned: ViewModifier {
    let swipe: Swipe
    /// Where the row rests.
    let at: CGFloat

    func body(content: Content) -> some View { content.offset(x: at + swipe.turn) }
}

/// A rectangle cut only at the sides, running on past the view at its top and foot (under the
/// status bar, the box and the keyboard): what's slid off the side never shows under the Duo's
/// column. A clip of the view's own shape, not a mask: a mask the size of the screen had every
/// frame drawn twice, scrolling and typing included.
struct SidesOnly: Shape {
    func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: 0, dy: -rect.height)) }
}

/// The content as a card: running on past the view to the display's top and foot (`bleed`),
/// rounded as it shrinks.
private struct Card: Shape {
    var radius: CGFloat
    let bleed: EdgeInsets

    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let card = CGRect(x: rect.minX, y: rect.minY - bleed.top, width: rect.width,
                          height: rect.height + bleed.top + bleed.bottom)
        return Path(roundedRect: card, cornerRadius: radius, style: .continuous)
    }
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
    let swipe: Swipe
    /// How wide the content is.
    let across: CGFloat
    /// What iOS keeps at the display's top and foot: the card runs on under it.
    let bleed: EdgeInsets
    /// The side last shown, kept so the menu fades out with the card coming home rather than
    /// going at once.
    @State private var last = Side.none
    /// A swipe back is under way: once it isn't and its end wasn't reported, it was taken away.
    @GestureState private var swiping = false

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
            .clipShape(Card(radius: Radius.sheet * shown, bleed: bleed))
            .scaleEffect(1 - Self.shrinks * shown)
            .offset(x: side.sign * shown * (width + Spacing.gap - across * Self.shrinks / 2))
            // Cut where the content ends, as at the display's edge: slid right, the card went on
            // under the Duo's column, its clock and buttons over the page (Kevin's screenshot,
            // 2026-11-29: "Does this look professional or sloppy to you").
            .clipShape(SidesOnly())
            .accessibilityHidden(router.drawer != nil)
            .background { menus(side, width: width, shown: shown) }
            .onChange(of: side) { _, side in last = side }
            .onChange(of: swiping) { _, swiping in
                let settle = motion
                if !swiping { DispatchQueue.main.async { [swipe] in swipe.comeBack(settle) } }
            }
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
        let width = Self.width(across)
        if router.drawer != nil { return max(0, 1 - swipe.back / width) }
        return min(1, max(swipe.pages, swipe.conversations) / width)
    }

    /// Both menus, on the ground the content has shrunk from: none at rest, where the leaves' own
    /// grey is. Both are always made, the one not drawn unseen, so pulling one out never waits on
    /// its list being built (it was, at the first point of each pull, and whenever the side
    /// changed).
    private func menus(_ side: Side, width: CGFloat, shown: CGFloat) -> some View {
        ZStack {
            Color(Look.ground).opacity(shown).ignoresSafeArea()
            menu(.pages, drawn: side, shown: shown, width: width) { PagesDrawer(width: width) }
                .frame(maxWidth: .infinity, alignment: .leading)
            menu(.conversations, drawn: side, shown: shown, width: width) { ConversationsDrawer(width: width) }
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func menu<Drawer: View>(_ side: Side, drawn: Side, shown: CGFloat, width: CGFloat,
                                    @ViewBuilder _ drawer: () -> Drawer) -> some View {
        let shown = side == drawn ? shown : 0
        let out = side == drawn && router.drawer != nil
        return drawer()
            .opacity(shown)
            .offset(x: -side.sign * (1 - shown) * Spacing.section)   // comes in a little as it's revealed
            .allowsHitTesting(out)   // put away, it lets go of touches at once
            .accessibilityHidden(!out)
            .simultaneousGesture(swipeBack(width: width))   // beside the list's own scrolling, never over it
    }

    /// A swipe back toward the menu's side, on it or on the card: the card follows the finger
    /// home, and goes home if let go where it would come to rest past halfway. Measured on the
    /// display, not on the card, which moves under the finger.
    private func swipeBack(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: Spacing.row, coordinateSpace: .global)
            .updating($swiping) { _, swiping, _ in swiping = true }
            .onChanged { drag in
                guard let across = swipe.across(drag) else { return }
                swipe.back = max(0, -drawn.sign * across)
            }
            .onEnded { drag in
                defer { swipe.letGo() }
                guard let across = swipe.across(drag) else { return }
                let back = -drawn.sign * across
                let closes = -drawn.sign * Settle.ahead(across, drag) > width / 2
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

    /// Slides and shrinks, or with Reduce Motion is there at once.
    private var motion: Animation? { reduceMotion ? nil : .spring(Settle.spring) }

    /// How wide a menu is: two thirds of a folded leaf, the card keeping a third in view beside
    /// it, enough to read as the page set aside (at a quarter it was chopped words).
    static func width(_ across: CGFloat) -> CGFloat { min(across * menuShare, widestMenu) }

    /// How much the content shrinks to show a menu; how much of a leaf a menu may take, and at
    /// most how wide it is.
    private static let shrinks: CGFloat = 0.18
    private static let menuShare: CGFloat = 0.66
    private static let widestMenu: CGFloat = 320
}
