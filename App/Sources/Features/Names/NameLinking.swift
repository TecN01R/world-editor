import UIKit
import WriterCore

/// His pages' names in what he's typing, the same wherever he writes, the message field and a
/// page in Edit alike (Kevin, 2026-11-30: "don't require @ anymore in the pages you can keep the
/// function but it should work the same way there"): each name in the accent, as the link it is
/// where it's read and once sent, a newly named one blooming (`Bloom`), and given its page's
/// capitals once he has typed past it. Only how the text is shown changes, and the capitals;
/// nothing else of his is touched, and `@` links stay as they are.
@MainActor final class NameLinking {
    /// The pages whose names it finds, and the one it doesn't (the page being written, a page's
    /// own conversation).
    var pages: [WriterCore.Document] = []
    var except = UUID()
    /// A name being given its capitals: the edit that makes isn't his.
    private(set) var isCapitalising = false
    /// The pages named in the text as it last was, so a newly named one blooms.
    private var named: Set<UUID> = []
    /// The names blooming now, by page.
    private var blooms: [UUID: Bloom] = [:]

    /// Where each page is named in `text`, by its pieces (`WikiEntry.pieces`).
    private func found(in text: String) -> [(page: WriterCore.Document, range: NSRange, typed: String)] {
        var found: [(WriterCore.Document, NSRange, String)] = []
        var at = 0
        for piece in WikiEntry.pieces(of: text, linking: pages, except: except) {
            let range = NSRange(location: at, length: (piece.text as NSString).length)
            at = NSMaxRange(range)
            if let page = piece.page.flatMap({ id in pages.first { $0.id == id } }) { found.append((page, range, piece.text)) }
        }
        return found
    }

    /// Gives a name he has finished typing the page's own capitals ("old tamsin": "Old Tamsin";
    /// Kevin, 2026-11-30: "Should this not autocorrect to proper capitalization?"), as iOS's
    /// autocorrect does a word: once something follows it, through the text view's own editing,
    /// so Undo takes it back. Only its capitals: the letters are his.
    func capitalise(_ view: UITextView) {
        guard view.markedTextRange == nil else { return }
        let text = view.text ?? ""
        let length = (text as NSString).length
        for (page, range, typed) in found(in: text) where NSMaxRange(range) < length {   // finished: something follows it
            guard let proper = Self.capitals(of: typed, in: page.heading), proper != typed,
                  let start = view.position(from: view.beginningOfDocument, offset: range.location),
                  let end = view.position(from: start, offset: range.length),
                  let words = view.textRange(from: start, to: end) else { continue }
            let selected = view.selectedRange
            isCapitalising = true
            view.replace(words, withText: proper)
            isCapitalising = false
            view.selectedRange = selected   // the same length: the caret where it was
        }
    }

    /// Colours the names in `view`'s text, the rest in `ink`, and blooms any newly named.
    func colour(_ view: UITextView, ink: UIColor, blooming: Bool) {
        guard view.markedTextRange == nil else { return }   // not while a word is still being put together
        var now: [UUID: NSRange] = [:]
        for (page, range, _) in found(in: view.text ?? "") where now[page.id] == nil { now[page.id] = range }
        // A bloom runs on while he types on, and stops only when its name changes: a letter of it
        // deleted, no longer a page's name, or moved by what's typed before it.
        for (page, bloom) in blooms where now[page] != bloom.range {
            bloom.stop()
            blooms[page] = nil
        }
        let storage = view.textStorage
        let selected = view.selectedRange
        storage.beginEditing()
        storage.addAttribute(.foregroundColor, value: ink, range: NSRange(location: 0, length: storage.length))
        for range in now.values { storage.addAttribute(.foregroundColor, value: view.tintColor as Any, range: range) }
        for bloom in blooms.values { storage.addAttribute(.foregroundColor, value: UIColor.clear, range: bloom.range) }
        storage.endEditing()
        if view.selectedRange != selected { view.selectedRange = selected }
        if blooming {
            for (page, range) in now where !named.contains(page) {
                let bloom = Bloom.start(in: view, range: range, color: view.tintColor) { [weak self, weak view] in
                    guard let self, let view else { return }
                    self.blooms[page] = nil
                    self.colour(view, ink: ink, blooming: false)   // the name shows again, in the accent
                }
                guard let bloom else { continue }
                blooms[page] = bloom
                storage.addAttribute(.foregroundColor, value: UIColor.clear, range: range)   // under its letters' copies
            }
        }
        named = Set(now.keys)
    }

    /// `text` with every page's name in it given the page's capitals: what's sent.
    static func capitalised(_ text: String, pages: [WriterCore.Document], except: UUID) -> String {
        let linking = NameLinking()
        linking.pages = pages
        linking.except = except
        return linking.capitalised(text)
    }

    private func capitalised(_ text: String) -> String {
        let ns = text as NSString
        var result = "", location = 0
        for (page, range, typed) in found(in: text) {
            result += ns.substring(with: NSRange(location: location, length: range.location - location))
            result += Self.capitals(of: typed, in: page.heading) ?? typed
            location = NSMaxRange(range)
        }
        return result + ns.substring(from: location)
    }

    /// `typed` as `name` writes it: the whole name, or the word of it typed; nil if neither.
    static func capitals(of typed: String, in name: String) -> String? {
        let key = typed.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        func same(_ s: some StringProtocol) -> Bool {
            s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) == key
        }
        let whole = name.trimmingCharacters(in: .whitespaces)
        if same(whole) { return whole }
        return words(of: name).first(where: same).map(String.init)
    }

    /// The words of a name: its runs of letters, an apostrophe within them kept.
    private static func words(of name: String) -> [Substring] {
        name.split(whereSeparator: { !$0.isLetter && $0 != "'" && $0 != "\u{2019}" })
    }

    /// His pages' names, taught to iOS's spelling dictionary, so its own autocorrect and spell
    /// check know them: a name misspelled is corrected to it, and never underlined (Kevin,
    /// 2026-11-30: "Spelling if misspelled?"). Each word once a launch.
    private static var learnt: Set<String> = []
    static func learn(_ pages: [WriterCore.Document]) {
        for page in pages {
            for word in words(of: page.heading).map(String.init)
            where word.count >= 3 && word.first?.isUppercase == true && !learnt.contains(word) {
                learnt.insert(word)
                if !UITextChecker.hasLearnedWord(word) { UITextChecker.learnWord(word) }
            }
        }
    }
}
