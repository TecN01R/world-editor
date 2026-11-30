import Foundation

/// The one place a world's files are written from: a serial queue off the main thread. Encoding
/// a page or a long conversation never holds up the screen, and files land in the order they
/// were asked for, so filing's pages are always on disk before the record that says what it did,
/// and a delete is never undone by a save still waiting to run.
public final class WorldWriter: Sendable {
    public static let shared = WorldWriter()

    private let queue = DispatchQueue(label: "app.world-editor.writer", qos: .userInitiated)

    public init() {}

    /// Runs `work` after every write asked for before it. A failure is logged by its kind only.
    public func write(_ work: @escaping @Sendable () throws -> Void) {
        queue.async {
            do { try work() } catch { DiagnosticLog.shared.note("SAVE ERROR", .error(error)) }
        }
    }

    /// Waits until everything asked for so far is on disk: before reading a file back, and when
    /// the app goes away.
    public func wait() { queue.sync {} }
}
