import XCTest
@testable import WriterCore

final class FindingTests: XCTestCase {
    private let old = Date(timeIntervalSince1970: 1_000), new = Date(timeIntervalSince1970: 2_000)
    private lazy var mara = Document(title: "Mara Venn", modified: old)
    private lazy var tamsin = Document(title: "Old Tamsin", modified: new)
    private lazy var guild = Document(title: "The Clockmakers\u{2019} Guild", modified: old)
    private lazy var market = Document(title: "Marrow Market", modified: new)
    private lazy var cafe = Document(title: "Café Élan", modified: old)
    private lazy var pages = [mara, tamsin, guild, market, cafe]

    private func names(_ typed: String, limit: Int = 4) -> [String] {
        Finding.pages(for: typed, in: pages, limit: limit).map(\.title)
    }

    func testAFewLettersFindAPageByTheStartOfItsName() {
        XCTAssertEqual(names("old"), ["Old Tamsin"])
        XCTAssertEqual(names("OLD T"), ["Old Tamsin"])
        XCTAssertEqual(names("  mara "), ["Mara Venn"])
    }

    func testOneLetterFindsNothing() {
        XCTAssertEqual(names("m"), [])
        XCTAssertEqual(names(""), [])
        XCTAssertEqual(names("   "), [])
    }

    func testAWordInsideANameFindsIt() {
        XCTAssertEqual(names("tam"), ["Old Tamsin"])
        XCTAssertEqual(names("guild"), ["The Clockmakers\u{2019} Guild"])
        XCTAssertEqual(names("clock"), ["The Clockmakers\u{2019} Guild"])
    }

    func testTheStartOfANameComesBeforeAWordInsideOne_AndThenTheLatestChanged() {
        // "ma": Mara Venn and Marrow Market both begin with it; the one changed last is first.
        XCTAssertEqual(names("ma"), ["Marrow Market", "Mara Venn"])
        // "mar" begins both again; "market" begins only a word of one.
        XCTAssertEqual(names("market"), ["Marrow Market"])
    }

    func testTheLastWordOfASentenceFindsToo() {
        XCTAssertEqual(names("she went to see tam"), ["Old Tamsin"])
        XCTAssertEqual(names("what about the gui"), ["The Clockmakers\u{2019} Guild"])
        // A finished word (a space after it) is no longer being typed.
        XCTAssertEqual(names("she went to see tam "), [])
        // The whole of it is tried first, so a two-word name is found whole.
        XCTAssertEqual(names("old ta"), ["Old Tamsin"])
    }

    func testLittleWordsFindNothingWhileHeWrites() {
        pages.append(Document(title: "Map of the Coast", modified: old))
        // "the" as a word of his sentence, or begun: no name comes up for it.
        XCTAssertEqual(names("she went out to the"), [])
        XCTAssertEqual(names("she went out to th"), [])
        // A little word inside a name doesn't find it; the name's own start does.
        XCTAssertEqual(names("of"), [])
        XCTAssertEqual(names("the c"), ["The Clockmakers\u{2019} Guild"])
        XCTAssertEqual(names("the"), ["The Clockmakers\u{2019} Guild"])
        // Two letters of a sentence's last word are too few; three find.
        XCTAssertEqual(names("she went to see ta"), [])
        XCTAssertEqual(names("she went to see tam"), ["Old Tamsin"])
        XCTAssertEqual(names("down on the coa"), ["Map of the Coast"])
    }

    func testInsideANameOnlyANameFindsIt() {
        pages.append(Document(title: "Chapter two, in which Old Tamsin is rowed out to the lighthouse she made", modified: old))
        // "ma" begins "made", an ordinary word of the chapter's title: not offered.
        XCTAssertEqual(names("ma"), ["Marrow Market", "Mara Venn"])
        XCTAssertEqual(names("row"), [])
        // "Tamsin" is a name within it, and finds both.
        XCTAssertEqual(names("tam"), ["Old Tamsin", "Chapter two, in which Old Tamsin is rowed out to the lighthouse she made"])
        // The title's own start still finds it, capital or not.
        XCTAssertEqual(names("chapter t"), ["Chapter two, in which Old Tamsin is rowed out to the lighthouse she made"])
    }

    func testCaseAndAccentsDontCount() {
        XCTAssertEqual(names("cafe"), ["Café Élan"])
        XCTAssertEqual(names("elan"), ["Café Élan"])
        XCTAssertEqual(names("CAFÉ"), ["Café Élan"])
    }

    func testDeletedAndUntitledPagesAreNeverFound() {
        var gone = Document(title: "Marsh Light", modified: new)
        gone.deleted = new
        pages += [gone, Document(title: "  ", modified: new)]
        XCTAssertEqual(names("mar"), ["Marrow Market", "Mara Venn"])
    }

    func testNoMoreThanTheLimit() {
        XCTAssertEqual(names("ma", limit: 1), ["Marrow Market"])
    }

    func testOnlyASearchIsCleared_ASentenceIsLeft() {
        XCTAssertTrue(Finding.isOnlySearch("old t", for: tamsin))
        XCTAssertTrue(Finding.isOnlySearch("Tam", for: tamsin))
        XCTAssertFalse(Finding.isOnlySearch("she went to see tam", for: tamsin))
        XCTAssertFalse(Finding.isOnlySearch("t", for: tamsin))
    }
}
