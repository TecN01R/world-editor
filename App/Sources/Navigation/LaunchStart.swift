import Foundation
import WriterCore

/// What the app opens on, for the first state of `Navigator`: on a normal launch, a new
/// conversation; in a scene (`LaunchScene`, a debug build in the simulator), what the scene shows.
struct LaunchStart: Sendable {
    enum Mode: Sendable { case read, edit, focus }
    /// What's open, pushed and beside; nil for a new conversation.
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

    /// The conversation a scene opens in (`LaunchScene.writeWorld` names it); nil on a normal
    /// launch, which opens a new one.
    static func sceneConversation(in world: UUID) -> UUID? {
        #if DEBUG
        guard LaunchScene.current != nil else { return nil }
        return UserDefaults.standard.string(forKey: "worldConversation." + world.uuidString).flatMap(UUID.init)
        #else
        nil
        #endif
    }
}
