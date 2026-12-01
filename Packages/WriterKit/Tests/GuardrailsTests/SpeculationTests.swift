import XCTest
@testable import Guardrails

final class SpeculationTests: XCTestCase {
    private let end = 0

    /// The model's own choices at each row of a pass, as a list.
    private func verify(_ guesses: [Int], _ choices: [Int]) -> [Int] {
        Speculation.verify(guesses, choose: { choices[$0] }, ends: { $0 == self.end })
    }

    /// Every guess agreed with: all kept, and the model's own token after them.
    func testAllGuessesKeptAndOneMore() {
        XCTAssertEqual(verify([5, 6, 7], [5, 6, 7, 8]), [5, 6, 7, 8])
    }

    /// The first disagreement is its own next token; nothing after it is read.
    func testStopsAtTheFirstDisagreement() {
        XCTAssertEqual(verify([5, 6, 7], [5, 9, 7, 8]), [5, 9])
        XCTAssertEqual(verify([5, 6, 7], [4, 6, 7, 8]), [4])
        XCTAssertEqual(verify([], [3]), [3])   // no guesses: one token, as without the helper
    }

    /// A turn's end stops the pass, even where it was guessed.
    func testStopsAtTheEnd() {
        XCTAssertEqual(verify([5, 0, 7], [5, 0, 7, 8]), [5, 0])
    }

    /// What's kept: the guesses agreed with are read already; the last choice isn't.
    func testKept() {
        let kept = Speculation.Kept([5, 6, 9], limit: 100, ends: { $0 == self.end })
        XCTAssertEqual(kept.written, [5, 6, 9])
        XCTAssertEqual(kept.read, 2)
        XCTAssertFalse(kept.ended)
    }

    /// Ending the turn: the end isn't written, and everything written is read.
    func testKeptAtTheEnd() {
        let kept = Speculation.Kept([5, 6, 0], limit: 100, ends: { $0 == self.end })
        XCTAssertEqual(kept.written, [5, 6])
        XCTAssertEqual(kept.read, 2)
        XCTAssertTrue(kept.ended)
    }

    /// At its length limit, it writes no more than the limit; reaching it exactly before an end
    /// is the limit, as writing a token at a time would have it.
    func testKeptAtTheLimit() {
        let kept = Speculation.Kept([5, 6, 7, 8], limit: 2, ends: { $0 == self.end })
        XCTAssertEqual(kept.written, [5, 6])
        XCTAssertEqual(kept.read, 2)
        XCTAssertFalse(kept.ended)
        let exactly = Speculation.Kept([5, 6, 0], limit: 2, ends: { $0 == self.end })
        XCTAssertFalse(exactly.ended)
        XCTAssertEqual(exactly.written, [5, 6])
    }

    func testTally() {
        var tally = GuessTally()
        tally.add(guessed: 7, kept: 3)
        tally.add(guessed: 7, kept: 5)
        XCTAssertEqual(tally.passes, 2)
        XCTAssertEqual(tally.guessed, 14)
        XCTAssertEqual(tally.kept, 8)
        XCTAssertEqual(tally.perPass, 5)   // (2 own + 8 guessed) / 2 passes
        XCTAssertEqual(GuessTally().perPass, 0)
    }
}
