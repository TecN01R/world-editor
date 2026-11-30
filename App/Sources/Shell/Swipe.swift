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
    /// A sideways swipe is moving a menu or the leaves: what scrolls under the finger holds still
    /// until it's let go, as under iOS's own paging (`Turned`). Drifting a little up or down as
    /// it went, the swipe scrolled the conversation as the card shrank (Kevin, 2026-11-30:
    /// "There's some sliding of the content when I open the right drawer").
    private(set) var moving = false

    /// The swipe is moving something (`moving`).
    func moves() { if !moving { moving = true } }

    /// A tap that ends a sideways swipe isn't a tap: a drawer's row under the finger fired as the
    /// swipe put the drawer away, opening its page or conversation (Kevin, 2026-11-30: "when I'm
    /// closing the drawer it almost always switches conversations or opens new pages which
    /// should never happen"), and a row in a leaf could as the leaves turned. Held while the swipe
    /// moves and a moment after, as iOS may end the row's press before or after the swipe
    /// (`RowButtonStyle`).
    var holdsTaps: Bool { moving || heldUntil.map { ContinuousClock.now < $0 } == true }
    @ObservationIgnored private var heldUntil: ContinuousClock.Instant?

    /// The swipe under way: where it began (a drag from anywhere else is another swipe), whether
    /// it is sideways, decided once at its start so drifting up or down as it goes never stops it
    /// under the finger, how far across it had gone then, and whether its end has been dealt with.
    /// Kept by where it began, not cleared at its end: iOS may report a swipe's touch gone before
    /// its end, and a swipe whose state was cleared first was let go as if it hadn't moved (Kevin,
    /// 2026-11-29: "Sometimes the switch between the page and the companion doesn't happen on
    /// first swipe").
    private struct Lock {
        let start: CGPoint
        let sideways: Bool
        let from: CGFloat
        var ended = false
    }
    @ObservationIgnored private var lock: Lock?

    /// How far a drag has gone across since it was found to be sideways (more across than down
    /// at its start); nil if it isn't one. Measured from where it began following, so the content
    /// doesn't jump by the distance a drag goes before it starts.
    func across(_ drag: DragGesture.Value) -> CGFloat? {
        if lock?.start != drag.startLocation {
            let (across, down) = (drag.translation.width, drag.translation.height)
            lock = Lock(start: drag.startLocation, sideways: abs(across) > abs(down), from: across)
        }
        guard let lock, lock.sideways else { return nil }
        return drag.translation.width - lock.from
    }

    /// The swipe's end was reported, and what it moved sent where it goes.
    func ended() {
        lock?.ended = true
        stops()
    }

    /// A swipe iOS took away (a drag's end isn't reported then): what it moved goes home. Called
    /// once its touch has gone; does nothing where its end was dealt with. Where the end is
    /// reported after this, it is still dealt with as usual.
    func comeBack(_ animation: Animation?) {
        stops()
        guard lock?.ended == false else { return }
        lock?.ended = true
        withAnimation(animation) {
            pages = 0
            conversations = 0
            back = 0
            turn = 0
        }
    }

    private func stops() {
        guard moving else { return }
        moving = false
        heldUntil = .now + .milliseconds(300)
    }
}

/// The leaves' row slid to the one in front, and on under the finger while a swipe turns it;
/// their scrolling held while a swipe moves anything (`Swipe.moving`).
struct Turned: ViewModifier {
    let swipe: Swipe
    /// Where the row rests.
    let at: CGFloat

    func body(content: Content) -> some View { content.offset(x: at + swipe.turn).scrollDisabled(swipe.moving) }
}
