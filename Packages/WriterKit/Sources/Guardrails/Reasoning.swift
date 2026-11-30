import Foundation
import WriterCore

/// A model's output split into what it thought and what it said. Thinking
/// models write their reasoning before the reply; the reasoning is shown apart
/// (collapsed) and never kept in the conversation, as the models' makers advise.
public struct Reasoned: Equatable, Sendable {
    public var reasoning: String
    public var reply: String
    /// What it searched the author's pages for while replying, in order (`PageLookup`):
    /// shown as "Searched your pages for …" and kept with the reply (`Conversation.Turn.searches`).
    public var searches: [String]
    /// What it looked up in the real world while replying, and found (`WebLookup`): shown as
    /// "Searched Wikipedia for …" under the reply, with its sources.
    public var lookups: [LookedUp]
    /// The instructions it added to the writer's while replying (`Instructions`): shown as
    /// "Added to Instructions: …" under the reply.
    public var instructions: [String]

    public init(reasoning: String = "", reply: String = "", searches: [String] = [], lookups: [LookedUp] = [],
                instructions: [String] = []) {
        self.reasoning = reasoning
        self.reply = reply
        self.searches = searches
        self.lookups = lookups
        self.instructions = instructions
    }

    /// `text` as Gemma 4 reads plain words. Its prompt is tokenized with its
    /// control tokens recognised anywhere, so one typed on a page (`<turn|>`,
    /// say, in notes about chat formats) would end the turn it sits in: a
    /// zero-width space inside each keeps them words. Every one of its control
    /// tokens has `<|` or `|>` in it, but for the few listed here.
    public static func gemmaPlain(_ text: String) -> String {
        guard text.contains("<") || text.contains("|>") else { return text }
        var text = text.replacingOccurrences(of: "<|", with: "<\u{200B}|").replacingOccurrences(of: "|>", with: "|\u{200B}>")
        for token in ["<bos>", "<eos>", "<pad>", "<unk>", "<mask>", "<__media__>"] {   // the last is llama.cpp's image marker
            text = text.replacingOccurrences(of: token, with: "<\u{200B}" + token.dropFirst())
        }
        return text
    }
}
