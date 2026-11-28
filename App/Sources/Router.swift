import Foundation
import Observation
import WriterCore

/// Where the author is in the app and what's shown over it, kept in one place (docs/design.md,
/// Places and movement): views move him by asking the router, never by changing what a screen
/// shows themselves. One for the app, made beside the library and the companion.
///
/// For now it drives the old shell (`RootView`): the drawer beside the world's conversation, its
/// Connections or its Pages, or a page opened from one of them, one page at a time, Back going to
/// the screen it was opened from. In `place`, the conversation is Talk's; Connections is World's,
/// at the base of its trail; Pages is World's front page.
@MainActor @Observable
final class Router {
    /// Which place is in front, and the trail in each. Talk keeps its conversation while World
    /// is in front.
    var place = Place()
    /// A page opened from the conversation, shown over it; Back goes back to the conversation.
    var peek: UUID?
    /// The page being edited; any other opens to be read, as a wiki entry (`EntryView`).
    var editing: UUID?
    /// Focus mode, and its controls revealed in it.
    var focus = false
    var focusControls = false

    /// The page shown: one peeked from the conversation, else the page in front in World.
    var pageShown: UUID? { peek ?? place.pageInFront }

    /// The world conversation Talk shows, in front or not: nil until the world's has been found
    /// (`setConversation`; a new one has its id before anything's said).
    var conversation: UUID? {
        guard case .conversation(let id)? = place.talk.last else { return nil }
        return id
    }

    /// Where the app opens (`LaunchStart`): on a normal launch, the conversation; in a scene, the
    /// screen and page it shows (the library opens the same page, `LaunchScene.open(in:)`).
    init(start: LaunchStart = .current) {
        // Restoring the world's saved place (`Place.restored`) goes here; until then it opens as before.
        switch start.screen {
        case .conversation: place = Place(tab: .talk)
        case .connections: place = Place(tab: .world, world: [.connections])
        case .pages: place = Place(tab: .world)
        }
        if let page = start.page { open(page: page) }
        editing = start.mode == .read ? nil : start.page
        focus = start.mode == .focus
    }

    // MARK: Pages

    /// Opens `page` from where the author is: from Talk, over the conversation; from World, as its
    /// screen in front.
    func open(page: UUID) {
        switch place.tab {
        case .talk:
            peek = page
        case .world:
            // The old shell shows one page at a time: one opened from a page takes its place, and
            // Back goes to the screen under both. With World's own stack, this line goes and the
            // page is pushed, Back retracing the trail.
            if place.pageInFront != nil { place.world.removeLast() }
            place.follow(to: page)
        }
    }

    /// Back from the page shown to the screen it was opened from.
    func closePage() {
        if peek != nil {
            peek = nil
        } else if place.pageInFront != nil {
            place.world.removeLast()
        }
    }

    /// `page` shown, or no page: what the pages list's selection and the library's own changes
    /// to its open page ask for.
    func showPage(_ page: UUID?) {
        if let page { open(page: page) } else { closePage() }
    }

    // MARK: Screens

    /// The world's conversation in front, leaving the page shown: `id`, else the one Talk holds.
    func showConversation(_ id: UUID? = nil) {
        closePage()
        if let id { place.show(conversation: id) } else { place.tab = .talk }
    }

    /// A new world conversation in front, in place of the one open (which stays in the drawer).
    func newConversation() {
        showConversation(UUID())
    }

    /// The world's Pages in front, leaving the page shown.
    func showPages() {
        closePage()
        place.tab = .world
        place.world = []
    }

    /// The world's Connections in front, leaving the page shown.
    func showConnections() {
        closePage()
        place.tab = .world
        place.world = [.connections]
    }

    /// The conversation Talk shows, without bringing Talk in front: the one a world opens in.
    func setConversation(_ id: UUID) {
        place.talk = [.conversation(id)]
    }
}
