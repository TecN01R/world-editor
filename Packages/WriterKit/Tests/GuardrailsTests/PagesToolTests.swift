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
            Only these went in: anything else you talked about isn't in their pages unless it was before. \
            A name they made up that has no page here can have one with make_page. It shows under their \
            messages, where they can open each page or undo any of it. Tell them in plain words: they \
            don't see your tools or their names.
            """)
        // Their words stay words: a control token they typed isn't one.
        XCTAssertFalse(PagesTool.answer([.init(page: "<|turn>", isNew: true)]).contains("<|turn>"))
    }

    /// `make_page`: offered (about the whole world) with a way to make one, declared with its
    /// one argument, and given the name the model called it with.
    func testMakePageIsOfferedWithAWayToMakeOneAndGetsTheName() async {
        var tools = ReplyTools(pages: nil, lookingUp: false, filing: { PagesTool.nothing },
                               making: { name in PagesTool.made(name) })
        XCTAssertEqual(tools.offered.map(\.name), [PagesTool.toolName, PagesTool.makeToolName])
        XCTAssertTrue(GemmaChat.makePage.declaration.contains("properties:{name:{description:"))
        let call = GemmaChat.read("<|tool_call>call:make_page{name:<|\"|>Nulo<|\"|>}<tool_call|>").call
        XCTAssertEqual(call?.name, PagesTool.makeToolName)
        XCTAssertEqual(call?.query, "Nulo")
        let made = await tools.answer(PagesTool.makeToolName, query: call?.query, lookUp: noLookUp)
        XCTAssertTrue(made.hasPrefix("Made a page for \u{201C}Nulo\u{201D}"))
        var without = ReplyTools(pages: nil, lookingUp: false, filing: { PagesTool.nothing })
        XCTAssertEqual(without.offered.map(\.name), [PagesTool.toolName])
        let missing = await without.answer(PagesTool.makeToolName, query: "Nulo", lookUp: noLookUp)
        XCTAssertEqual(missing, "Tool not found: \(PagesTool.makeToolName)")
    }

    /// The name is always theirs: the latest message of theirs that says it, as whole words, in a
    /// sentence stating something; never one they only asked about, nor the companion's words.
    func testAPagesNameIsTakenOnlyFromASentenceOfTheirsThatStatesSomething() {
        var talk = Conversation(page: UUID(), aboutWorld: true)
        talk.answer("I want to create a race of Androids. Destroyed via orbital Rod from God by Nulo.")
        talk.ask("Who is Nulo? Is Vell a god?")
        talk.answer("Is Vell real? I don't know.")
        talk.ask("Tell me more.")
        talk.answer("Nulo lives in the sky.")
        XCTAssertEqual(Filer.turn(naming: "Nulo", in: talk)?.answer, "Nulo lives in the sky.")
        XCTAssertEqual(Filer.turn(naming: " nulo. ", in: talk)?.answer, "Nulo lives in the sky.")
        XCTAssertEqual(Filer.turn(naming: "Rod from God", in: talk)?.answer?.hasPrefix("I want to create"), true)
        XCTAssertNil(Filer.turn(naming: "Vell", in: talk))      // only asked about, and the companion's
        XCTAssertNil(Filer.turn(naming: "Nul", in: talk))       // not a whole word
        XCTAssertNil(Filer.turn(naming: "", in: talk))
    }

    func testMakePagesAnswersSayWhatHappenedInPlainWords() {
        XCTAssertTrue(PagesTool.made("Nulo").hasSuffix(PagesTool.plainly))
        XCTAssertTrue(PagesTool.notTheirs("Vell").contains("don't say it was made"))
        XCTAssertTrue(PagesTool.already("Unu").contains("nothing was made"))
        XCTAssertFalse(PagesTool.made("<|turn>").contains("<|turn>"))
    }
}
