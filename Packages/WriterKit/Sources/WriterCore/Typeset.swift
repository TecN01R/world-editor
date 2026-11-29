import Foundation

/// The author's words as print sets them, for reading (Kevin, 2026-11-27: "the text has to look
/// gorgeous like it was printed"): curly quotes and apostrophes, true dashes and ellipses. Only
/// ever for showing: what the author typed is stored as they typed it.
public enum Typeset {
    /// One thing print sets differently: the stretch of the text it replaces, in UTF-16 units
    /// (as TextKit and `NSRange` count), and what it becomes.
    public struct Change: Equatable, Sendable {
        public var range: Range<Int>
        public var replacement: String
    }

    /// `text` as print sets it.
    public static func printed(_ text: String) -> String {
        var units = Array(text.utf16)
        for change in changes(in: text).reversed() {
            units.replaceSubrange(change.range, with: change.replacement.utf16)
        }
        return String(decoding: units, as: UTF16.self)
    }

    /// What print sets differently in `text`, first to last, so styled text can be changed in
    /// place, keeping its styles and links:
    /// - a straight quote opens (“ ‘) at the start, after a space, a bracket or an opening quote,
    ///   and after a dash when a word follows; otherwise it closes (” ’);
    /// - an apostrophe after a letter or digit, or before a digit ('90s), is ’;
    /// - two or three hyphens are an em dash (—); one, or four or more (a rule), stay;
    /// - an em dash, typed or made of hyphens, keeps to the word it follows (`held`): a line can
    ///   end with one but never begins with one;
    /// - three dots are an ellipsis (…).
    public static func changes(in text: String) -> [Change] {
        let scalars = Array(text.unicodeScalars)
        var changes: [Change] = []
        var at = 0                                // UTF-16 offset of scalars[i]
        var previous: Unicode.Scalar?             // the one before, as printed
        var i = 0
        while i < scalars.count {
            let scalar = scalars[i]
            let next = i + 1 < scalars.count ? scalars[i + 1] : nil
            let earlier = i >= 2 ? scalars[i - 2] : nil   // the one before `previous`, as typed
            // Hyphens and dots count in runs: how many in a row start here.
            var run: Int { scalars[i...].prefix { $0 == scalar }.count }
            var replacement: String?
            var length = 1
            var back = 0                          // UTF-16 units before `at` the change takes in too
            switch scalar {
            case "\"":
                replacement = opens(after: previous, before: next) ? "\u{201C}" : "\u{201D}"
            case "'":
                let apostrophe = previous.map(isWord) == true || next.map(isDigit) == true
                replacement = !apostrophe && opens(after: previous, before: next) ? "\u{2018}" : "\u{2019}"
            case "-":
                length = run
                if length == 2 || length == 3 {
                    let hold = held(after: earlier, previous) ?? ("", 0)
                    replacement = hold.prefix + "\u{2014}"
                    back = hold.back
                }
            case "\u{2014}":
                // Typed as a dash already: iOS makes one of two hyphens as he types.
                if let hold = held(after: earlier, previous) {
                    replacement = hold.prefix + "\u{2014}"
                    back = hold.back
                }
            case ".":
                length = min(run, 3)
                if length == 3 { replacement = "\u{2026}" }
            default:
                break
            }
            if let replacement {
                changes.append(Change(range: (at - back)..<(at + length), replacement: replacement))
                previous = replacement.unicodeScalars.last
            } else {
                previous = scalars[i + length - 1]
            }
            at += scalars[i..<(i + length)].reduce(0) { $0 + $1.utf16.count }
            i += length
        }
        return changes
    }

    /// The place in `text` as typed that is `printed` UTF-16 units into its print (`printed(_:)`):
    /// the place he touched where the page is read, for the caret where it's edited. A place
    /// inside what print set differently (the dash of "--") is after what was typed for it.
    public static func typedOffset(ofPrinted printed: Int, in text: String) -> Int {
        var longer = 0   // how much longer the print is than what was typed, as far as it has been read
        for change in changes(in: text) {
            let start = change.range.lowerBound + longer   // where the change begins in the print
            guard printed > start else { break }
            let length = change.replacement.utf16.count
            if printed < start + length { return change.range.upperBound }
            longer += length - change.range.count
        }
        return min(max(printed - longer, 0), text.utf16.count)
    }

    /// The same for a page's writing printed as its `paragraphs` one to a line, with a line
    /// break between them: which paragraph the place is in, and where in it as typed. A place
    /// past the end is the end of the last paragraph.
    public static func typedPlace(ofPrinted printed: Int, in paragraphs: [String]) -> (paragraph: Int, offset: Int) {
        var left = max(printed, 0)
        for (i, text) in paragraphs.enumerated() {
            let length = Self.printed(text).utf16.count
            if left <= length { return (i, typedOffset(ofPrinted: left, in: text)) }
            left -= length + 1   // its line break
        }
        return (max(paragraphs.count - 1, 0), paragraphs.last?.utf16.count ?? 0)
    }

    /// What holds a dash to the word it follows, so the dash can't be carried to the start of the
    /// next line (a chapter was set with "—”" alone on a line, and "— or" beginning another,
    /// 2026-11-28). `earlier` and `previous` are the two scalars before the dash, in order. The
    /// `prefix` goes before the dash, and the change starts `back` UTF-16 units before it:
    /// - right after a word or its punctuation, a word joiner (U+2060: no width, no line break
    ///   either side), back 0;
    /// - after one space (U+0020) that follows a word, a no-break space in that space's place,
    ///   back 1.
    /// Nil where there's nothing to hold it to (the start of the text, a space at the start, more
    /// space than one, any other space or line break) or a joiner or no-break space is there already.
    private static func held(after earlier: Unicode.Scalar?, _ previous: Unicode.Scalar?) -> (prefix: String, back: Int)? {
        guard let previous else { return nil }
        if previous == " " {
            guard let earlier, !earlier.properties.isWhitespace else { return nil }
            return ("\u{00A0}", 1)
        }
        guard !previous.properties.isWhitespace, previous != "\u{2060}" else { return nil }
        return ("\u{2060}", 0)
    }

    /// Whether a quote between `previous` and `next` opens rather than closes.
    private static func opens(after previous: Unicode.Scalar?, before next: Unicode.Scalar?) -> Bool {
        guard let previous else { return true }
        if previous.properties.isWhitespace || "([{\u{201C}\u{2018}".unicodeScalars.contains(previous) { return true }
        // After a dash, it opens what follows ("He said—“Go”") or closes what broke off ("“Wait—”").
        if "-\u{2013}\u{2014}".unicodeScalars.contains(previous) { return next.map(isWord) ?? false }
        return false
    }

    private static func isWord(_ scalar: Unicode.Scalar) -> Bool {
        let properties = scalar.properties
        return properties.isAlphabetic || properties.numericType != nil
            || [.nonspacingMark, .spacingMark, .enclosingMark].contains(properties.generalCategory)
    }

    private static func isDigit(_ scalar: Unicode.Scalar) -> Bool { scalar.properties.numericType != nil }
}
