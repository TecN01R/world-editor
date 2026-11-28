import Foundation
import WriterCore

/// What the app opens on, for the first state of `Router`: on a normal launch, where he left
/// off (the place kept for the world); in a scene (`LaunchScene`, a debug build in the
/// simulator), what the scene shows.
struct LaunchStart: Equatable, Sendable {
    enum Mode: Sendable { case read, edit, focus }
    /// The leaf in front and World's trail; nil for where he left off.
    var place: Place?
    /// How the page World shows is open.
    var mode = Mode.read

    /// The page World shows, if a scene opens on one.
    var page: UUID? { place?.pageShown }

    static let current: LaunchStart = {
        #if DEBUG
        if let scene = LaunchScene.current { return scene.start }
        #endif
        return LaunchStart()
    }()
}
