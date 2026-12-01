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

    /// A name followed in the page beside opens its page full, with the conversation behind it,
    /// not the page that was only looked at; in a page, on from it.
    func testFollowingANameBesideOpensItFull() {
        var chat = Navigation(space: .conversation(talk))
        chat.openBeside(page: mara)
        chat.follow(to: tamsin)
        XCTAssertNil(chat.beside)
        XCTAssertEqual(chat.path, [.page(tamsin)])
        chat.back()
        XCTAssertEqual(chat, Navigation(space: .conversation(talk)))

        var own = Navigation(space: .pages)
        own.push(.page(mara))
        own.talk(about: mara)
        own.follow(to: tamsin)
        XCTAssertNil(own.beside)
        XCTAssertEqual(own.path, [.page(mara), .talk(about: mara), .page(tamsin)])

        var page = Navigation(space: .pages)
        page.push(.page(mara))
        page.follow(to: tamsin)
        XCTAssertEqual(page.path, [.page(mara), .page(tamsin)])
    }

    /// A page already behind him is gone back to, not stacked again.
    func testAPageIsNeverStackedTwice() {
        var nav = Navigation(space: .conversation(talk))
        nav.push(.page(mara))
        nav.push(.page(tamsin))
        nav.push(.page(tamsin))   // its link to itself
        XCTAssertEqual(nav.path, [.page(mara), .page(tamsin)])
        nav.push(.page(corwen))
        nav.push(.page(mara))     // back to the first
        XCTAssertEqual(nav.path, [.page(mara)])
        nav.talk(about: mara)
        nav.push(.page(tamsin))
        nav.talk(about: mara)     // back to its conversation
        XCTAssertEqual(nav.path, [.page(mara), .talk(about: mara)])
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
}
