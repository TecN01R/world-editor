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

    /// A page named in the conversation opens beside it, one at a time: a name followed there
    /// takes its place, as Claude's artifact panel shows one artifact.
    func testThePageBesideIsOneAtATime() {
        var nav = Navigation(space: .conversation(talk))
        nav.openBeside(page: mara)
        nav.openBeside(page: tamsin)
        XCTAssertEqual(nav.beside, .pages([tamsin]))
        XCTAssertEqual(nav.pageBeside, tamsin)
        XCTAssertEqual(nav.path, [])
    }

    /// Expand puts the page beside in the conversation's place; a trail an earlier version kept
    /// comes with it.
    func testExpandMovesThePageIntoTheDetail() {
        var nav = Navigation(space: .conversation(talk), beside: .pages([mara, tamsin]))
        nav.expand()
        XCTAssertNil(nav.beside)
        XCTAssertEqual(nav.path, [.page(mara), .page(tamsin)])
        XCTAssertEqual(nav.conversation, talk)
    }

    /// Folded, a page opened from a conversation stays, to cover it as Claude's artifact does,
    /// and a page's own conversation is left alone, Back returning to the page.
    func testFolding() {
        var chat = Navigation(space: .conversation(talk))
        chat.openBeside(page: mara)
        chat.fold()
        XCTAssertEqual(chat.beside, .pages([mara]))
        XCTAssertEqual(chat.path, [])

        var pages = Navigation(space: .pages)
        pages.push(.page(tamsin))
        pages.talk(about: tamsin)
        pages.fold()
        XCTAssertNil(pages.beside)
        XCTAssertEqual(pages.path, [.page(tamsin), .talk(about: tamsin)])

        var talking = pages
        talking.openBeside(page: corwen)   // a name in the page's conversation
        talking.fold()
        XCTAssertEqual(talking.beside, .pages([corwen]))
        XCTAssertEqual(talking.path, [.page(tamsin), .talk(about: tamsin)])

        var nothing = Navigation(space: .pages)
        nothing.fold()
        XCTAssertEqual(nothing, Navigation(space: .pages))
    }

    /// A page's own conversation is pushed, with the page beside it, as Claude has an artifact
    /// beside its chat. Back from it to the page takes the page beside with it; back to a world
    /// conversation that had the page beside it keeps it.
    func testTalkingAboutAPage() {
        var pages = Navigation(space: .pages)
        pages.push(.page(tamsin))
        pages.talk(about: tamsin)
        XCTAssertEqual(pages.path, [.page(tamsin), .talk(about: tamsin)])
        XCTAssertEqual(pages.talkingAbout, tamsin)
        XCTAssertEqual(pages.pageBeside, tamsin)
        pages.talk(about: tamsin)   // once
        XCTAssertEqual(pages.path.count, 2)
        pages.back()
        XCTAssertNil(pages.beside)
        XCTAssertEqual(pages.pageInFront, tamsin)

        var chat = Navigation(space: .conversation(talk))
        chat.openBeside(page: mara)
        chat.talk(about: mara)
        XCTAssertEqual(chat.path, [.talk(about: mara)])
        chat.back()
        XCTAssertEqual(chat.pageBeside, mara)
    }

    func testTrailsAreCapped() {
        var nav = Navigation(space: .pages)
        for _ in 0..<(Navigation.longestTrail + 5) { nav.push(.page(UUID())) }
        XCTAssertEqual(nav.path.count, Navigation.longestTrail)
    }

    /// Deleted pages leave the trails, which close up; a deleted conversation empties the space.
    func testPrune() {
        var nav = Navigation(space: .conversation(talk), path: [.page(mara), .page(tamsin), .page(mara), .talk(about: tamsin)],
                             beside: .pages([tamsin, mara]))
        nav.prune(hasPage: { $0 != tamsin }, hasConversation: { _ in true })
        XCTAssertEqual(nav.path, [.page(mara)])
        XCTAssertEqual(nav.beside, .pages([mara]))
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
        let about = Navigation(space: .pages, path: [.page(mara), .talk(about: mara)], beside: .pages([mara]))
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
