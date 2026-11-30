import UIKit

/// The display held at its full rate while something moves, 120 frames a second on the Duo:
/// left to itself, iOS let SwiftUI's own animations fall to 80 or 60 for one frame in four,
/// about 105 a second on average, as a drawer came out (the phone's FRAMES lines, 2026-11-29;
/// Kevin: "Still looks stuttering and sloppy"). A display link asking for nothing less is how
/// an app asks iOS for its full rate.
///
/// TRIAL: it also measures what it holds: when it ends, one FRAMES line goes to the log
/// (`trialLog`): how many frames, how many a second, how many were late (more than one and a
/// half of the display's own frames apart), and the longest, with what the display can do and
/// whether Low Power Mode held it back. Another `measure` ends the one under way.
@MainActor final class FrameMeter: NSObject {
    private var name = ""
    private var link: CADisplayLink?
    private var first: CFTimeInterval?
    private var last: CFTimeInterval?
    private var frames = 0, late = 0
    private var longest: CFTimeInterval = 0
    private var ending: Task<Void, Never>?

    func measure(_ name: String, for seconds: Double) {
        end()
        self.name = name
        (first, last, frames, late, longest) = (nil, nil, 0, 0, 0)
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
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
        guard let link else { return }
        link.invalidate()
        self.link = nil
        guard let first, let last, frames > 1 else { return }
        let seconds = last - first
        trialLog(String(format: "FRAMES %@: %d in %.2f s, %.0f a second, %d late, longest %.1f ms; display up to %d a second%@",
                        name, frames, seconds, Double(frames - 1) / max(seconds, 0.001), late, longest * 1000,
                        UIScreen.main.maximumFramesPerSecond,
                        ProcessInfo.processInfo.isLowPowerModeEnabled ? ", Low Power Mode on" : ""))
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        if let last {
            let gap = now - last
            longest = max(longest, gap)
            if gap > 1.5 / Double(UIScreen.main.maximumFramesPerSecond) { late += 1 }
        } else {
            first = now
        }
        last = now
        frames += 1
    }
}
