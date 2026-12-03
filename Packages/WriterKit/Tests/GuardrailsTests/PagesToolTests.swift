import Foundation
import XCTest
@testable import Guardrails
import WriterCore

/// The companion's `add_to_pages` (`PagesTool`): offered with a way to file, declared and called
/// with no argument as the model's own template does it, and answering with what went in.
final class PagesToolTests: XCTestCase {
    private let noLookUp: (String) async throws -> (text: String, found: LookedUp) = { _ in throw URLError(.badURL) }

    func testItIsOfferedLastWithAWayToFileAndAnswersWithWhatWentIn() async {
        var tools = ReplyTools(pages: PageLookup(pages: []), lookingUp: false, instructing: true,
                               filing: { "Put into their pages, in their words:\n- New page: Androids" })
        XCTAssertEqual(tools.offered.map(\.name), [PageLookup.toolName, Instructions.toolName, PagesTool.toolName])
        let answer = await tools.answer(PagesTool.toolName, query: nil, lookUp: noLookUp)
        XCTAssertEqual(answer, "Put into their pages, in their words:\n- New page: Androids")
        var off = ReplyTools(pages: nil, lookingUp: false)
        XCTAssertEqual(off.offered.map(\.name), [])
        let missing = await off.answer(PagesTool.toolName, query: nil, lookUp: noLookUp)
        XCTAssertEqual(missing, "Tool not found: \(PagesTool.toolName)")
    }

    /// As llama.cpp's server renders it with the model file's template (/apply-template, 2026-12-03,
    /// the tool with an empty parameters object): declared with no properties, called with none,
    /// and the model's thought opened again after its answer.
    func testItIsDeclaredAndCalledWithNoArgumentAsTheTemplateDoes() {
        let prompt = GemmaChat.prompt(system: "", turns: [.init(speaker: .author, text: "Old Tamsin kept her bench for forty years.")],
                                      searches: [.init(thought: "They told me about Tamsin.", tool: PagesTool.toolName, query: nil,
                                                       found: "Put into their pages.")],
                                      tools: [GemmaChat.addToPages], thinking: true)
        let quote = "<|\"|>"
        XCTAssertEqual(prompt, "<|turn>system\n<|think|>\n<|tool>declaration:add_to_pages{description:" + quote
                       + PagesTool.toolDescription + quote + ",parameters:{type:" + quote + "OBJECT" + quote + "}}<tool|><turn|>\n"
                       + "<|turn>user\nOld Tamsin kept her bench for forty years.<turn|>\n<|turn>model\n"
                       + "<|channel>thought\nThey told me about Tamsin.\n<channel|><|tool_call>call:add_to_pages{}<tool_call|>"
                       + "<|tool_response>response:add_to_pages{value:" + quote + "Put into their pages." + quote + "}<tool_response|>"
                       + "<|channel>thought\n")
        // Whatever it gave, a call of a tool with no argument is replayed with none.
        let given = GemmaChat.prompt(system: "", turns: [.init(speaker: .author, text: "hi")],
                                     searches: [.init(tool: PagesTool.toolName, query: "Androids", found: PagesTool.nothing)],
                                     tools: [GemmaChat.addToPages], thinking: false)
        XCTAssertTrue(given.contains("<|tool_call>call:add_to_pages{}<tool_call|>"))
        XCTAssertEqual(GemmaChat.read("<|tool_call>call:add_to_pages{}<tool_call|>").call?.name, PagesTool.toolName)
    }

    func testItsAnswerListsWhatWentInALineEach() {
        XCTAssertEqual(PagesTool.answer([]), PagesTool.nothing)
        let answer = PagesTool.answer([
            .init(page: "Androids", isNew: true, type: "Race"),
            .init(page: "Androids", detail: "Lifespan: many millennia"),
            .init(page: "Androids", detail: "\u{201C}From an island utopia akin to Atlantis.\u{201D}"),
            .init(page: "Nulo", isNew: true),
            .init(page: "Mara"),
        ])
        XCTAssertEqual(answer, """
            Put into their pages just now, in their words:
            - New page: Androids (Race)
            - Androids: Lifespan: many millennia
            - Androids: \u{201C}From an island utopia akin to Atlantis.\u{201D}
            - New page: Nulo
            - Mara: renamed
            It shows under their messages, where they can open each page or undo any of it.
            """)
        // Their words stay words: a control token they typed isn't one.
        XCTAssertFalse(PagesTool.answer([.init(page: "<|turn>", isNew: true)]).contains("<|turn>"))
    }
}
