import UIKit
import DesignTokens

/// iMessage's Bloom on words that have just become something (a page's name turning to a link as
/// he types it): the letters swell one after another across the word and settle back with
/// iOS's bouncy spring (Kevin, 2026-11-30: "Bloom is an iOS message effect where the letters get
/// bigger across each letter before returning to normal"). Copies of the letters swell over the
/// words, which are hidden under them until the wave has passed. It runs on while he types on,
/// and stops only when the words themselves change (`stop`). Not with Reduce Motion, where the
/// words just turn.
@MainActor final class Bloom {
    /// Where the words are in the text.
    let range: NSRange
    private var letters: [UILabel]

    /// How long a letter takes to swell; it then settles on iOS's bouncy spring.
    private static let swell = Motion.quick
    /// How long after a letter the next begins: between the first try and the second (Kevin,
    /// 2026-11-30: "It's a little fast the letter by letter", then "Slightly faster").
    private static let step = Motion.quick * 0.4
    /// How long a letter's settling spring runs.
    private static let settle = Motion.standard * 1.5
    /// How large a letter swells.
    private static let largest: CGFloat = 1.6

    private init(range: NSRange, letters: [UILabel]) {
        self.range = range
        self.letters = letters
    }

    /// Blooms the letters of `range` of `view`'s text, in `color`; `ended` once the wave has
    /// passed and the words show again. Nil with Reduce Motion, or nothing to bloom.
    static func start(in view: UITextView, range: NSRange, color: UIColor, ended: @escaping () -> Void) -> Bloom? {
        guard !UIAccessibility.isReduceMotionEnabled, NSMaxRange(range) <= view.textStorage.length,
              let font = view.font else { return nil }
        var letters: [UILabel] = []
        var at = range.location
        for character in view.textStorage.attributedSubstring(from: range).string {
            let length = String(character).utf16.count
            defer { at += length }
            guard !character.isWhitespace, let rect = rect(of: NSRange(location: at, length: length), in: view) else { continue }
            let letter = UILabel()
            letter.text = String(character)
            letter.font = font
            letter.textColor = color
            letter.isAccessibilityElement = false
            letter.sizeToFit()
            letter.center = CGPoint(x: rect.midX, y: rect.midY)
            view.addSubview(letter)
            letters.append(letter)
        }
        guard !letters.isEmpty else { return nil }
        let bloom = Bloom(range: range, letters: letters)
        for (i, letter) in letters.enumerated() {
            UIView.animate(withDuration: swell, delay: Double(i) * step, options: [.curveEaseOut]) {
                letter.transform = CGAffineTransform(scaleX: largest, y: largest)
            } completion: { _ in
                UIView.animate(springDuration: settle, bounce: 0.3) {   // iOS's bouncy spring
                    letter.transform = .identity
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(letters.count) * step + swell + settle) { [weak bloom] in
            guard let bloom, !bloom.letters.isEmpty else { return }   // stopped meanwhile
            bloom.stop()
            ended()
        }
        return bloom
    }

    /// Ends it at once: its copies go, for the words to show again.
    func stop() {
        letters.forEach { $0.removeFromSuperview() }
        letters = []
    }

    /// Where `range` of `view`'s text is drawn, in the view's own coordinates.
    private static func rect(of range: NSRange, in view: UITextView) -> CGRect? {
        guard let start = view.position(from: view.beginningOfDocument, offset: range.location),
              let end = view.position(from: start, offset: range.length),
              let text = view.textRange(from: start, to: end) else { return nil }
        let rect = view.firstRect(for: text)
        return rect.isNull || rect.isEmpty ? nil : rect
    }
}
