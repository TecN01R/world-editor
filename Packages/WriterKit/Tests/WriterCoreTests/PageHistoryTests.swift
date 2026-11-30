import Foundation
import XCTest
@testable import WriterCore

final class PageHistoryTests: XCTestCase {
    private func page(_ title: String, _ paragraphs: String..., values: [UUID: FieldValue] = [:]) -> Document {
        Document(title: title, paragraphs: paragraphs.map { Paragraph(text: $0) }, values: values)
    }

    private func changes(_ a: Document, _ b: Document, fields: [UUID: String] = [:]) -> [PageHistory.Change] {
        PageHistory.changes(from: a, to: b, fieldName: { fields[$0] }) { value in
            if case .text(let s) = value { s } else { "\(value)" }
        }
    }

    func testWritingAddedRemovedRewritten() {
        let a = page("Mara", "She keeps the lighthouse.", "She came at nineteen.", "Nobody asked.")
        let b = page("Mara", "She keeps the lighthouse.", "She came out at nineteen.", "The gulls tell her the weather.")
        XCTAssertEqual(changes(a, b), [.rewrote(from: "She came at nineteen.", to: "She came out at nineteen."),
                                       .rewrote(from: "Nobody asked.", to: "The gulls tell her the weather.")])
        let c = page("Mara", "She keeps the lighthouse.", "A new line.", "She came at nineteen.", "Nobody asked.")
        XCTAssertEqual(changes(a, c), [.added("A new line.")])
        XCTAssertEqual(changes(c, a), [.removed("A new line.")])
    }

    func testTitleAndFacts() {
        let age = UUID()
        let a = page("Mara", "x", values: [age: .text("60")])
        let b = page("Old Mara", "x", values: [age: .text("61")])
        XCTAssertEqual(changes(a, b, fields: [age: "Age"]), [.renamed(from: "Mara", to: "Old Mara"),
                                                             .fact("Age", from: "60", to: "61")])
    }

    /// A typo put right isn't history; a sentence is; a fact always is.
    func testSubstantial() {
        let a = page("Mara", "She keeps the lighthouse.")
        XCTAssertFalse(PageHistory.isSubstantial(changes(a, page("Mara", "She keeps the lighthouse!"))))
        XCTAssertTrue(PageHistory.isSubstantial(changes(a, page("Mara", "She keeps the lighthouse.", "And the bell, too."))))
        XCTAssertTrue(PageHistory.isSubstantial([.fact("Age", from: nil, to: "61")]))
        XCTAssertEqual(PageHistory.distance("abcdef", "abXdef"), 1)
    }

    func testStoreKeepsEditsInOrderAndCaps() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = try HistoryStore(directory: folder)
        let id = UUID(), turn = UUID()
        try store.append(.init(date: Date(), author: .you, changes: [.added("One.")]), to: id)
        try store.append(.init(date: Date(), author: .companion(conversation: UUID(), turn: turn), changes: [.added("Two.")]), to: id)
        try store.append(.init(date: Date(), author: .you, changes: []), to: id)   // nothing: not kept
        let history = try store.load(id)
        XCTAssertEqual(history.edits.map(\.changes), [[.added("One.")], [.added("Two.")]])
        XCTAssertEqual(history.turns, [turn])
        var long = PageHistory(page: id)
        for _ in 0..<(PageHistory.longest + 3) { long.append(.init(date: Date(), author: .you, changes: [.added("x")])) }
        XCTAssertEqual(long.edits.count, PageHistory.longest)
    }
}
