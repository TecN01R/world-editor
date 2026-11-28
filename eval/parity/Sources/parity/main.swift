import Foundation
import Guardrails
import WriterCore

// For each line of a test set (JSONL: id, context [{role, content}], prompt), the prompt the
// app would make of that conversation, whole and cut to 24,000 and 12,000 characters as
// `Companion.ask` cuts it: the system text, the turns (`CompanionPrompt.plain`) and the text
// the phone's model reads (`GemmaChat.prompt`, thinking, without tools). One JSON object a
// line on standard output; nothing is written anywhere else.
//
//     parity <testset.jsonl> [<world name>]

struct Item: Decodable {
    struct Message: Decodable {
        let role: String
        let content: String
    }
    let id: String
    let context: [Message]
    let prompt: String
}

struct Rendered: Encodable {
    let id: String
    /// 0 for the whole conversation.
    let kept: Int
    let system: String
    let turns: [[String]]
    let gemma: String
}

let arguments = CommandLine.arguments
guard arguments.count >= 2 else {
    FileHandle.standardError.write(Data("usage: parity <testset.jsonl> [<world name>]\n".utf8))
    exit(2)
}
let world = arguments.count > 2 ? arguments[2] : "My World"
let lines = try String(contentsOfFile: arguments[1], encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: true)
let decoder = JSONDecoder(), encoder = JSONEncoder()
encoder.outputFormatting = [.withoutEscapingSlashes]

for line in lines {
    let item = try decoder.decode(Item.self, from: Data(line.utf8))
    // The conversation as the app keeps it: what the companion said, then the writer's answer.
    var turns: [Conversation.Turn] = [], question = ""
    for message in item.context {
        if message.role == "user" {
            turns.append(Conversation.Turn(question: question, answer: message.content))
            question = ""
        } else {
            question = message.content
        }
    }
    turns.append(Conversation.Turn(question: question, answer: item.prompt))
    let talk = Conversation(page: UUID(), turns: turns, aboutWorld: true)
    for kept in [Int.max, 24000, 12000] {
        let prompt = CompanionPrompt.plain(talk, world: world, maxTurnCharacters: kept)
        let rendered = Rendered(
            id: item.id, kept: kept == .max ? 0 : kept, system: prompt.system,
            turns: prompt.turns.map { [$0.speaker == .author ? "user" : "assistant", $0.text] },
            gemma: GemmaChat.prompt(system: prompt.system, turns: prompt.turns, tools: [], thinking: true))
        FileHandle.standardOutput.write(try encoder.encode(rendered) + Data("\n".utf8))
    }
}
