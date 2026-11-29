import SwiftUI

extension View {
    /// A screen of World with another over it, with Focus mode over everything, or in the leaf
    /// that isn't in front where one shows: not for taps or VoiceOver until it's uncovered
    /// (docs/design.md, World). It stays made, so it is where he left it when he goes back.
    ///
    /// Nothing above World's screens may say anything of accessibility, or this is not heard.
    /// The front page stayed in the accessibility tree under a page through three renders,
    /// however it was told to hide, while World was a container of its own and the row of
    /// leaves hid the World leaf from outside (even where that said "no change"). Eight ways
    /// of hiding were then rendered side by side (2026-11-29): the six under those two left
    /// the front page in the tree, and the two with nothing above it left it out, this one
    /// among them. So World is no container, the leaf isn't hidden from outside, and a screen
    /// in the leaf that isn't in front is covered as one under another is (`WorldLeaf`).
    ///
    /// It is hidden while it's covered and otherwise left alone (`isEnabled`), never told that
    /// it isn't hidden: `accessibilityHidden(false)` is handed down to every element inside,
    /// over what each says of itself.
    func covered(_ covered: Bool) -> some View {
        allowsHitTesting(!covered)
            .accessibilityElement(children: .contain)
            .accessibilityHidden(true, isEnabled: covered)
    }
}
