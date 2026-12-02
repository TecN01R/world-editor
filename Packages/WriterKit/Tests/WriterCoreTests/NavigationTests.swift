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
        XCTAssertEqual(nav.pageBeside, tamsin)
        XCTAssertEqual(nav.path, [])
    }

    /// Expand (Edit, in the page beside) puts the page in the conversation's place.
    func testExpandMovesThePageIntoTheDetail() {
        var nav = Navigation(space: .conversation(talk), pageBeside: mara)
        nav.expand()
        XCTAssertNil(nav.pageBeside)
        XCTAssertEqual(nav.path, [.page(mara)])
        XCTAssertEqual(nav.conversation, talk)
    }

    /// Folded, a page opened from a conversation stays, to cover it as Claude's artifact does;
    /// a page's conversation beside it becomes the screen over it, and beside it again unfolded.
    func testFoldingAndUnfolding() {
        var chat = Navigation(space: .conversation(talk))
        chat.openBeside(page: mara)
        chat.fold()
        XCTAssertEqual(chat.pageBeside, mara)
        XCTAssertEqual(chat.path, [])
        chat.unfold()
        XCTAssertEqual(chat.pageBeside, mara)

        var pages = Navigation(space: .pages)
        pages.push(.page(tamsin))
        pages.talk(about: tamsin, beside: true)
        pages.fold()
        XCTAssertNil(pages.talkBeside)
        XCTAssertEqual(pages.path, [.page(tamsin), .talk(about: tamsin)])
        XCTAssertEqual(pages.talkingAbout, tamsin)
        pages.unfold()
        XCTAssertEqual(pages.talkBeside, tamsin)
        XCTAssertEqual(pages.path, [.page(tamsin)])

        var nothing = Navigation(space: .pages)
        nothing.fold()
        nothing.unfold()
        XCTAssertEqual(nothing, Navigation(space: .pages))
    }

    /// Unfolded, a page's own conversation opens beside the page, which stays in front (Kevin,
    /// 2026-12-02: "on the page the page is primary and the conversation is the sheet"); folded,
    /// it's pushed over the page. Beside, it goes when the page is left.
    func testTalkingAboutAPage() {
        var beside = Navigation(space: .pages)
        beside.push(.page(tamsin))
        beside.talk(about: tamsin, beside: true)
        XCTAssertEqual(beside.path, [.page(tamsin)])
        XCTAssertEqual(beside.talkBeside, tamsin)
        XCTAssertEqual(beside.talkingAbout, tamsin)
        XCTAssertNil(beside.talkInFront)
        beside.closeBeside()
        XCTAssertNil(beside.talkingAbout)
        XCTAssertEqual(beside.pageInFront, tamsin)

        beside.talk(about: tamsin, beside: true)
        beside.follow(to: mara)          // a name in the page: on to it, the conversation left
        XCTAssertNil(beside.talkBeside)
        XCTAssertEqual(beside.path, [.page(tamsin), .page(mara)])
        beside.talk(about: mara, beside: true)
        beside.back()
        XCTAssertNil(beside.talkBeside)
        XCTAssertEqual(beside.pageInFront, tamsin)

        var pushed = Navigation(space: .pages)
        pushed.push(.page(tamsin))
        pushed.talk(about: tamsin, beside: false)
        XCTAssertEqual(pushed.path, [.page(tamsin), .talk(about: tamsin)])
        XCTAssertEqual(pushed.talkInFront, tamsin)
        XCTAssertNil(pushed.talkBeside)
        pushed.talk(about: tamsin, beside: false)   // once
        XCTAssertEqual(pushed.path.count, 2)
        pushed.openBeside(page: corwen)             // a name in it: beside (folded, over it)
        pushed.back()
        XCTAssertNil(pushed.pageBeside)
        XCTAssertEqual(pushed.pageInFront, tamsin)

        // A page beside a conversation and a page's conversation are never both beside.
        var chat = Navigation(space: .conversation(talk))
        chat.openBeside(page: mara)
        chat.talk(about: mara, beside: true)   // the page isn't in front: pushed
        XCTAssertEqual(chat.path, [.talk(about: mara)])
        chat.back()
        chat.push(.page(mara))
        chat.talk(about: mara, beside: true)
        chat.openBeside(page: tamsin)
        XCTAssertNil(chat.talkBeside)
        XCTAssertEqual(chat.pageBeside, tamsin)
    }

    /// A name followed in the page beside opens its page full, with the conversation behind it,
    /// not the page that was only looked at; in a page, on from it.
    func testFollowingANameBesideOpensItFull() {
        var chat = Navigation(space: .conversation(talk))
        chat.openBeside(page: mara)
        chat.follow(to: tamsin)
        XCTAssertNil(chat.pageBeside)
        XCTAssertEqual(chat.path, [.page(tamsin)])
        chat.back()
        XCTAssertEqual(chat, Navigation(space: .conversation(talk)))

        var own = Navigation(space: .pages)
        own.push(.page(mara))
        own.talk(about: mara, beside: false)
        own.follow(to: tamsin)
        XCTAssertNil(own.pageBeside)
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
        nav.talk(about: mara, beside: false)
        nav.push(.page(tamsin))
        nav.talk(about: mara, beside: false)     // back to its conversation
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
                             pageBeside: mara)
        nav.prune(hasPage: { $0 != tamsin }, hasConversation: { _ in true })
        XCTAssertEqual(nav.path, [.page(mara)])
        XCTAssertEqual(nav.pageBeside, mara)
        nav.talk(about: mara, beside: true)
        nav.prune(hasPage: { $0 != mara }, hasConversation: { _ in true })
        XCTAssertEqual(nav.path, [])
        XCTAssertNil(nav.pageBeside)
        XCTAssertNil(nav.talkBeside)
        nav.prune(hasPage: { _ in true }, hasConversation: { _ in false })
        XCTAssertNil(nav.space)
    }
}
