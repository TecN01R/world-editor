import UIKit
import DesignTokens

/// A moment's bloom of the accent behind words that have just become something, as iMessage's
/// Bloom: it swells out from them and fades (Kevin, 2026-11-30: "make it do that little Bloom
/// or Ripple animation when it detects a page in your outgoing chat and turn it blue"). Not
/// with Reduce Motion, where the words just turn.
enum Bloom {
    /// Blooms behind `range` of `view`'s text, on each line it runs over.
    @MainActor static func show(in view: UITextView, range: NSRange) {
        guard !UIAccessibility.isReduceMotionEnabled,
              let start = view.position(from: view.beginningOfDocument, offset: range.location),
              let end = view.position(from: start, offset: range.length),
              let words = view.textRange(from: start, to: end) else { return }
        for rect in view.selectionRects(for: words).map(\.rect) where rect.width > 1 {
            let glow = CALayer()
            glow.frame = rect.insetBy(dx: -Spacing.tight, dy: -Spacing.tight / 2)
            glow.cornerRadius = glow.frame.height / 2
            glow.backgroundColor = view.tintColor.withAlphaComponent(0.4).cgColor
            glow.opacity = 0   // where it ends; the animation runs from full
            view.layer.insertSublayer(glow, at: 0)   // behind the words
            let swell = CABasicAnimation(keyPath: "transform.scale")
            swell.fromValue = 0.6
            swell.toValue = 1.3
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1
            fade.toValue = 0
            let bloom = CAAnimationGroup()
            bloom.animations = [swell, fade]
            bloom.duration = Motion.arrival
            bloom.timingFunction = CAMediaTimingFunction(name: .easeOut)
            CATransaction.begin()
            CATransaction.setCompletionBlock { glow.removeFromSuperlayer() }
            glow.add(bloom, forKey: "bloom")
            CATransaction.commit()
        }
    }
}
