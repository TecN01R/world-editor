import Foundation

/// A page's history (docs/design.md, Pages and a page): every substantial edit to it, newest last,
/// with who made it and what it changed (Kevin, 2026-11-30: "I think it's useful if we have a
/// history of every substantial edit with the timeline and the author of the edit"). His own
/// edits are one entry each time he finishes editing; the companion's, one each time it puts his
/// words in. What changed is kept in words, as it read then, so the history reads the same
/// whatever the page or its kinds become later.
public struct PageHistory: Codable, Equatable, Sendable {
    public var page: UUID
    public var edits: [Edit]

    public init(page: UUID, edits: [Edit] = []) {
        self.page = page
        self.edits = edits
    }

    /// The most edits a page keeps: the oldest go.
    public static let longest = 500

    /// One edit to the page.
    public struct Edit: Codable, Equatable, Hashable, Identifiable, Sendable {
        public var id: UUID
        public var date: Date
        public var author: Author
        public var changes: [Change]

        public init(id: UUID = UUID(), date: Date, author: Author, changes: [Change]) {
            self.id = id
            self.date = date
            self.author = author
            self.changes = changes
        }
    }

    /// Who made an edit.
    public enum Author: Codable, Equatable, Hashable, Sendable {
        /// He did, by hand.
        case you
        /// The companion did, putting his words from `turn` of `conversation` into the page.
        case companion(conversation: UUID, turn: UUID)
    }

    /// One thing an edit changed, in words.
    public enum Change: Codable, Equatable, Hashable, Sendable {
        case renamed(from: String, to: String)
        /// A fact: its name, and its value before and after (nil: none).
        case fact(String, from: String?, to: String?)
        case added(String)
        case removed(String)
        case rewrote(from: String, to: String)
    }

    /// Keeps `edit`, unless it changed nothing.
    public mutating func append(_ edit: Edit) {
        guard !edit.changes.isEmpty else { return }
        edits.append(edit)
        if edits.count > Self.longest { edits.removeFirst(edits.count - Self.longest) }
    }

    /// The companion's edits, by the message they came from, to tell which are kept here already.
    public var turns: Set<UUID> {
        Set(edits.compactMap { edit in
            if case .companion(_, let turn) = edit.author { turn } else { nil }
        })
    }

    // MARK: What changed

    /// What changed from `before` to `after`, in words: its title, its facts (named by
    /// `fieldName`, valued by `valueText`), and its writing, paragraph by paragraph.
    public static func changes(from before: Document, to after: Document,
                               fieldName: (UUID) -> String?, valueText: (FieldValue) -> String) -> [Change] {
        var changes: [Change] = []
        let was = before.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let now = after.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if was != now { changes.append(.renamed(from: was, to: now)) }
        for field in Set(before.values.keys).union(after.values.keys).sorted(by: { $0.uuidString < $1.uuidString }) {
            let old = before.values[field], new = after.values[field]
            guard old != new, let name = fieldName(field) else { continue }
            changes.append(.fact(name, from: old.map(valueText), to: new.map(valueText)))
        }
        changes += writing(from: before.paragraphs.map(\.text), to: after.paragraphs.map(\.text))
        return changes
    }

    /// The paragraphs added, removed and rewritten: those that are the same in both are matched
    /// up (their longest common run), and what lies between two matches is paired off in order,
    /// a pair a rewrite, the rest added or removed.
    static func writing(from before: [String], to after: [String]) -> [Change] {
        let a = before.map(trimmed).filter { !$0.isEmpty }, b = after.map(trimmed).filter { !$0.isEmpty }
        // The longest common run, by the usual table.
        var table = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in stride(from: a.count - 1, through: 0, by: -1) {
            for j in stride(from: b.count - 1, through: 0, by: -1) {
                table[i][j] = a[i] == b[j] ? table[i + 1][j + 1] + 1 : max(table[i + 1][j], table[i][j + 1])
            }
        }
        var changes: [Change] = [], gone: [String] = [], new: [String] = []
        func settle() {
            for k in 0..<max(gone.count, new.count) {
                switch (k < gone.count ? gone[k] : nil, k < new.count ? new[k] : nil) {
                case let (old?, now?): changes.append(.rewrote(from: old, to: now))
                case let (old?, nil): changes.append(.removed(old))
                case let (nil, now?): changes.append(.added(now))
                case (nil, nil): break
                }
            }
            gone = []
            new = []
        }
        var i = 0, j = 0
        while i < a.count || j < b.count {
            if i < a.count, j < b.count, a[i] == b[j] {
                settle()
                i += 1
                j += 1
            } else if j < b.count, i == a.count || table[i][j + 1] >= table[i + 1][j] {
                new.append(b[j])
                j += 1
            } else {
                gone.append(a[i])
                i += 1
            }
        }
        settle()
        return changes
    }

    private static func trimmed(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The least change to his writing that makes an edit of his worth keeping: a typo put right
    /// is not a page's history.
    public static let leastWritingChange = 12

    /// Whether `changes` are worth an entry: a new title or fact always; writing only past
    /// `leastWritingChange` characters.
    public static func isSubstantial(_ changes: [Change]) -> Bool {
        var characters = 0
        for change in changes {
            switch change {
            case .renamed, .fact: return true
            case .added(let s), .removed(let s): characters += s.count
            case .rewrote(let from, let to): characters += distance(from, to)
            }
        }
        return characters >= leastWritingChange
    }

    /// How many characters differ between two versions of a paragraph: their lengths less what
    /// they share at the start and at the end.
    static func distance(_ a: String, _ b: String) -> Int {
        let x = Array(a), y = Array(b)
        var start = 0
        while start < min(x.count, y.count), x[start] == y[start] { start += 1 }
        var end = 0
        while end < min(x.count, y.count) - start, x[x.count - 1 - end] == y[y.count - 1 - end] { end += 1 }
        return max(x.count, y.count) - start - end
    }
}

/// Each page's history as a JSON file, beside a world's pages, by `UnreadableFile`'s rule.
public final class HistoryStore: @unchecked Sendable {
    public let directory: URL
    private let checks = FileChecks()

    public init(directory: URL) throws {
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private func file(_ page: UUID) -> SavedFile<PageHistory> {
        SavedFile(url: directory.appendingPathComponent("\(page.uuidString).json"), checks: checks)
    }

    /// The page's history; an empty one when nothing's been kept.
    public func load(_ page: UUID) throws -> PageHistory {
        try file(page).read() ?? PageHistory(page: page)
    }

    /// Keeps `edit` on its page's history.
    public func append(_ edit: PageHistory.Edit, to page: UUID) throws {
        var history = try load(page)
        history.append(edit)
        try file(page).write(history)
    }

    public func delete(_ page: UUID) {
        try? file(page).delete()
    }
}
