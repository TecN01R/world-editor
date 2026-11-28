import Foundation

/// What the app opens on, for the first state of `Router` and `RootView`: on a normal launch,
/// the world's conversation as it was left; in a scene (`LaunchScene`, a debug build in the
/// simulator), what the scene shows. What will replace RootView's shell reads the same.
struct LaunchStart: Equatable, Sendable {
    enum Mode: Sendable { case read, edit, focus }
    /// What's in front when no page is open.
    var screen = RootView.Screen.conversation
    /// The drawer is out: folded, in front; unfolded, over the screen.
    var drawer = false
    /// The page open, and how.
    var page: UUID?
    var mode = Mode.read

    static let current: LaunchStart = {
        #if DEBUG
        if let scene = LaunchScene.current { return scene.start }
        #endif
        return LaunchStart()
    }()
}
