import Foundation
import Synchronization
import XCTest
@testable import WriterCore

final class WorldWriterTests: XCTestCase {
    /// Writes land in the order they were asked for, and `wait` returns once they're all done.
    func testWritesInOrder() {
        let writer = WorldWriter()
        let done = Mutex<[Int]>([])
        for n in 0..<100 { writer.write { done.withLock { $0.append(n) } } }
        writer.wait()
        XCTAssertEqual(done.withLock { $0 }, Array(0..<100))
    }

    /// A conversation file found unreadable once is never saved over, even without reading it again.
    func testUnreadableConversationIsLeftAlone() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = try ConversationStore(directory: folder)
        let page = UUID(), url = folder.appendingPathComponent("\(page.uuidString).json")
        try Data("not json".utf8).write(to: url)
        XCTAssertEqual(store.scan().unreadable, [url])
        XCTAssertThrowsError(try store.save(Conversation(page: page)))
        XCTAssertEqual(try Data(contentsOf: url), Data("not json".utf8))
    }

    /// A readable file is checked once, then saved over freely.
    func testReadableConversationSavesAgain() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = try ConversationStore(directory: folder)
        var talk = Conversation(page: UUID())
        try store.save(talk)
        talk.name = "Bell"
        try store.save(talk)
        XCTAssertEqual(try store.load(talk.page).name, "Bell")
    }
}
