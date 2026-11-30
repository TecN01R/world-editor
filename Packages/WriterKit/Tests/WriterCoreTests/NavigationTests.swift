import Foundation
import XCTest
@testable import WriterCore

final class NavigationTests: XCTestCase {
    let talk = UUID(), mara = UUID(), tamsin = UUID(), corwen = UUID()

    /// Switching chats closes what was beside and pushed, as Claude's does.
    func testOpeningASpaceClearsWhatWasOverIt() {
        var nav = Navigation(space: .conversation(talk))
        nav.openBeside(page: mara)
        nav.open(.pages)
        nav.push(.page(tamsin))
        nav.open(.conversation(talk))
        XCTAssertEqual(nav, Navigation(space: .conversation(talk)))
    }

    /// A page named in the conversation opens beside it; names followed there are its own trail.
    func testThePageBesideKeepsItsOwnTrail() {
        var nav = Navigation(space: .conversation(talk))
        nav.openBeside(page: mara)
        nav.followBeside(to: tamsin)
        nav.followBeside(to: tamsin)   // a page's link to itself goes nowhere
        XCTAssertEqual(nav.beside, .pages([mara, tamsin]))
        XCTAssertEqual(nav.pageBeside, tamsin)
        XCTAssertTrue(nav.backBeside())
        XCTAssertFalse(nav.backBeside())
        XCTAssertEqual(nav.pageBeside, mara)
        XCTAssertEqual(nav.path, [])
    }

    /// Expand puts the page beside in the conversation's place, its trail with it.
    func testExpandMovesThePageIntoTheDetail() {
        var nav = Navigation(space: .conversation(talk))
        nav.openBeside(page: mara)
        nav.followBeside(to: tamsin)
        nav.expand()
        XCTAssertNil(nav.beside)
        XCTAssertEqual(nav.path, [.page(mara), .page(tamsin)])
        XCTAssertEqual(nav.conversation, talk)
    }

    /// A page's own conversation stands beside the page; from a page beside a conversation, the
    /// page is expanded first. Back from the page takes its conversation with it.
    func testTalkingAboutAPage() {
        var nav = Navigation(space: .conversation(talk))
        nav.openBeside(page: mara)
        nav.talk(about: mara)
        XCTAssertEqual(nav.path, [.page(mara)])
        XCTAssertEqual(nav.talkingAbout, mara)
        nav.back()
        XCTAssertNil(nav.beside)

        var pages = Navigation(space: .pages)
        pages.push(.page(tamsin))
        pages.talk(about: tamsin)
        XCTAssertEqual(pages.path, [.page(tamsin)])
        pages.push(.page(corwen))   // following a name from the page keeps its conversation…
        XCTAssertEqual(pages.talkingAbout, tamsin)
        pages.back()                // …and coming back to it too
        XCTAssertEqual(pages.talkingAbout, tamsin)
    }

    func testTrailsAreCapped() {
        var nav = Navigation(space: .pages)
        for _ in 0..<(Navigation.longestTrail + 5) { nav.push(.page(UUID())) }
        XCTAssertEqual(nav.path.count, Navigation.longestTrail)
    }

    /// Deleted pages leave the trails, which close up; a deleted conversation empties the space.
    func testPrune() {
        var nav = Navigation(space: .conversation(talk), path: [.page(mara), .page(tamsin), .page(mara)],
                             beside: .conversation(about: mara))
        nav.prune(hasPage: { $0 != tamsin }, hasConversation: { _ in true })
        XCTAssertEqual(nav.path, [.page(mara)])
        XCTAssertEqual(nav.talkingAbout, mara)
        nav.prune(hasPage: { $0 != mara }, hasConversation: { _ in true })
        XCTAssertEqual(nav.path, [])
        XCTAssertNil(nav.beside)
        nav.prune(hasPage: { _ in true }, hasConversation: { _ in false })
        XCTAssertNil(nav.space)
    }

    func testSavedFormRoundTripsAndIsWrittenOut() throws {
        let kind = UUID()
        let nav = Navigation(space: .conversation(talk), path: [.page(mara), .recentlyDeleted],
                             beside: .pages([tamsin]), kind: kind)
        XCTAssertEqual(Navigation.restored(from: nav.saved(), lastConversation: nil), nav)
        let json = try XCTUnwrap(String(data: XCTUnwrap(nav.saved()), encoding: .utf8))
        XCTAssertTrue(json.contains("\"recentlyDeleted\""))
        XCTAssertTrue(json.contains("{\"conversation\":\"\(talk.uuidString)\"}"))
        for space in [Navigation.Space.pages, .connections] {
            XCTAssertEqual(Navigation.restored(from: Navigation(space: space).saved(), lastConversation: nil).space, space)
        }
        let about = Navigation(space: .pages, path: [.page(mara)], beside: .conversation(about: mara))
        XCTAssertEqual(Navigation.restored(from: about.saved(), lastConversation: nil), about)
    }

    /// A later version's screens are left out and the rest kept.
    func testUnknownPartsAreLeftOut() {
        let saved = Data("""
        {"space": "somethingNew", "path": [{"page": "\(mara.uuidString)"}, "somethingNew"], "beside": {"later": 1}}
        """.utf8)
        let nav = Navigation.restored(from: saved, lastConversation: talk)
        XCTAssertNil(nav.space)
        XCTAssertEqual(nav.path, [.page(mara)])
        XCTAssertNil(nav.beside)
    }

    /// The two leaves' saved place becomes its conversation, with the page World showed pushed over it.
    func testReadsTheTwoLeavesPlace() {
        let world = Place(tab: .world, talk: [.conversation(talk)], world: [.connections, .page(mara)]).saved()
        XCTAssertEqual(Navigation.restored(from: nil, legacy: world, lastConversation: nil),
                       Navigation(space: .conversation(talk), path: [.page(mara)]))
        let talking = Place(tab: .talk, talk: [.conversation(talk)], world: [.page(mara)]).saved()
        XCTAssertEqual(Navigation.restored(from: nil, legacy: talking, lastConversation: nil),
                       Navigation(space: .conversation(talk)))
        XCTAssertEqual(Navigation.restored(from: nil, legacy: nil, lastConversation: corwen),
                       Navigation(space: .conversation(corwen)))
    }
}
