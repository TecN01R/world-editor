import XCTest
@testable import WriterCore

final class DiagnosticLogTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("DiagnosticLogTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func lines(_ name: String = "candidates.log") throws -> [String] {
        let text = try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
        return text.split(separator: "\n").map(String.init)
    }

    func testALineIsTheTimeTheEventAndItsParts() throws {
        let log = DiagnosticLog(directory: folder)
        log.note("LOAD", .count("context", 16384), .gigabytes("left", 5_630_000_000), .seconds("took", .milliseconds(2116)),
                 .word("model", "Nemotron"), .flag("thinking", true), .average("tokens a pass", 4.26))
        log.flush()
        let line = try XCTUnwrap(lines().first)
        XCTAssertTrue(line.range(of: #"^\d\d:\d\d:\d\d\.\d\d\d "#, options: .regularExpression) != nil, line)
        XCTAssertTrue(line.hasSuffix("LOAD, context 16384, left 5.63 GB, took 2.12 s, model Nemotron, thinking yes, tokens a pass 4.3"), line)
    }

    func testAnErrorIsLoggedByItsKindNeverItsMessage() throws {
        struct Refused: Error, CustomStringConvertible { var description: String { "Mara sails at dawn" } }
        let log = DiagnosticLog(directory: folder)
        log.note("ERROR", .error(Refused()))
        log.flush()
        let line = try XCTUnwrap(lines().first)
        XCTAssertTrue(line.contains("error Refused"), line)
        XCTAssertFalse(line.contains("Mara"), line)
    }

    func testPastItsLimitItStartsAgainKeepingTheLastOne() throws {
        let log = DiagnosticLog(directory: folder, limit: 200)
        for i in 0..<20 { log.note("FILING", .count("facts", i)) }
        log.flush()
        let now = try lines()
        let before = try lines("candidates.1.log")
        XCTAssertFalse(now.isEmpty)
        XCTAssertFalse(before.isEmpty)
        XCTAssertTrue(try XCTUnwrap(now.last).hasSuffix("FILING, facts 19"))
        let size = try XCTUnwrap(FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent("candidates.log").path)[.size] as? Int)
        XCTAssertLessThanOrEqual(size, 200)
    }

    func testLinesWrittenAtOnceFromManyThreadsAreEachWhole() throws {
        let log = DiagnosticLog(directory: folder)
        DispatchQueue.concurrentPerform(iterations: 200) { i in
            log.note("SPEED", .count("pass", i), .perSecond("written", 24.5))
        }
        log.flush()
        let written = try lines()
        XCTAssertEqual(written.count, 200)
        XCTAssertTrue(written.allSatisfy { $0.hasSuffix("written 24.5 a second") }, "a line was broken")
    }

    func testFreeTextOnlyInADebugBuild() throws {
        let log = DiagnosticLog(directory: folder)
        log.words("REPLY", "a reply\nover two lines")
        log.flush()
        #if DEBUG
        XCTAssertTrue(try XCTUnwrap(lines().first).hasSuffix("REPLY a reply over two lines"))
        #else
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("candidates.log").path))
        #endif
    }
}
