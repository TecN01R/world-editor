import Foundation

/// The companion's `add_to_pages` tool (Kevin, 2026-12-03: "it needs tools for creating its own
/// based on our conversations...that's like, the whole point of this app"): the writer's last
/// message read into their pages as filing reads it (`Filer`: their words only, each thing with
/// its Undo), when the companion calls it while replying, unasked. What went in is its answer,
/// so the companion says only what happened (with no such tool it told him "I have created the
/// following pages" when nothing had been, 2026-12-02). A message it doesn't call it for is read
/// after the reply all the same: he never has to ask.
public enum PagesTool {
    public static let toolName = "add_to_pages"
    public static let toolDescription = "Puts what the writer has just told you about their world into their pages, "
        + "in their own words: a page for each thing they made up and named, and what they said about it. Call it "
        + "before you reply whenever their last message tells you something about their world; they never need to "
        + "ask for it, and you don't need to ask them first. It answers with what went in."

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
        return Reasoned.gemmaPlain("Put into their pages, in their words:\n" + listed.joined(separator: "\n")
            + "\nIt shows under their message, where they can open each page or undo any of it.")
    }

    public static let nothing = "Nothing went into their pages: their last message tells no fact about their world, "
        + "or what it tells is there already."
}
