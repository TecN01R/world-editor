import XCTest
@testable import WriterCore

final class PlaceTests: XCTestCase {
    private let mara = UUID(), tamsin = UUID(), guild = UUID(), first = UUID(), second = UUID()

    func testItStartsAtTalksList() {
        let place = Place()
        XCTAssertEqual(place.tab, .talk)
        XCTAssertTrue(place.talk.isEmpty && place.world.isEmpty)
        XCTAssertNil(place.pageInFront)
        XCTAssertNil(place.conversationInFront)
    }

    func testAConversationIsOneScreenFromTheList() {
        var place = Place(tab: .world, world: [.page(mara)])
        place.show(conversation: first)
        XCTAssertEqual(place.tab, .talk)
        XCTAssertEqual(place.talk, [.conversation(first)])
        XCTAssertEqual(place.conversationInFront, first)
        // Another conversation takes its place; Back is still the list.
        place.show(conversation: second)
        XCTAssertEqual(place.talk, [.conversation(second)])
        // World's trail is as he left it.
        XCTAssertEqual(place.world, [.page(mara)])
    }

    func testFollowingNamesLeavesATrailBackTheWayHeCame() {
        var place = Place(tab: .world)
        place.follow(to: mara)
        place.follow(to: tamsin)
        place.follow(to: guild)
        place.follow(to: mara)   // round again: it's a trail, not a set
        XCTAssertEqual(place.world, [.page(mara), .page(tamsin), .page(guild), .page(mara)])
        XCTAssertEqual(place.pageInFront, mara)
        // A page's link to itself goes nowhere.
        place.follow(to: mara)
        XCTAssertEqual(place.world.count, 4)
    }

    func testThePageInFrontIsOnlyAPageInWorld() {
        var place = Place(tab: .world, world: [.page(mara), .connections])
        XCTAssertNil(place.pageInFront)   // Connections is in front
        place.world.removeLast()
        XCTAssertEqual(place.pageInFront, mara)
        place.tab = .talk
        XCTAssertNil(place.pageInFront)   // Talk is in front; World keeps its trail
        XCTAssertEqual(place.world, [.page(mara)])
    }

    func testWorldsOwnScreensOpenOnceFromWhereverHeIs() {
        var place = Place(tab: .talk, talk: [.conversation(first)])
        place.open(.connections)
        place.open(.connections)
        XCTAssertEqual(place.tab, .world)
        XCTAssertEqual(place.world, [.connections])
        place.open(.recentlyDeleted)
        XCTAssertEqual(place.world, [.connections, .recentlyDeleted])
        XCTAssertEqual(place.talk, [.conversation(first)])
    }

    func testAResultFromOutsideTheAppIsOneScreenFromTheFrontPage() {
        var place = Place(tab: .talk, talk: [.conversation(first)], world: [.page(tamsin), .page(guild)])
        place.reveal(page: mara)
        XCTAssertEqual(place.tab, .world)
        XCTAssertEqual(place.world, [.page(mara)])
    }

    func testATrailKeepsItsNewestScreens() {
        var place = Place(tab: .world)
        let pages = (0..<Place.longestTrail + 5).map { _ in UUID() }
        for page in pages { place.follow(to: page) }
        XCTAssertEqual(place.world.count, Place.longestTrail)
        XCTAssertEqual(place.world.first, .page(pages[5]))
        XCTAssertEqual(place.pageInFront, pages.last)
    }

    func testWhatWasDeletedIsntGoneBackTo() {
        var place = Place(tab: .world, talk: [.conversation(first)],
                          world: [.page(mara), .page(tamsin), .connections, .page(mara), .page(guild)])
        // Tamsin's page and the conversation are deleted.
        place.prune(hasPage: { $0 != self.tamsin }, hasConversation: { _ in false })
        XCTAssertEqual(place.talk, [])
        XCTAssertEqual(place.world, [.page(mara), .connections, .page(mara), .page(guild)])
        // Deleting what stood between two visits to one page leaves it once.
        place = Place(tab: .world, world: [.page(mara), .page(tamsin), .page(mara)])
        place.prune(hasPage: { $0 != self.tamsin }, hasConversation: { _ in true })
        XCTAssertEqual(place.world, [.page(mara)])
        // Nothing deleted: nothing changes.
        let before = Place(tab: .world, talk: [.conversation(first)], world: [.page(mara), .recentlyDeleted])
        place = before
        place.prune(hasPage: { _ in true }, hasConversation: { _ in true })
        XCTAssertEqual(place, before)
    }

    func testItComesBackAsItWasSaved() throws {
        let place = Place(tab: .world, talk: [.conversation(first)], world: [.page(mara), .connections, .page(guild), .recentlyDeleted])
        let saved = try XCTUnwrap(place.saved())
        XCTAssertEqual(Place.restored(from: saved, lastConversation: second), place)
    }

    func testWithNothingSavedItOpensWhereTheAppUsedTo() {
        XCTAssertEqual(Place.restored(from: nil, lastConversation: first), Place(tab: .talk, talk: [.conversation(first)]))
        XCTAssertEqual(Place.restored(from: nil, lastConversation: nil), Place())
        // What can't be read is as good as nothing.
        XCTAssertEqual(Place.restored(from: Data("not a place".utf8), lastConversation: first),
                       Place(tab: .talk, talk: [.conversation(first)]))
        XCTAssertEqual(Place.restored(from: Data(#"{"tab":"elsewhere","talk":[],"world":[]}"#.utf8), lastConversation: nil), Place())
    }

    func testASavedTrailLongerThanATrailMayBeIsCutToItsNewest() throws {
        let pages = (0..<Place.longestTrail + 3).map { _ in UUID() }
        let long = Place(tab: .world, world: pages.map { .page($0) })
        let restored = Place.restored(from: try XCTUnwrap(long.saved()), lastConversation: nil)
        XCTAssertEqual(restored.world.count, Place.longestTrail)
        XCTAssertEqual(restored.pageInFront, pages.last)
    }
}
