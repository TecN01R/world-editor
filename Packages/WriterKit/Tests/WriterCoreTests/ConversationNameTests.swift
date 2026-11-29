import Foundation
import XCTest
@testable import WriterCore

/// A conversation he renamed in the list goes by his name for it; otherwise by his first words.
final class ConversationNameTests: XCTestCase {
    func testTheTitleIsHisNameElseHisFirstWords() {
        var talk = Conversation(page: UUID(), aboutWorld: true)
        XCTAssertNil(talk.title)
        talk.answer("the guild keeps seven\nand no more")
        XCTAssertEqual(talk.title, "the guild keeps seven")
        talk.name = "  The Guild  "
        XCTAssertEqual(talk.title, "The Guild")
        talk.name = " "
        XCTAssertEqual(talk.title, "the guild keeps seven")
    }

    func testTheNameIsKeptAndOldFilesStillRead() throws {
        var talk = Conversation(page: UUID(), aboutWorld: true)
        talk.name = "Lighthouse"
        let read = try JSONDecoder().decode(Conversation.self, from: JSONEncoder().encode(talk))
        XCTAssertEqual(read.name, "Lighthouse")
        let old = #"{"page":"\#(UUID().uuidString)","turns":[]}"#
        XCTAssertNil(try JSONDecoder().decode(Conversation.self, from: Data(old.utf8)).name)
    }
}
