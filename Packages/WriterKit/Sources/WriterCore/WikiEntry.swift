import Foundation

/// A page read as a wiki entry (Kevin, 2026-11-27: "I do love reading a good wiki"; not keeping
/// one: "I want to feel like my world is growing itself and I'm uncovering it"): its writing with
/// the names of the world's other pages linked, as a wiki links them, and where else the world
/// mentions it, quoting the sentence that does, in the author's own words.
public enum WikiEntry {
    /// A stretch of writing: plain, or naming one of the world's pages.
    public struct Piece: Equatable, Sendable {
        public var text: String
        public var page: UUID?
    }

    /// Where another page mentions this one, and the sentence that does (nil: a field holds it).
    public struct Mention: Equatable, Sendable {
        public var page: UUID
        public var quote: String?
    }

    /// `text` in pieces, each naming one of `pages` (other than `except`) or not: whole words,
    /// ignoring case and accents, the longest name first ("The Salt Road" before "Salt"), each
    /// page linked once per text, as a wiki links a name the first time. Names under three
    /// letters are left alone, as too likely to be other words. Where a page's whole name isn't
    /// there, a part of it that only it has stands for it, written with its capital ("Wren" for
    /// Wren Hollis, "Tamsin" for Old Tamsin: Kevin, 2026-11-30, "Shouldn't Wren be linked
    /// too?"), never a little word or a title ("The", "Old", "Master").
    public static func pieces(of text: String, linking pages: [Document], except: UUID) -> [Piece] {
        let pages = pages.filter { $0.id != except && $0.deleted == nil }
        let names = pages.map { (name: $0.heading.trimmingCharacters(in: .whitespaces), id: $0.id) }
            .sorted { $0.name.count > $1.name.count }
        // Each page's first place in the text that a longer name hasn't taken.
        var found: [(range: Range<String.Index>, id: UUID)] = []
        func free(_ ranges: [Range<String.Index>]) -> Range<String.Index>? {
            ranges.first { range in !found.contains { $0.range.overlaps(range) } }
        }
        for (name, id) in names {
            if let range = free(ranges(naming: name, in: text)) { found.append((range, id)) }
        }
        // Then the parts of names, for the pages not named whole.
        for (part, id) in parts(of: pages) where !found.contains(where: { $0.id == id }) {
            let written = ranges(naming: part, in: text).filter { text[$0].first?.isUppercase == true }
            if let range = free(written) { found.append((range, id)) }
        }
        found.sort { $0.range.lowerBound < $1.range.lowerBound }
        var pieces: [Piece] = []
        var at = text.startIndex
        for (range, id) in found {
            if at < range.lowerBound { pieces.append(Piece(text: String(text[at..<range.lowerBound]))) }
            pieces.append(Piece(text: String(text[range]), page: id))
            at = range.upperBound
        }
        if at < text.endIndex { pieces.append(Piece(text: String(text[at...]))) }
        return pieces
    }

    /// The parts of pages' names that stand for them alone: a word of a name of two words or
    /// more, three letters or longer, with its capital, not a little word or a title, and in no
    /// other page's name. A page with no title has none: it's known by its first line, a
    /// sentence, whose words aren't names ("What" was linked in a reply, for a page beginning
    /// "What if the bell…": CI's render, 2026-12-01).
    static func parts(of pages: [Document]) -> [(part: String, id: UUID)] {
        var owners: [String: Set<UUID>] = [:], spelled: [String: String] = [:]
        for page in pages where !page.trimmedTitle.isEmpty {
            let words = page.heading.split { !$0.isLetter && $0 != "'" && $0 != "\u{2019}" }.map(String.init)
            guard words.count > 1 else { continue }
            for word in words where word.count >= 3 && word.first?.isUppercase == true {
                let key = word.lowercased()
                guard !notNames.contains(key) else { continue }
                owners[key, default: []].insert(page.id)
                spelled[key] = word
            }
        }
        return owners.compactMap { key, ids in
            ids.count == 1 ? (spelled[key]!, ids.first!) : nil
        }
        .sorted { $0.part.count > $1.part.count }
    }

    /// Words in names that never stand for a page alone: little words, titles, kinships.
    static let notNames: Set<String> = [
        "the", "and", "for", "from", "with", "old", "young", "little", "big", "great", "elder",
        "lady", "lord", "sir", "dame", "master", "mistress", "mister", "miss", "saint", "king", "queen",
        "prince", "princess", "captain", "doctor", "father", "mother", "brother", "sister", "uncle",
        "aunt", "grandmother", "grandfather", "chapter", "part", "book", "notes", "untitled",
    ]

    /// The other pages that mention `page` (an `@` link, its name in their writing, or a field
    /// holding it), in `pages`' order, each with the first sentence that names or links it.
    public static func mentions(of page: Document, in pages: [Document], schema: Schema) -> [Mention] {
        let name = page.heading
        return pages.compactMap { other in
            guard other.id != page.id, other.deleted == nil else { return nil }
            for paragraph in other.paragraphs {
                let text = paragraph.text
                let linkedAt = paragraph.links.first { $0.page == page.id }
                    .map { String.Index(utf16Offset: min($0.location, text.utf16.count), in: text) }
                if let at = linkedAt ?? ranges(naming: name, in: text).first?.lowerBound {
                    return Mention(page: other.id, quote: sentence(around: at, in: text))
                }
            }
            let holds = schema.fields(of: schema.type(other.type)).contains { other.values[$0.id] == .page(page.id) }
            return holds ? Mention(page: other.id, quote: nil) : nil
        }
    }

    /// Where `text` names `name` as whole words, ignoring case and accents: "Mira" in "Mira's
    /// road", not in "Miradel". Names under three letters are never found, as too likely to be
    /// other words.
    static func ranges(naming name: String, in text: String) -> [Range<String.Index>] {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard name.count >= 3 else { return [] }
        func inWord(_ c: Character) -> Bool { c.isLetter || c.isNumber }
        var ranges: [Range<String.Index>] = []
        var from = text.startIndex
        while let range = text.range(of: name, options: [.caseInsensitive, .diacriticInsensitive], range: from..<text.endIndex) {
            let before = range.lowerBound > text.startIndex ? text[text.index(before: range.lowerBound)] : " "
            let after = range.upperBound < text.endIndex ? text[range.upperBound] : " "
            if !inWord(before) && !inWord(after) { ranges.append(range) }
            from = range.upperBound
        }
        return ranges
    }

    /// The sentence of `text` that `index` is in: from after the last ".", "!" or "?" before it
    /// (followed by white space, or ending the text) to the next one, trimmed.
    static func sentence(around index: String.Index, in text: String) -> String {
        func ends(_ i: String.Index) -> Bool {
            ".!?".contains(text[i]) && (text.index(after: i) == text.endIndex || text[text.index(after: i)].isWhitespace)
        }
        let start = text[..<index].indices.last(where: ends).map { text.index(after: $0) } ?? text.startIndex
        let end = text[index...].indices.first(where: ends).map { text.index(after: $0) } ?? text.endIndex
        return text[start..<end].trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
