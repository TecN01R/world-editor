import XCTest
@testable import WriterCore

final class TypesetTests: XCTestCase {
    func testDoubleQuotesOpenAndCloseByWhereTheyStand() {
        XCTAssertEqual(Typeset.printed(#""Go," she said. "Now.""#), "\u{201C}Go,\u{201D} she said. \u{201C}Now.\u{201D}")
        XCTAssertEqual(Typeset.printed(#"("quoted")"#), "(\u{201C}quoted\u{201D})")
        XCTAssertEqual(Typeset.printed(#"She said "hi"."#), "She said \u{201C}hi\u{201D}.")
    }

    func testSingleQuotesAndApostrophes() {
        XCTAssertEqual(Typeset.printed("Mira's road, don't"), "Mira\u{2019}s road, don\u{2019}t")
        XCTAssertEqual(Typeset.printed("the boys' ships"), "the boys\u{2019} ships")
        XCTAssertEqual(Typeset.printed("'Hello,' she said"), "\u{2018}Hello,\u{2019} she said")
        XCTAssertEqual(Typeset.printed("in the '90s"), "in the \u{2019}90s")
        XCTAssertEqual(Typeset.printed(#""'Tis so""#), "\u{201C}\u{2018}Tis so\u{201D}")
    }

    func testDashesAndEllipses() {
        XCTAssertEqual(Typeset.printed("wait--what"), "wait\u{2060}\u{2014}what")
        XCTAssertEqual(Typeset.printed("wait---what"), "wait\u{2060}\u{2014}what")
        XCTAssertEqual(Typeset.printed("well-known ----"), "well-known ----")   // a hyphen, and a rule, stay
        XCTAssertEqual(Typeset.printed("So... and. Then...."), "So\u{2026} and. Then\u{2026}.")
    }

    func testQuotesBesideADashOpenOrCloseByWhatFollows() {
        XCTAssertEqual(Typeset.printed(#""Wait--" He went--"Go!""#),
                       "\u{201C}Wait\u{2060}\u{2014}\u{201D} He went\u{2060}\u{2014}\u{201C}Go!\u{201D}")
    }

    /// A line can end with a dash but never begins with one: "never" / "—”" was set so.
    func testADashKeepsToWhatItFollows() {
        let joiner = "\u{2060}", dash = "\u{2014}"
        XCTAssertEqual(Typeset.printed(#"I never--""#), "I never\(joiner)\(dash)\u{201D}")
        // One typed as a dash already (iOS makes it of two hyphens) is kept the same way.
        XCTAssertEqual(Typeset.printed("I never\(dash)"), "I never\(joiner)\(dash)")
        XCTAssertEqual(Typeset.changes(in: "a\(dash)b"), [Typeset.Change(range: 1..<2, replacement: joiner + dash)])
        // A dash set off by a space is held by a no-break space in that space's place: the line
        // can still break after the dash.
        let noBreak = "\u{00A0}"
        XCTAssertEqual(Typeset.printed("the wind -- or so"), "the wind\(noBreak)\(dash) or so")
        XCTAssertEqual(Typeset.printed("the wind \(dash) or so"), "the wind\(noBreak)\(dash) or so")
        XCTAssertEqual(Typeset.changes(in: "ab -- c"), [Typeset.Change(range: 2..<5, replacement: noBreak + dash)])
        XCTAssertEqual(Typeset.changes(in: "\u{1F30A} \(dash) c"), [Typeset.Change(range: 2..<4, replacement: noBreak + dash)])
        // At the start, or after more space than one, there is no word to hold it to; and what
        // already holds it isn't doubled.
        XCTAssertEqual(Typeset.printed("--So it goes"), "\(dash)So it goes")
        XCTAssertEqual(Typeset.printed("\(dash) So it goes"), "\(dash) So it goes")
        XCTAssertEqual(Typeset.printed(" -- So"), " \(dash) So")
        XCTAssertEqual(Typeset.printed("word  -- word"), "word  \(dash) word")
        XCTAssertEqual(Typeset.changes(in: "a\(joiner)\(dash)b"), [])
        XCTAssertEqual(Typeset.printed("a\(joiner)--b"), "a\(joiner)\(dash)b")
        XCTAssertEqual(Typeset.changes(in: "a\(noBreak)\(dash) b"), [])
        // The quote after a held dash still closes what broke off, or opens what follows.
        XCTAssertEqual(Typeset.printed(#""Wait --" he said -- "go.""#),
                       "\u{201C}Wait\(noBreak)\(dash)\u{201D} he said\(noBreak)\(dash) \u{201C}go.\u{201D}")
    }

    func testChangesAreUTF16RangesOfTheTextAsTyped() {
        let text = "\u{1F30A} \"Sea\"--far..."   // an emoji takes two UTF-16 units
        XCTAssertEqual(Typeset.changes(in: text), [
            Typeset.Change(range: 3..<4, replacement: "\u{201C}"),
            Typeset.Change(range: 7..<8, replacement: "\u{201D}"),
            Typeset.Change(range: 8..<10, replacement: "\u{2060}\u{2014}"),
            Typeset.Change(range: 13..<16, replacement: "\u{2026}"),
        ])
        XCTAssertEqual(Typeset.printed(text), "\u{1F30A} \u{201C}Sea\u{201D}\u{2060}\u{2014}far\u{2026}")
    }

    func testPlainTextIsUnchanged() {
        XCTAssertEqual(Typeset.printed("Plain words, nothing to set."), "Plain words, nothing to set.")
        XCTAssertEqual(Typeset.changes(in: ""), [])
    }

    /// Where he touches the page read is where the caret goes in what he typed.
    func testAPlaceInThePrintIsFoundInTheTextAsTyped() {
        // Nothing set differently: the same place.
        XCTAssertEqual(Typeset.typedOffset(ofPrinted: 5, in: "Plain words"), 5)
        // Three dots print as one ellipsis: what follows is two further on as typed.
        let dots = "So... then"                       // prints "So… then"
        XCTAssertEqual(Typeset.typedOffset(ofPrinted: 2, in: dots), 2)   // before the ellipsis
        XCTAssertEqual(Typeset.typedOffset(ofPrinted: 3, in: dots), 5)   // after it
        XCTAssertEqual(Typeset.typedOffset(ofPrinted: 8, in: dots), 10)  // the end
        // A quote is one unit either way, so nothing after it moves.
        XCTAssertEqual(Typeset.typedOffset(ofPrinted: 4, in: #""Go," she said"#), 4)
        // A dash set off by a space prints as a no-break space and the dash: one unit shorter.
        let dash = "ab -- c"                           // prints "ab\u{00A0}\u{2014} c"
        XCTAssertEqual(Typeset.typedOffset(ofPrinted: 2, in: dash), 2)   // after "ab"
        XCTAssertEqual(Typeset.typedOffset(ofPrinted: 3, in: dash), 5)   // inside what print set: after the hyphens
        XCTAssertEqual(Typeset.typedOffset(ofPrinted: 4, in: dash), 5)   // after the dash
        XCTAssertEqual(Typeset.typedOffset(ofPrinted: 6, in: dash), 7)   // the end
        // Several changes add up, an emoji's two units included.
        let text = "\u{1F30A} \"Sea\"--far..."        // prints "🌊 “Sea”\u{2060}—far…"
        XCTAssertEqual(Typeset.typedOffset(ofPrinted: 0, in: text), 0)
        XCTAssertEqual(Typeset.typedOffset(ofPrinted: 10, in: text), 10)  // after the dash
        XCTAssertEqual(Typeset.typedOffset(ofPrinted: 13, in: text), 13)  // after "far"
        XCTAssertEqual(Typeset.typedOffset(ofPrinted: 14, in: text), 16)  // after the ellipsis
        // Past either end is that end.
        XCTAssertEqual(Typeset.typedOffset(ofPrinted: 99, in: dots), 10)
        XCTAssertEqual(Typeset.typedOffset(ofPrinted: -3, in: dots), 0)
        XCTAssertEqual(Typeset.typedOffset(ofPrinted: 0, in: ""), 0)
    }

    func testAPlaceInThePrintedWritingIsAParagraphAndAPlaceInIt() {
        let paragraphs = ["So... then", "", "ab -- c"]   // printed: 8 units, 0, 6, a line break between
        XCTAssertTrue(Typeset.typedPlace(ofPrinted: 0, in: paragraphs) == (0, 0))
        XCTAssertTrue(Typeset.typedPlace(ofPrinted: 3, in: paragraphs) == (0, 5))
        XCTAssertTrue(Typeset.typedPlace(ofPrinted: 8, in: paragraphs) == (0, 10))    // the end of the first
        XCTAssertTrue(Typeset.typedPlace(ofPrinted: 9, in: paragraphs) == (1, 0))     // the empty one
        XCTAssertTrue(Typeset.typedPlace(ofPrinted: 10, in: paragraphs) == (2, 0))
        XCTAssertTrue(Typeset.typedPlace(ofPrinted: 14, in: paragraphs) == (2, 5))
        // Past the end: the end of the last paragraph. With no writing: its start.
        XCTAssertTrue(Typeset.typedPlace(ofPrinted: 500, in: paragraphs) == (2, 7))
        XCTAssertTrue(Typeset.typedPlace(ofPrinted: 4, in: []) == (0, 0))
    }
}
