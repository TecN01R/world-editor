import XCTest
@testable import WriterCore

final class WorldContentsTests: XCTestCase {
    private let character = PageType(name: "Character"), place = PageType(name: "Place"), chapter = PageType(name: "Chapter")
    private lazy var schema = Schema(types: [character, place, chapter])

    private func page(_ title: String, _ kind: PageType? = nil, changed: TimeInterval) -> Document {
        Document(title: title, modified: Date(timeIntervalSince1970: changed), type: kind?.id)
    }

    /// The sections as their kinds' names (nil for the pages of no kind) and their pages' titles.
    private func outline(_ pages: [Document]) -> [String] {
        WorldContents(pages: pages, schema: schema).sections.map { section in
            (section.kind?.name ?? "-") + ": " + section.pages.map(\.title).joined(separator: ", ")
        }
    }

    func testTheKindMostLatelyAddedToComesFirst_AndInItThePageMostLatelyChanged() {
        let pages = [page("Mara", character, changed: 30), page("The Lighthouse", place, changed: 50),
                     page("Old Tamsin", character, changed: 40), page("Iron Abbey", place, changed: 10)]
        XCTAssertEqual(outline(pages), ["Place: The Lighthouse, Iron Abbey", "Character: Old Tamsin, Mara"])
        // Writing on Mara brings her, and her kind, to the top.
        var changed = pages
        changed[0].modified = Date(timeIntervalSince1970: 60)
        XCTAssertEqual(outline(changed), ["Character: Mara, Old Tamsin", "Place: The Lighthouse, Iron Abbey"])
    }

    func testWordsFiledIntoAPageBringItAndItsKindToTheTop() {
        let mara = page("Mara", character, changed: 30), tamsin = page("Old Tamsin", character, changed: 40)
        let pages = [mara, page("The Lighthouse", place, changed: 50), tamsin, page("Iron Abbey", place, changed: 10)]
        // He has just said something about Mara: filing leaves her own date alone.
        let grown = [mara.id: Date(timeIntervalSince1970: 70)]
        XCTAssertEqual(WorldContents(pages: pages, schema: schema, grown: grown).sections.map { $0.pages.map(\.title) },
                       [["Mara", "Old Tamsin"], ["The Lighthouse", "Iron Abbey"]])
        // Words that went in before he last wrote on a page don't move it back.
        let earlier = [tamsin.id: Date(timeIntervalSince1970: 5)]
        XCTAssertEqual(WorldContents(pages: pages, schema: schema, grown: earlier).sections.map { $0.pages.map(\.title) },
                       [["The Lighthouse", "Iron Abbey"], ["Old Tamsin", "Mara"]])
    }

    func testWhenEachPageLastGrewIsTheLatestRecordStillOnIt() {
        let mara = UUID(), guild = UUID(), field = UUID()
        func record(_ entries: [FilingRecord.Entry], at time: TimeInterval?) -> FilingRecord {
            var record = FilingRecord(entries: entries)
            record.date = time.map(Date.init(timeIntervalSince1970:))
            return record
        }
        let records = [record([.value(page: mara, field: field, value: .text("selkie"))], at: 10),
                       record([.value(page: mara, field: field, value: .text("61")), .typed(page: guild, type: UUID())], at: 20),
                       record([.value(page: guild, field: field, value: .text("nine"))], at: nil),   // kept before dates were
                       record([], at: 90)]                                                             // read, nothing found
        XCTAssertEqual(FilingRecord.grown(by: records), [mara: Date(timeIntervalSince1970: 20), guild: Date(timeIntervalSince1970: 20)])
    }

    func testPagesOfNoKindComeAfterTheKinds_HoweverLatelyChanged() {
        let gone = PageType(name: "Deleted since")
        let pages = [page("Harbour Notes", changed: 90), page("Mara", character, changed: 30),
                     page("A Rumour", gone, changed: 20), page("", changed: 95)]
        XCTAssertEqual(outline(pages), ["Character: Mara", "-: , Harbour Notes, A Rumour"])
        // With no kinds at all there is one section, of no kind.
        XCTAssertEqual(outline([page("Harbour Notes", changed: 90)]), ["-: Harbour Notes"])
    }

    func testAKindWithNoPagesIsLeftOut_AndSoIsWhatWasDeleted() {
        var deleted = page("Captain Hale", chapter, changed: 80)
        deleted.deleted = Date(timeIntervalSince1970: 85)
        XCTAssertEqual(outline([page("Mara", character, changed: 30), deleted]), ["Character: Mara"])
        XCTAssertEqual(WorldContents(pages: [], schema: schema).sections, [])
    }

    func testChangedAtTheSameMomentTheyKeepTheOrderTheyCameIn() {
        let pages = [page("Jory", character, changed: 10), page("Breakwater", place, changed: 10),
                     page("Mara", character, changed: 10), page("Chapter One", chapter, changed: 10)]
        // The kinds in the schema's order; the pages as the library has them.
        XCTAssertEqual(outline(pages), ["Character: Jory, Mara", "Place: Breakwater", "Chapter: Chapter One"])
    }
}
