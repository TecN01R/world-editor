import SwiftUI

extension View {
    /// A screen of World with another over it, or with Focus mode over everything: not
    /// VoiceOver's to read until it's uncovered (docs/design.md, World). It stays made, so it is
    /// where he left it when he goes back; taps can't reach it, the screen over it being in
    /// their way.
    func covered(_ covered: Bool) -> some View {
        modifier(Covered(covered: covered))
    }
}

/// How a covered screen is kept from VoiceOver. The screen is put in a container of its own,
/// and it is the container that is hidden, with nothing else said of it: the shape in which a
/// whole leaf is hidden where one shows (`Leaves`), which leaves the accessibility tree
/// altogether. Through three renders (2026-11-28) the front page stayed in the tree under a
/// page, however it was told to hide, and each of those ways had turned its touches off first
/// (`allowsHitTesting`) on the same view; a text hidden on its own, and a leaf hidden whole,
/// were gone from the same trees. It is hidden while it's covered and otherwise left alone
/// (`isEnabled`): `accessibilityHidden(false)` is handed down to every element inside, over
/// what each says of itself.
private struct Covered: ViewModifier {
    let covered: Bool

    func body(content: Content) -> some View {
        #if DEBUG
        switch HidingTrial.way {
        case 1, 8:
            content.allowsHitTesting(!covered).accessibilityElement(children: .contain)
                .accessibilityHidden(true, isEnabled: covered)
        case 2, 7:
            content.accessibilityHidden(covered)
        case 3:
            content.accessibilityHidden(true, isEnabled: covered)
        case 4:
            content.accessibilityElement(children: .contain).accessibilityHidden(true, isEnabled: covered)
        case 5:
            shipped(content).allowsHitTesting(!covered)
        case 6:
            shipped(content.allowsHitTesting(!covered))
        default:
            shipped(content)
        }
        #else
        shipped(content)
        #endif
    }

    private func shipped(_ content: some View) -> some View {
        ZStack { content }
            .accessibilityElement(children: .contain)
            .accessibilityHidden(true, isEnabled: covered)
    }
}

#if DEBUG
/// TRIAL: which way of hiding a covered screen leaves it out of the accessibility tree. A scene
/// launched with `-hide <n>` (ci/scenes.txt, `probe-hide-<n>`) hides its covered screens the
/// nth way, and the render's tree says whether the front page is still in it. 0, and every
/// release build, is the way shipped. To go once the trees have answered.
enum HidingTrial {
    static let way = UserDefaults.standard.integer(forKey: "hide")
    /// Two of the ways are tried with nothing said about accessibility above World's screens:
    /// World no container, and the World leaf not hidden by the row of leaves.
    static var nothingAbove: Bool { way == 7 || way == 8 }
}
#endif

extension View {
    /// World as one thing to VoiceOver, its screens inside it (`WorldLeaf`).
    @ViewBuilder func worldContainer() -> some View {
        #if DEBUG
        if HidingTrial.nothingAbove { self } else { accessibilityElement(children: .contain) }
        #else
        accessibilityElement(children: .contain)
        #endif
    }

    /// The leaf that isn't in front, where one shows, is out of VoiceOver's way (`Leaves`).
    @ViewBuilder func leafHidden(_ hidden: Bool) -> some View {
        #if DEBUG
        if HidingTrial.nothingAbove { self } else { accessibilityHidden(true, isEnabled: hidden) }
        #else
        accessibilityHidden(true, isEnabled: hidden)
        #endif
    }
}
