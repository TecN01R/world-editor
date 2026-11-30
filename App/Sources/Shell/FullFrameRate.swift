import UIKit

/// The display held at its full rate while something moves, 120 frames a second on the Duo:
/// left to itself, iOS let SwiftUI's own animations fall to 80 or 60 for one frame in four,
/// about 105 a second on average, as a drawer came out (the phone's log, 2026-11-29; Kevin:
/// "Still looks stuttering and sloppy"); held, they ran at 118 to 120. A display link asking for
/// nothing less is how an app asks iOS for its full rate. Another `hold` ends the one under way.
@MainActor final class FullFrameRate: NSObject {
    private var link: CADisplayLink?
    private var ending: Task<Void, Never>?

    /// Holds the full rate for `seconds`.
    func hold(for seconds: Double) {
        end()
        let link = CADisplayLink(target: self, selector: #selector(tick))
        let fastest = Float(UIScreen.main.maximumFramesPerSecond)
        link.preferredFrameRateRange = CAFrameRateRange(minimum: fastest, maximum: fastest, preferred: fastest)
        link.add(to: .main, forMode: .common)
        self.link = link
        ending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.end() }
        }
    }

    private func end() {
        ending?.cancel()
        ending = nil
        link?.invalidate()
        link = nil
    }

    @objc private func tick() {}
}
