import SwiftUI
import DesignTokens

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

    /// Whether a swipe let go goes on to the far place it was moving to (`toward`, the sign of
    /// that way across, `half` the points to halfway there): where it would come to rest is past
    /// halfway, or it was flicked that way, as iOS's own paging decides. (By where it would rest
    /// alone, a short light flick came back: Kevin, 2026-11-29, "doesn't happen on first swipe".)
    static func goesOn(_ across: CGFloat, _ drag: DragGesture.Value, toward: CGFloat, half: CGFloat) -> Bool {
        let rests = across + drag.predictedEndTranslation.width - drag.translation.width
        return toward * rests > half || toward * drag.velocity.width > flick
    }

    /// How fast a swipe must be moving when let go to be a flick, in points a second.
    static let flick: CGFloat = 300
}
