import Foundation

/// The companion's `add_to_pages` tool (Kevin, 2026-12-03: "it needs tools for creating its own
/// based on our conversations...that's like, the whole point of this app"): what the writer has
/// said in the conversation that isn't in their pages yet (`Filer.unread`), read into them as
/// filing reads it (`Filer`: their words only, each thing with its Undo), when the companion
/// calls it while replying, unasked. What went in is its answer, so the companion says only what
/// happened (with no such tool it told him "I have created the following pages" when nothing had
/// been, 2026-12-02). A message it doesn't call it for is read after the reply all the same: he
/// never has to ask.
///
/// It read only the last message at first: asked "I approve all" and "Yes" after his Androids,
/// it had nothing to read, and the companion claimed the pages anyway (Kevin, 2026-12-03: "Fail").
public enum PagesTool {
    public static let toolName = "add_to_pages"
    public static let toolDescription = "Puts what the writer has told you about their world in this conversation "
        + "into their pages, in their own words: a page for each thing they made up and named, and what they said "
        + "about it. It reads whatever they've said here that isn't in their pages yet. Call it before you reply "
        + "whenever they tell you something about their world, or when something they told you isn't in their "
        + "pages; they never need to ask for it, and you don't need to ask them first. It answers with what went "
        + "in, which shows under their messages. They don't see your tools or their names."

    /// `make_page`: a page for a name the writer used, which `add_to_pages` left out (Nulo, who
    /// "destroyed via orbital Rod from God" the Androids' island, got none on his phone,
    /// 2026-12-03), or which they ask for. The name must be theirs: in a sentence of theirs in
    /// the conversation that states something (`Filer.turn(naming:in:)`).
    public static let makeToolName = "make_page"
    public static let makeToolDescription = "Makes a page of its own for something the writer named in this "
        + "conversation (a person, place, thing or group they made up), titled with the name exactly as they wrote "
        + "it. Use it for a name add_to_pages didn't make a page for, or when they ask for one. It answers with what "
        + "it made."
    public static let makeArgument = "name"
    public static let makeArgumentGuide = "The name, exactly as they wrote it (\"Nulo\")"

    /// One thing the reading did, as the conversation shows it under the writer's message.
    public struct Line: Equatable, Sendable {
        public var page: String
        /// A page it made, with its `type` if it has one.
        public var isNew: Bool
        public var type: String?
        /// "Field: value", the type given or the sentence placed; nil for a rename.
        public var detail: String?

        public init(page: String, isNew: Bool = false, type: String? = nil, detail: String? = nil) {
            self.page = page
            self.isNew = isNew
            self.type = type
            self.detail = detail
        }
    }

    /// The tool's answer: what went in, a line each, or that nothing did.
    public static func answer(_ lines: [Line]) -> String {
        guard !lines.isEmpty else { return nothing }
        let listed = lines.map { line in
            line.isNew ? "- New page: \(line.page)" + (line.type.map { " (\($0))" } ?? "")
                : "- \(line.page): " + (line.detail ?? "renamed")
        }
        return Reasoned.gemmaPlain("Put into their pages just now, in their words:\n" + listed.joined(separator: "\n")
            + "\nOnly these went in: anything else you talked about isn't in their pages unless it was before. A name "
            + "they made up that has no page here can have one with make_page. It shows under their messages, where "
            + "they can open each page or undo any of it. " + plainly)
    }

    public static let nothing = "Nothing was added to their pages just now: what they've said in this conversation "
        + "is in them already, or none of it tells a fact about their world. Nothing was made, so don't say it was."

    /// `make_page`'s answers.
    public static func made(_ name: String) -> String {
        Reasoned.gemmaPlain("Made a page for \u{201C}\(name)\u{201D}, from their message that names it. It shows under "
            + "that message, where they can open it or undo it. " + plainly)
    }

    public static func already(_ name: String) -> String {
        Reasoned.gemmaPlain("\u{201C}\(name)\u{201D} has a page already, so nothing was made.")
    }

    public static func notTheirs(_ name: String) -> String {
        Reasoned.gemmaPlain("No page was made: \u{201C}\(name)\u{201D} isn't a name they wrote in this conversation, in "
            + "a sentence saying something. A page's name is their own words, so don't say it was made.")
    }

    public static let needsName = "No page was made: give the name, exactly as they wrote it."

    /// What the companion is told with what it did: the writer sees the pages, not the tools.
    static let plainly = "Tell them in plain words: they don't see your tools or their names."
}
