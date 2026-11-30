import Foundation
import XCTest
@testable import WriterCore

/// Every file of Kevin's own worlds, as pulled off his phone, read with today's code: the safety
/// net under the save format's rework (docs/todo.md, The rebuild, M3 and M4). His worlds are
/// private and the repo is public, so they are never fixtures: this runs only where
/// `WORLD_EDITOR_DRY_RUN` names the copy (its "Library/Application Support/Worlds" folder), and
/// says what it found in counts, never a word of them.
final class HisWorldsReadTests: XCTestCase {
    func testEveryFileOfHisWorldsReads() throws {
        guard let path = ProcessInfo.processInfo.environment["WORLD_EDITOR_DRY_RUN"] else {
            throw XCTSkip("WORLD_EDITOR_DRY_RUN isn't set: there is no copy of his worlds to read")
        }
        let worlds = URL(fileURLWithPath: path)
        let files = FileManager.default
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .deferredToDate
        var read = (worlds: 0, schemas: 0, pages: 0, conversations: 0), unreadable: [String] = []

        func check<T: Decodable>(_ kind: T.Type, _ url: URL, counting: inout Int) {
            do {
                _ = try decoder.decode(kind, from: Data(contentsOf: url))
                counting += 1
            } catch {
                unreadable.append("\(url.deletingLastPathComponent().lastPathComponent)/\(url.lastPathComponent): \(type(of: error))")
            }
        }
        func json(in folder: URL) -> [URL] {
            ((try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "json" }
        }

        for world in try files.contentsOfDirectory(at: worlds, includingPropertiesForKeys: nil) where world.hasDirectoryPath {
            check(World.self, world.appendingPathComponent("World.json"), counting: &read.worlds)
            let schema = world.appendingPathComponent("Schema.json")
            if files.fileExists(atPath: schema.path) { check(Schema.self, schema, counting: &read.schemas) }
            for page in json(in: world.appendingPathComponent("Documents")) { check(Document.self, page, counting: &read.pages) }
            for talk in json(in: world.appendingPathComponent("Conversations")) {
                check(Conversation.self, talk, counting: &read.conversations)
            }
        }
        print("HIS WORLDS: \(read.worlds) worlds, \(read.schemas) schemas, \(read.pages) pages, "
              + "\(read.conversations) conversations read; \(unreadable.count) unreadable")
        XCTAssertGreaterThan(read.worlds, 0, "no world found under \(path)")
        XCTAssertEqual(unreadable, [])
    }
}
