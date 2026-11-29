import Foundation

/// What the box finds as the author types (docs/design.md, The box): the pages whose names
/// begin with what he's typing, or have a word that does. He gets about by typing a few
/// letters, not by browsing, so a fragment is enough: "cas", "old t", or the last word of a
/// sentence he's in the middle of.
public enum Finding {
    /// The fewest letters that find anything: one letter matches half the world.
    public static let fewestLetters = 2
    /// The fewest letters of a sentence's last word that find anything: he is writing, not
    /// looking, so names come up only once a word is well begun.
    public static let fewestLettersWriting = 3
    /// Words too common to find a page by: "the" would find every page with "the" in its name,
    /// each time he writes it.
    static let little: Set<String> = ["a", "an", "and", "as", "at", "by", "for", "from", "in", "is", "it", "of", "on", "or",
                                      "the", "to", "with"]

    /// The pages `typed` finds among `pages`, best first, `limit` at most. The whole of what
    /// he typed is tried as the start of a name or of a word in one; then, if he's writing a
    /// sentence, its last word (three letters or more, and not a little word such as "the").
    /// Inside a name only a name finds it (a word written with a capital), and never a little
    /// word: "the" finds "The Lighthouse" by its start, not "Map of the Coast". Case and accents don't count. Among equals, the page
    /// most lately changed comes first. Deleted and untitled pages are never found.
    public static func pages(for typed: String, in pages: [Document], limit: Int = 4) -> [Document] {
        let whole = folded(typed.trimmingCharacters(in: .whitespacesAndNewlines))
        guard whole.count >= fewestLetters else { return [] }
        // A sentence's last word, unless what he typed ends in a space: that word is finished.
        let lastWord = typed.last?.isWhitespace == false
            ? folded(String(typed.split(whereSeparator: isBetweenWords).last ?? ""))
            : ""
        let triesLastWord = lastWord.count >= fewestLettersWriting && lastWord != whole && !little.contains(lastWord)
        var found: [(page: Document, rank: Int)] = []
        for page in pages where page.deleted == nil {
            let title = page.trimmedTitle
            guard !title.isEmpty else { continue }
            if let rank = Self.rank(of: whole, in: title) {
                found.append((page, rank))
            } else if triesLastWord, let rank = Self.rank(of: lastWord, in: title) {
                found.append((page, 2 + rank))   // after anything the whole of it found
            }
        }
        return found.sorted { ($0.rank, $1.page.modified) < ($1.rank, $0.page.modified) }.prefix(limit).map(\.page)
    }

    /// Whether `typed` is only a search for `page`: the start of its name or of a word in it,
    /// and nothing more, so choosing the page clears it. A sentence that found the page by its
    /// last word is something he's writing, and is left alone.
    public static func isOnlySearch(_ typed: String, for page: Document) -> Bool {
        let whole = folded(typed.trimmingCharacters(in: .whitespacesAndNewlines))
        guard whole.count >= fewestLetters else { return false }
        return rank(of: whole, in: page.trimmedTitle) != nil
    }

    /// How well `start` finds the page named `title`: 0 as the start of the name, 1 as the
    /// start of a name within it (a word he wrote with a capital: "Tamsin" in "Old Tamsin",
    /// "Guild" in "The Clockmakers' Guild"), nil not at all. An ordinary word inside a long
    /// title finds nothing ("made" in a chapter's title was offered for "ma"; review, 2026-11-28).
    private static func rank(of start: String, in title: String) -> Int? {
        if folded(title).hasPrefix(start) { return 0 }
        let names = title.split(separator: " ").filter { $0.first?.isUppercase == true }.map { folded(String($0)) }
        if names.contains(where: { $0.hasPrefix(start) && !little.contains($0) }) { return 1 }
        return nil
    }

    /// What ends a word: anything but a letter, a digit or an apostrophe.
    private static func isBetweenWords(_ character: Character) -> Bool {
        !character.isLetter && !character.isNumber && character != "'" && character != "\u{2019}"
    }

    private static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
