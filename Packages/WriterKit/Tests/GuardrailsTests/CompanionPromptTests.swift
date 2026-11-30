import XCTest
@testable import Guardrails
import WriterCore

final class CompanionPromptTests: XCTestCase {
    let ilsa = CompanionPrompt.Page(name: "Ilsa", type: "Character", writing: "A maritime adventurer")
    let verran = CompanionPrompt.Page(name: "Verran", type: "Place", writing: "A seafaring nation\nof rowers and traders")

    private func talk(_ turns: (String, String?)...) -> Conversation {
        var talk = Conversation(page: UUID())
        for (reply, answer) in turns {
            talk.ask(reply)
            if let answer { talk.answer(answer) }
        }
        return talk
    }

    /// The conversation goes to the model as turns, so it knows who said what
    /// and what it's replying to; once it's under way, nothing says what to do first.
    func testTheConversationTurnByTurn() {
        let prompt = CompanionPrompt.plain(talk(("Is \u{201C}maritime\u{201D} trade, or war?", "trade. she rows")))
        XCTAssertEqual(prompt.turns.map(\.speaker), [.companion, .author])
        XCTAssertEqual(prompt.turns.map(\.text), ["Is \u{201C}maritime\u{201D} trade, or war?", "trade. she rows"])
        XCTAssertTrue(prompt.flattened.hasSuffix("You: Is \u{201C}maritime\u{201D} trade, or war?\nWriter: trade. she rows\n\nReply to the writer's last message."))
    }

    /// The plain model (Kevin's trial): only the conversation, nothing of the app's.
    func testThePlainModelGetsOnlyTheConversation() {
        let prompt = CompanionPrompt.plain(talk(("Is \u{201C}maritime\u{201D} trade, or war?", "trade. she rows")))
        XCTAssertEqual(prompt.system, "")
        XCTAssertEqual(prompt.turns.map(\.speaker), [.companion, .author])
        XCTAssertEqual(prompt.turns.map(\.text), ["Is \u{201C}maritime\u{201D} trade, or war?", "trade. she rows"])
        // Before its first reply it has to answer something.
        XCTAssertEqual(CompanionPrompt.plain(Conversation(page: UUID())).turns.map(\.text), [CompanionPrompt.opened])
    }

    /// A page too long to show whole: how it opens and where the author is working.
    func testALongPageIsItsOpeningAndItsLatestPart() throws {
        let writing = "It began in Halen. " + String(repeating: "middle ", count: 2000) + "He stops counting at forty."
        let excerpt = try XCTUnwrap(CompanionPrompt.excerpt(writing, maxCharacters: 800))
        XCTAssertTrue(excerpt.hasPrefix("It began in Halen. middle"))
        XCTAssertTrue(excerpt.contains("middle\n[\u{2026}]\nmiddle"))                         // cut at words, not through them
        XCTAssertTrue(excerpt.hasSuffix("He stops counting at forty."))
        XCTAssertLessThanOrEqual(excerpt.count, 800 + 4)
        XCTAssertNil(CompanionPrompt.excerpt("short", maxCharacters: 5))
    }

    /// A long conversation keeps its newest exchanges, within a count and a length.
    func testALongConversationKeepsItsNewestTurns() {
        var long = Conversation(page: UUID())
        for i in 1...20 { long.ask("reply \(i)"); long.answer("message \(i)") }
        let prompt = CompanionPrompt.plain(long, maxTurns: 12)
        XCTAssertEqual(prompt.turns.count, 12 * 2)
        XCTAssertEqual(prompt.turns.first?.text, "reply 9")
        XCTAssertEqual(prompt.turns.last, .init(speaker: .author, text: "message 20"))
        XCTAssertEqual(CompanionPrompt.plain(long).turns.count, 20 * 2)   // the whole conversation, unless told less
        let tight = CompanionPrompt.plain(long, maxTurnCharacters: 40)
        XCTAssertEqual(tight.turns.map(\.text), ["reply 19", "message 19", "reply 20", "message 20"])
        // One message longer than everything allowed is still answered: its opening and its end.
        let pasted = talk(("Go on.", "It began. " + String(repeating: "word ", count: 500) + "The end."))
        let cut = CompanionPrompt.plain(pasted, maxTurnCharacters: 200).turns.last!.text
        XCTAssertTrue(cut.hasPrefix("It began.") && cut.hasSuffix("The end.") && cut.contains("\n[\u{2026}]\n"))
        XCTAssertLessThan(cut.count, 220)
    }

    // MARK: With lookups (the search tools design: retrieval, search_pages, or both)

    /// Pages for the lookup prompts, invented: the Kestrel's builder is only in a field.
    /// `more` are added after them.
    private func lookupWorld(more: [CompanionPrompt.Page] = []) -> (pages: [CompanionPrompt.Page], lookup: PageLookup) {
        let pages: [CompanionPrompt.Page] = [
            .init(name: "Port Vell", type: "Place", writing: "A harbour town on the salt coast."),
            .init(name: "Kai", type: "Character", writing: "Mends nets on the quay."),
            .init(name: "The Kestrel", type: "Ship", writing: "Fast, narrow, always leaking. A rower's ship."),
            .init(name: "Portraits", writing: "Sketches of the crew."),
            .init(name: "The Salt Wars", type: "Event", writing: "Three summers of raids along the coast."),
        ] + more
        let lookup = PageLookup(pages: pages.map { page in
            PageLookup.Page(heading: page.name, type: page.type, fields: page.name == "The Kestrel" ? ["Built by: Tomas Reyes"] : [],
                            paragraphs: [(id: UUID(), text: page.writing)])
        })
        return (pages, lookup)
    }

    func testKeywordsAreWhatATextIsAbout() {
        XCTAssertEqual(CompanionPrompt.keywords("She\u{2019}s a rower from Verran; what does Verran's navy want?"), ["rower", "verran", "navy"])
    }
}

final class ConversationTests: XCTestCase {
    func testOneWaitingQuestionAtATime() {
        var talk = Conversation(page: UUID())
        talk.ask("What does Ilsa want?")
        talk.ask("Why?")                                   // ignored: one is waiting
        XCTAssertEqual(talk.turns.count, 1)
        talk.answer("  ")                                  // blank answers don't count
        XCTAssertNotNil(talk.waiting)
        talk.answer("The drowned city")
        XCTAssertNil(talk.waiting)
        XCTAssertEqual(talk.authorText, "The drowned city")
    }

    func testListsEveryConversation() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("talk-\(UUID())")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try ConversationStore(directory: dir)
        for _ in 0..<2 { try store.save(Conversation(page: UUID())) }
        XCTAssertEqual(store.all().count, 2)
    }

    func testSavesAndLoads() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("talk-\(UUID())")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try ConversationStore(directory: dir)
        var talk = Conversation(page: UUID())
        talk.ask("What does Ilsa want?")
        try store.save(talk)
        XCTAssertEqual(try store.load(talk.page), talk)
        XCTAssertEqual(try store.load(UUID()).turns, [])
    }

    // MARK: The author's own texts (the companion's settings)

    func testThePlainModelIsToldWhichPageIsOpen() {
        let talk = Conversation(page: UUID())
        let ilsa = CompanionPrompt.Page(name: "Ilsa", writing: ""), untitled = CompanionPrompt.Page(name: "", writing: "")
        XCTAssertEqual(CompanionPrompt.plain(talk).system, "")
        XCTAssertEqual(CompanionPrompt.plain(talk, page: ilsa).system, "The writer has their page \u{201C}Ilsa\u{201D} open.")
        XCTAssertEqual(CompanionPrompt.plain(talk, page: untitled).system, "The writer has an untitled page open.")
        XCTAssertEqual(CompanionPrompt.plain(talk, world: "Tidewater").system,
                       "The writer is talking about their world \u{201C}Tidewater\u{201D} as a whole.")
        // The world's conversation with a page open in World beside it: both said, and the page goes with the message.
        XCTAssertEqual(CompanionPrompt.plain(talk, page: ilsa, world: "Tidewater").system,
                       "The writer is talking about their world \u{201C}Tidewater\u{201D} as a whole, "
                       + "with their page \u{201C}Ilsa\u{201D} open beside the conversation.")
        XCTAssertEqual(CompanionPrompt.plain(talk, page: untitled, world: "Tidewater").system,
                       "The writer is talking about their world \u{201C}Tidewater\u{201D} as a whole, "
                       + "with an untitled page open beside the conversation.")
        // The writer's instructions, if any, after the line on what's open; alone when nothing is.
        XCTAssertEqual(CompanionPrompt.plain(talk, page: ilsa, instructions: "Be brief.").system,
                       "The writer has their page \u{201C}Ilsa\u{201D} open.\n\nThe writer's instructions for you:\nBe brief.")
        XCTAssertEqual(CompanionPrompt.plain(talk, instructions: " Be brief.\n").system, "The writer's instructions for you:\nBe brief.")
        XCTAssertEqual(CompanionPrompt.plain(talk, page: ilsa, instructions: " ").system, "The writer has their page \u{201C}Ilsa\u{201D} open.")
    }

    func testTheOpenPageGoesWithTheWritersLatestMessage() {
        let mara = CompanionPrompt.Page(name: "Mara", type: "Character", fields: "Species: Selkie\nAge: 61", writing: "Keeps the lighthouse.")
        func talk(_ turns: (String, String)...) -> Conversation {
            var talk = Conversation(page: UUID())
            for (question, answer) in turns { talk.ask(question); talk.answer(answer) }
            return talk
        }
        let shown = "[The open page, as it is now: \u{201C}Mara\u{201D} (Character)]\n\nSpecies: Selkie\nAge: 61\n\nKeeps the lighthouse."
        // Before anything is said, with the companion's opening turn.
        XCTAssertEqual(CompanionPrompt.plain(talk(), page: mara).turns.map(\.text),
                       [CompanionPrompt.opened + "\n\n" + shown])
        // Only the latest of the writer's turns carries it, so the earlier ones read as before.
        let prompt = CompanionPrompt.plain(talk(("Who is she?", "a selkie"), ("Why the lighthouse?", "she waits")), page: mara)
        XCTAssertEqual(prompt.turns.map(\.text), ["Who is she?", "a selkie", "Why the lighthouse?", "she waits\n\n" + shown])
        // Waiting for the writer (the companion spoke last): with their last message.
        var asked = talk(("Who is she?", "a selkie"))
        asked.ask("And her family?")
        XCTAssertEqual(CompanionPrompt.plain(asked, page: mara).turns.map(\.text),
                       ["Who is she?", "a selkie\n\n" + shown, "And her family?"])
        XCTAssertEqual(CompanionPrompt.shown(CompanionPrompt.Page(name: "", writing: ""), maxCharacters: 100),
                       "[The open page, as it is now: untitled]\n\nNothing is on it yet.")
    }

    func testALongOpenPageShowsHowItOpensAndItsLatestPart() {
        let long = CompanionPrompt.Page(name: "Ledger", writing: "First tolls. " + String(repeating: "Tolls paid at the lamp. ", count: 40) + "Last toll.")
        let shown = CompanionPrompt.shown(long, maxCharacters: 300)
        XCTAssertTrue(shown.contains("First tolls."))
        XCTAssertTrue(shown.hasSuffix("Last toll."))
        XCTAssertTrue(shown.contains("[\u{2026}]"))
        XCTAssertLessThan(shown.count, 450)
        // Cut to fit only a conversation that has outgrown the model's context.
        XCTAssertFalse(CompanionPrompt.plain(Conversation(page: UUID()), page: long).turns[0].text.contains("[\u{2026}]"))
    }

    func testAPageIsShownWithItsTypeFieldsAndWriting() {
        let species = FieldDefinition(name: "Species", kind: .text), home = FieldDefinition(name: "Home", kind: .page)
        let character = PageType(name: "Character", fields: [species.id, home.id])
        let lighthouse = UUID()
        var page = Document(title: " Mara ", paragraphs: [Paragraph(text: "Keeps the light."), Paragraph(text: "Sings.")],
                            type: character.id)
        page.values[species.id] = .text("Selkie")
        page.values[home.id] = .page(lighthouse)
        let shown = CompanionPrompt.Page(page, schema: Schema(fields: [species, home], types: [character])) {
            $0 == lighthouse ? "The Lighthouse" : nil
        }
        XCTAssertEqual(shown.name, "Mara")
        XCTAssertEqual(shown.type, "Character")
        XCTAssertEqual(shown.fields, "Species: Selkie\nHome: The Lighthouse")
        XCTAssertEqual(shown.writing, "Keeps the light.\nSings.")
    }
}
