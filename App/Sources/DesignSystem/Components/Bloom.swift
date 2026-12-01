import UIKit
import DesignTokens

/// iMessage's Bloom on words that have just become something (a page's name turning to a link as
/// he types it): the letters swell one after another across the word and settle back (Kevin,
/// 2026-11-30: "Bloom is an iOS message effect where the letters get bigger across each letter
/// before returning to normal"). Copies of the letters swell over the words, which are hidden
/// until the wave has passed. Not with Reduce Motion, where the words just turn.
enum Bloom {
    /// The letters' copies, to find them again.
    private static let tag = 0xB100

    /// Blooms the letters of `range` of `view`'s text, in `color`.
    @MainActor static func show(in view: UITextView, range: NSRange, color: UIColor) {
        guard !UIAccessibility.isReduceMotionEnabled, NSMaxRange(range) <= view.textStorage.length,
              let font = view.font else { return }
        let words = view.textStorage.attributedSubstring(from: range).string
        var letters: [UILabel] = []
        var at = range.location
        for character in words {
            let length = String(character).utf16.count
            defer { at += length }
            guard !character.isWhitespace, let rect = rect(of: NSRange(location: at, length: length), in: view) else { continue }
            let letter = UILabel()
            letter.text = String(character)
            letter.font = font
            letter.textColor = color
            letter.tag = tag
            letter.isAccessibilityElement = false
            letter.sizeToFit()
            letter.center = CGPoint(x: rect.midX, y: rect.midY)
            view.addSubview(letter)
            letters.append(letter)
        }
        guard !letters.isEmpty else { return }
        view.textStorage.addAttribute(.foregroundColor, value: UIColor.clear, range: range)
        // Each letter swells and settles in a third of a second, the next a moment after.
        let each = Motion.standard, step = Motion.quick / 4
        for (i, letter) in letters.enumerated() {
            UIView.animateKeyframes(withDuration: each, delay: Double(i) * step, options: [.calculationModeCubic]) {
                UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 0.5) {
                    letter.transform = CGAffineTransform(scaleX: 1.6, y: 1.6)
                }
                UIView.addKeyframe(withRelativeStartTime: 0.5, relativeDuration: 0.5) { letter.transform = .identity }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(letters.count) * step + each) {
            guard letters.contains(where: { $0.superview != nil }) else { return }   // stopped meanwhile
            letters.forEach { $0.removeFromSuperview() }
            if NSMaxRange(range) <= view.textStorage.length, view.textStorage.attributedSubstring(from: range).string == words {
                view.textStorage.addAttribute(.foregroundColor, value: color, range: range)
            }
        }
    }

    /// Stops any bloom in `view` at once (he typed on): its copies go, and the words show again
    /// as the text is next coloured.
    @MainActor static func stop(in view: UITextView) {
        for letter in view.subviews where letter.tag == tag { letter.removeFromSuperview() }
    }

    /// Where `range` of `view`'s text is drawn, in the view's own coordinates.
    @MainActor private static func rect(of range: NSRange, in view: UITextView) -> CGRect? {
        guard let start = view.position(from: view.beginningOfDocument, offset: range.location),
              let end = view.position(from: start, offset: range.length),
              let text = view.textRange(from: start, to: end) else { return nil }
        let rect = view.firstRect(for: text)
        return rect.isNull || rect.isEmpty ? nil : rect
    }
}
