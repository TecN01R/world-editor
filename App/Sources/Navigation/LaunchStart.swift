import Foundation
import WriterCore

/// What the app opens on, for the first state of `Navigator`: on a normal launch, where he left
/// off (the place kept for the world); in a scene (`LaunchScene`, a debug build in the
/// simulator), what the scene shows.
struct LaunchStart: Sendable {
    enum Mode: Sendable { case read, edit, focus }
    /// What's open, pushed and beside; nil for where he left off.
    var navigation: Navigation?
    /// How the page in front is open.
    var mode = Mode.read

    /// The page in front, if a scene opens on one.
    var page: UUID? { navigation.flatMap { $0.pageBeside ?? $0.pageInFront } }

    static let current: LaunchStart = {
        #if DEBUG
        if let scene = LaunchScene.current { return scene.start }
        #endif
        return LaunchStart()
    }()
}
