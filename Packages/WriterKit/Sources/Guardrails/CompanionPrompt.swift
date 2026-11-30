import Foundation
import WriterCore

/// What the companion's model is told before it replies: who it is, a few
/// example exchanges, what the app shows it of the author's world, and the
/// conversation so far. The companion is a friend the author talks to about
/// what they're writing, which may be an invented world, a story, notes or
/// real life: the prompt doesn't assume. What belongs in it comes from the
/// author (docs/ai-charter.md).
///
/// Its replies aren't checked or filtered afterwards (Kevin's ruling,
/// 2026-11-23): how it behaves comes from this text alone (docs/companion.md
/// says why the text is shaped as it is). Model-agnostic: each model puts the prompt into
/// its own chat format.
///
/// Since 2026-11-25 the app sends `plain`: the model stock (Kevin: "only run models stock from
/// now on"), given only the conversation, which page is open and the writer's own instructions
/// (none at first), with its tools declared. (The full prompt before it, its instructions,
/// examples and background, went in the rebuild of 2026-11-30; git history keeps it.)
public struct CompanionPrompt: Equatable, Sendable {
    public enum Speaker: Sendable { case author, companion }

    public struct Turn: Equatable, Sendable {
        public var speaker: Speaker
        public var text: String
        /// The pictures the author attached to this turn, as files, for a model that sees them.
        public var pictures: [URL]

        public init(speaker: Speaker, text: String, pictures: [URL] = []) {
            self.speaker = speaker
            self.text = text
            self.pictures = pictures
        }
    }

    /// A page as the companion is shown it: the open one, or another in the world.
    public struct Page: Sendable {
        public var name: String
        public var type: String?
        /// "Name: value" lines.
        public var fields: String
        public var writing: String

        public init(name: String, type: String? = nil, fields: String = "", writing: String) {
            self.name = name
            self.type = type
            self.fields = fields
            self.writing = writing
        }

        /// `document` as the companion is shown it: its title, its type and filled fields
        /// from `schema` (a field naming a page shows that page's name, `pageName`), and its writing.
        public init(_ document: Document, schema: Schema, pageName: (UUID) -> String?) {
            let type = schema.type(document.type)
            self.init(name: document.title.trimmingCharacters(in: .whitespaces), type: type?.name,
                      fields: document.fieldText(schema.fields(of: type), pageName: pageName),
                      writing: document.paragraphs.map(\.text).joined(separator: "\n")
                          .trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// The system turn: which page or world is open, and the writer's own instructions.
    public var system: String
    /// The conversation: the author opening the page (or saying their first
    /// words, where the companion waits for them), then who said what, in
    /// order. It ends with the author's turn, which the model replies to.
    public var turns: [Turn]

    /// The author's first turn: the companion speaks first when a page opens,
    /// and a chat model's conversation has to begin with the other side.
    public static let opened = "(I've just opened this page.)"

    /// The model on its own (Kevin's trial, 2026-11-24: "remove all your rules and context and
    /// prompts so I can see how this actually works as a model"): none of the full prompt's
    /// instructions or examples, only the conversation, and since 2026-11-25 one line on
    /// which page is open (`page`), or, about the whole world, which world (`world`) and since
    /// 2026-11-29 the page open beside the conversation, if any; then the writer's standing `instructions`, if they have any (`Instructions`; none at first).
    /// Since 2026-11-26 the open page itself, as it is now (Kevin: "obviously the companion should
    /// get the open page's text"), goes with the writer's latest message, as a document they
    /// attached does (`shown`): the turns before it stay as the model last read them, so a page
    /// changed between messages costs reading only the page and the last exchange again, not
    /// the whole conversation.
    /// The whole conversation, unless `maxTurns` or `maxTurnCharacters` (in all) say less: only
    /// when it outgrows the model's context (Kevin, 2026-11-25: "you WILL lift the limits").
    /// The opening line stays only before its first reply, which has to answer something.
    /// `pictures`: the folder the conversation's pictures are in (`ConversationStore.pictures`).
    public static func plain(_ conversation: Conversation, page: Page? = nil, world: String? = nil, instructions: String? = nil,
                             pictures: URL? = nil, maxTurns: Int = .max, maxTurnCharacters: Int = .max) -> CompanionPrompt {
        var turns = recent(conversation, pictures: pictures, maxTurns: maxTurns, maxTurnCharacters: maxTurnCharacters)
        if turns.isEmpty { turns = [Turn(speaker: .author, text: opened)] }
        if let page, let last = turns.lastIndex(where: { $0.speaker == .author }) {
            turns[last].text += "\n\n" + shown(page, maxCharacters: min(pageCharacters, maxTurnCharacters / 2))
        }
        let pageName = page.map { $0.name.isEmpty ? "an untitled page" : "their page \u{201C}\(oneLine($0.name, maxCharacters: 80))\u{201D}" }
        let worldName = world.map { "their world \u{201C}\(oneLine($0, maxCharacters: 80))\u{201D}" }
        let open: String? = switch (pageName, worldName) {
        case let (page?, world?): "The writer is talking about \(world) as a whole, with \(page) open beside the conversation."
        case let (page?, nil): "The writer has \(page) open."
        case let (nil, world?): "The writer is talking about \(world) as a whole."
        case (nil, nil): nil
        }
        let system = [open, Instructions.shown(instructions)].compactMap { $0 }.joined(separator: "\n\n")
        return CompanionPrompt(system: system, turns: turns)
    }

    /// Up to this long, the open page goes to the model whole (about 3,000 tokens).
    static let pageCharacters = 12000

    /// The open page as `plain` shows it: its title and type, its filled fields and its
    /// writing; past `maxCharacters`, how the writing opens and its latest part, where they're working.
    static func shown(_ page: Page, maxCharacters: Int) -> String {
        let name = page.name.isEmpty ? "untitled" : "\u{201C}\(oneLine(page.name, maxCharacters: 80))\u{201D}"
        var parts = ["[The open page, as it is now: \(name)" + (page.type.map { " (\($0))" } ?? "") + "]"]
        if !page.fields.isEmpty { parts.append(Reasoned.gemmaPlain(page.fields)) }
        let writing = Reasoned.gemmaPlain(page.writing)
        if let excerpt = excerpt(writing, maxCharacters: max(0, maxCharacters - page.fields.count)) {
            parts.append("(It's long: this is how it opens and, after [\u{2026}], its latest part.)\n" + excerpt)
        } else if !writing.isEmpty {
            parts.append(writing)
        } else if page.fields.isEmpty {
            parts.append("Nothing is on it yet.")
        }
        return parts.joined(separator: "\n\n")
    }

    private init(system: String, turns: [Turn]) {
        self.system = system
        self.turns = turns
    }

    /// The newest exchanges that fit; the last one always, cut down if it alone is too long.
    private static func recent(_ conversation: Conversation, pictures folder: URL? = nil, maxTurns: Int,
                               maxTurnCharacters: Int) -> [Turn] {
        var recent: [Conversation.Turn] = [], length = 0
        // The author's turn as the model reads it: their words and what they attached.
        func said(_ turn: Conversation.Turn) -> String? { turn.answer.map { Documents.turn($0, turn.attached ?? []) } }
        for turn in conversation.turns.suffix(maxTurns).reversed() {
            length += turn.question.count + (said(turn)?.count ?? 0)
            guard recent.isEmpty || length <= maxTurnCharacters else { break }
            recent.insert(turn, at: 0)
        }
        // Words that read as the model's control tokens stay words (`Reasoned.gemmaPlain`).
        func fitted(_ text: String) -> String { Reasoned.gemmaPlain(excerpt(text, maxCharacters: maxTurnCharacters) ?? text) }
        // The pictures they attached, as files; none for a model that can't see them (no `folder`).
        func pictures(_ turn: Conversation.Turn) -> [URL] {
            guard let folder else { return [] }
            return (turn.attached ?? []).compactMap(\.picture).map { folder.appendingPathComponent($0) }
        }
        return recent.flatMap { turn in
            (turn.question.isEmpty ? [] : [Turn(speaker: .companion, text: fitted(turn.question))])   // the author began
                + (said(turn).map { [Turn(speaker: .author, text: fitted($0), pictures: pictures(turn))] } ?? [])
        }
    }

    /// The conversation as one message, for models that take a single prompt.
    public var flattened: String {
        guard turns.count > 1 else { return turns.first?.text ?? "" }
        return "The conversation so far:\n" + turns.map {
            ($0.speaker == .author ? "Writer: " : "You: ") + $0.text
        }.joined(separator: "\n") + "\n\nReply to the writer's last message."
    }

    /// "Character" as a common noun, "character"; "NPC" stays as written.
    static func lowercasedWord(_ word: String) -> String {
        guard let first = word.first, word.dropFirst().first?.isLowercase ?? true else { return word }
        return first.lowercased() + word.dropFirst()
    }

    /// "an" before a word that starts with a vowel, otherwise "a".
    static func article(_ word: String) -> String {
        (word.first.map { "aeiouAEIOU".contains($0) } ?? false) ? "an" : "a"
    }

    /// A text longer than `maxCharacters` as how it opens (a quarter of the
    /// room, 1000 characters at most) and its latest part, each cut at a word,
    /// with `[…]` between; nil if it fits whole.
    static func excerpt(_ text: String, maxCharacters: Int) -> String? {
        guard text.count > maxCharacters else { return nil }
        let opening = min(1000, maxCharacters / 4)
        var head = text.prefix(opening), tail = text.suffix(maxCharacters - opening)
        if let space = head.lastIndex(where: \.isWhitespace) { head = head[..<space] }
        if let space = tail.firstIndex(where: \.isWhitespace) { tail = tail[space...] }
        return [head, "[\u{2026}]", tail].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.joined(separator: "\n")
    }

    /// A page as a line of a list: "- Name (Type)", "Untitled" when it has no name.
    static func listed(_ name: String, type: String?) -> String {
        "- " + (name.isEmpty ? "Untitled" : name) + (type.map { " (\($0))" } ?? "")
    }

    /// `text` on one line, cut to `maxCharacters` with an ellipsis.
    static func oneLine(_ text: String, maxCharacters: Int = .max) -> String {
        let line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return line.count > maxCharacters ? line.prefix(maxCharacters) + "\u{2026}" : line
    }

    /// The words that say what a text is about: not short or everyday ones.
    static func keywords(_ text: String) -> Set<String> {
        let words = text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
            .split { !$0.isLetter && $0 != "'" }
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "'")) }
            .map { $0.hasSuffix("'s") ? String($0.dropLast(2)) : $0 }
        return Set(words.filter { $0.count > 3 && !everyday.contains($0) })
    }

    /// Words too common to say what a page is about.
    private static let everyday: Set<String> = [
        "about", "actually", "afraid", "after", "again", "against", "agree", "agreed", "alone", "already", "also",
        "although", "always", "angry", "answer", "anyone", "anything", "appear", "appears", "aren't", "around",
        "ashamed", "assume", "assuming", "assumption", "became", "because", "become", "becomes", "been", "before",
        "began", "begin", "beginning", "begun", "being", "belief", "beliefs", "believe", "believes", "between",
        "both", "brainstorm", "brainstorming", "bring", "brought", "came", "can't", "care", "cared", "cares", "case",
        "certain", "change", "changed", "changes", "chapter", "character", "characters", "choice", "choices",
        "choose", "chooses", "chose", "clear", "clearer", "come", "comes", "compared", "conflict", "conflicts",
        "connect", "connects", "consistent", "contradict", "contradiction", "contradicts", "cost", "costs", "could",
        "couldn't", "days", "decide", "decided", "decides", "describe", "described", "detail", "details", "didn't",
        "different", "direction", "directions", "does", "doesn't", "don't", "down", "draft", "draw", "drawn", "draws",
        "drew", "drive", "drives", "drove", "each", "earlier", "either", "else", "elsewhere", "ending", "ends",
        "enough", "established", "even", "ever", "every", "everyone", "everything", "evidence", "expect", "expected",
        "expects", "explicit", "explore", "exploring", "express", "fast", "faster", "fear", "fears", "feel",
        "feeling", "feelings", "feels", "felt", "find", "first", "fits", "follow", "follows", "found", "four", "from",
        "gaps", "gets", "give", "gives", "goal", "goes", "grew", "group", "grow", "happen", "happened", "happens",
        "happy", "hasn't", "hate", "hates", "have", "haven't", "he's", "help", "helped", "helps", "here", "herself",
        "himself", "hold", "holds", "hope", "hoped", "hopes", "how's", "however", "idea", "ideas", "implied",
        "implies", "important", "inconsistent", "instead", "intent", "intention", "into", "isn't", "it's", "itself",
        "join", "joined", "just", "keep", "keeps", "kept", "kind", "knew", "know", "known", "knows", "last", "later",
        "lead", "leads", "learn", "learned", "learning", "least", "leave", "leaves", "left", "less", "life", "like",
        "line", "list", "listed", "lives", "living", "long", "lose", "lost", "love", "loved", "loves", "made", "make",
        "makes", "many", "matter", "matters", "mean", "meaning", "means", "meant", "meet", "meets", "mention",
        "mentioned", "mentions", "middle", "missing", "moment", "more", "most", "motive", "move", "moved", "moves",
        "much", "need", "needed", "needs", "neither", "never", "next", "nobody", "note", "notes", "nothing", "notice",
        "noticed", "only", "open", "option", "options", "order", "other", "otherwise", "over", "pacing", "page",
        "paragraph", "paragraphs", "part", "parts", "passage", "past", "people", "person", "perspective", "place",
        "point", "possibilities", "possible", "previous", "previously", "proud", "pull", "pulls", "purpose",
        "question", "questions", "rather", "reader", "readers", "real", "really", "reason", "reasons", "relate",
        "relates", "relationship", "repeat", "repeated", "repeats", "repetition", "resolved", "reveal", "reveals",
        "right", "risk", "said", "same", "says", "scene", "section", "sections", "seek", "seeks", "seem", "seems",
        "sees", "sense", "sentence", "sequence", "several", "she's", "should", "shouldn't", "show", "shows", "side",
        "sides", "since", "sits", "slow", "slower", "some", "someone", "someone's", "something", "sort", "sought",
        "specific", "stake", "stakes", "start", "starts", "stated", "stay", "stayed", "stays", "step", "steps",
        "still", "story", "strongest", "structure", "such", "summarise", "summarize", "summary", "sure", "surprise",
        "surprised", "take", "takes", "talk", "taught", "teach", "tell", "tells", "tension", "than", "that", "that's",
        "their", "them", "theme", "themes", "themselves", "then", "there", "there's", "these", "they", "thing",
        "things", "think", "thinks", "this", "those", "thought", "thread", "threads", "three", "through", "time",
        "times", "together", "tone", "took", "tried", "true", "trust", "trusted", "trusts", "turn", "turns",
        "unclear", "under", "unexpected", "unless", "unresolved", "unsaid", "unsure", "until", "vague", "versus",
        "very", "voice", "want", "wanted", "wants", "wasn't", "ways", "weakest", "were", "weren't", "what", "what's",
        "when", "where", "whether", "which", "while", "whom", "whose", "why's", "will", "with", "withheld", "within",
        "without", "won't", "word", "words", "work", "works", "world", "worries", "worry", "would", "wouldn't",
        "write", "writing", "written", "wrong", "wrote", "year", "years", "you're", "you've", "your", "yours",
        "yourself",
    ]
}
