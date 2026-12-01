import Foundation
import WriterCore

/// The main thread's stalls, in the log (`DiagnosticLog`): how long it was kept from answering,
/// whenever that was over 50 ms. The phone has no Instruments, so this is how the rebuild's
/// promise is checked on it: nothing on the main thread waits on the disk, JSON or the
/// companion (docs/todo.md, The rebuild). It asks every 50 ms, from a queue of its own, only
/// while the app is in front.
final class StallWatch: @unchecked Sendable {
    static let shared = StallWatch()

    private let queue = DispatchQueue(label: "stall-watch", qos: .utility)
    /// Only on `queue`.
    private var timer: DispatchSourceTimer?
    private var asking = false

    func start() {
        queue.async {
            guard self.timer == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now() + .milliseconds(50), repeating: .milliseconds(50), leeway: .milliseconds(10))
            timer.setEventHandler { self.ask() }   // the one watch, kept for the app's life
            timer.resume()
            self.timer = timer
        }
    }

    func stop() {
        queue.async {
            self.timer?.cancel()
            self.timer = nil
            self.asking = false
        }
    }

    /// Asks the main thread to answer, and notes how long it took. An answer that comes after
    /// the watch stopped (the app went away meanwhile) is no stall.
    private func ask() {
        guard !asking else { return }
        asking = true
        let asked = DispatchTime.now()
        DispatchQueue.main.async {
            let waited = Double(DispatchTime.now().uptimeNanoseconds - asked.uptimeNanoseconds) / 1e6
            self.queue.async {
                if self.timer != nil, waited > Self.stall, waited < Self.away {
                    DiagnosticLog.shared.note("STALL", .milliseconds("main", waited))
                }
                self.asking = false
            }
        }
    }

    /// A stall: more than three frames at 60 a second.
    private static let stall = 50.0
    /// Longer than this, in milliseconds, the app was away, not stalled.
    private static let away = 10_000.0
}
