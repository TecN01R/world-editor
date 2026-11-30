import UIKit

/// TRIAL: how smoothly something moved, measured on the phone (Kevin, 2026-11-29, of the drawers:
/// "Still looks stuttering and sloppy"). For a while after `measure`, every frame the display
/// shows the app is counted, then one FRAMES line goes to the log (`trialLog`): how many, how
/// many a second, how many were late (more than one and a half of the display's own frames
/// apart: the app's main thread held up), and the longest, with what the display can do and
/// whether Low Power Mode held it back. Another measure ends the one under way.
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
        link.preferredFrameRateRange = CAFrameRateRange(minimum: fastest / 2, maximum: fastest, preferred: fastest)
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
