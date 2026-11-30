import Foundation
import Observation
import SwiftUI
import WriterCore

/// Where the author is in the app, kept in one place (docs/design.md, The two leaves): views
/// move him by asking the router, never by changing what a leaf shows themselves. One for the
/// app, made beside the library and the companion.
///
/// `place` says which leaf is in front where one shows at a time, Talk or World, and the pages
/// he has followed in World. It is kept for each world as it changes and brought back before
/// the first frame, so the app opens where he left off.
@MainActor @Observable
final class Router {
    var place: Place {
        didSet { if place != oldValue { keep() } }
    }
    /// The page being edited; any other is read (`EntryView`).
    var editing: UUID?
    /// Focus mode, and its controls revealed in it.
    var focus = false
    var focusControls = false
    /// A sheet over the leaves, asked for from the box or the conversation.
    enum Showing: String, Identifiable, Sendable {
        case changes, instructions
        var id: String { rawValue }
    }
    var showing: Showing?
    /// Counts what the box has sent: the conversation comes to its end at each.
    var sent = 0
    /// The page World was turned to for the words a message put there (the name over them
    /// tapped in the conversation, or the words landing beside it): where the page is read,
    /// those words are brought into view (`EntryView`), which takes this back.
    var revealing: UUID?
    /// A drawer is out (docs/design.md, The two leaves): all his pages from the left, all his
    /// conversations from the right. One at a time.
    enum Drawer: Sendable { case pages, conversations }
    var drawer: Drawer? {
        // Only where it changes: every row of both drawers reads it, and set at every turn of a
        // drawer it had them all drawn again as the card began to shrink (Kevin, 2026-11-29:
        // "There's some lag when it zooms out when opening the drawer").
        didSet { if drawer != oldValue, selecting { selecting = false } }
    }
    /// Rows of the drawer that's out being chosen, to delete them together (Select, in the
    /// column): a row's swipe fought the drawer's own (Kevin, 2026-11-29: "We can't have the
    /// delete swipe in the menu anymore because it fights the gesture"). Put away with it.
    var selecting = false {
        didSet { if !selecting, !chosen.isEmpty { chosen = [] } }
    }
    /// The rows chosen: pages or conversations, by id.
    var chosen: Set<UUID> = []
    /// The chosen conversations are to be deleted, once he says so (`ConversationsDrawer`).
    var deletingChosen = false

    /// Chooses `id`, or unchooses it.
    func choose(_ id: UUID) {
        if chosen.contains(id) { chosen.remove(id) } else { chosen.insert(id) }
    }

    /// The world `place` is kept under; nil in a scene, which keeps nothing.
    private var world: String?

    /// The page World shows, whichever leaf is in front.
    var page: UUID? { place.pageShown }

    /// The world's conversation: nil until it has been found (`enter`).
    var conversation: UUID? {
        guard case .conversation(let id)? = place.talk.last else { return nil }
        return id
    }

    /// Where the app opens (`LaunchStart`): where he left off in the world last open, or what
    /// a scene shows (the library opens the same page, `LaunchScene.open(in:)`).
    init(start: LaunchStart = .current) {
        if let place = start.place {
            self.place = place
        } else {
            let world = UserDefaults.standard.string(forKey: Self.openWorldKey)
            self.world = world
            self.place = Self.kept(for: world)
        }
        editing = start.mode == .read ? nil : place.pageShown
        focus = start.mode == .focus
    }

    // MARK: Moving

    /// Turns to `page` from outside World: what his words did in the conversation, a name the
    /// box found, a result from outside the app: the one screen on World's trail. With `atWords`,
    /// it is turned to for the words a message put there, and is read at them (`revealing`).
    func show(page: UUID, atWords: Bool = false) {
        drawer = nil
        if page != self.page { editing = nil }
        place.reveal(page: page)
        if atWords, editing == nil { revealing = page }
    }

    /// World turns to `page` beside the conversation, where both leaves are in view: the page
    /// his words just went to, at those words. Talk stays the leaf in front, so folding the Duo
    /// still shows the conversation; a page being edited is left alone.
    func showBeside(page: UUID) {
        guard editing == nil, !focus else { return }
        if page != self.page { place.world = [.page(page)] }
        revealing = page
    }

    /// Follows a name to its page from within World: Back retraces the way.
    func follow(to page: UUID) {
        if page != self.page { editing = nil }
        place.follow(to: page)
    }

    /// Turns World to one of its own screens (Connections, Recently Deleted).
    func open(_ route: Place.WorldRoute) {
        editing = nil
        place.open(route)
    }

    /// Turns to one of World's own screens chosen from all his pages: a new trail, its Back
    /// the drawer again (as `show(page:)` is for a page).
    func begin(at route: Place.WorldRoute) {
        editing = nil
        place.world = [route]
        turn(to: .world)
    }

    /// Back the way he came in World. With nothing left, `Leaves` opens some page.
    func back() {
        editing = nil
        place.back()
    }

    /// The leaf in front where one shows at a time.
    func turn(to leaf: Place.Tab) {
        drawer = nil
        place.tab = leaf
    }

    /// Opens what was chosen in a drawer (`change`) at once, under the card while the drawer is
    /// still out, and puts the drawer away on the next turn of the run loop, with `animation`:
    /// what it opens is made before the card moves, never as it does. (Made as the card began to
    /// come home, a page held the display for up to 52 ms, three to six frames, mid-slide: the
    /// phone's FRAMES lines, 2026-11-29.)
    func fromDrawer(_ change: () -> Void, animation: Animation?) {
        let out = drawer
        change()
        drawer = out
        DispatchQueue.main.async { [self] in withAnimation(animation) { drawer = nil } }
    }

    /// Opens `drawer`, or closes it where it's out.
    func toggle(_ drawer: Drawer) {
        self.drawer = self.drawer == drawer ? nil : drawer
    }

    /// Talk shows the world's conversation `id`, in front, the drawers closed: one
    /// chosen from it, or a new one (a new id, which is a conversation once something is said).
    func open(conversation id: UUID) {
        drawer = nil
        place.talk = [.conversation(id)]
        place.tab = .talk
    }

    // MARK: The world

    /// `id` is the world open: where he left off in it is brought back (it already is, when
    /// it's the world the app opened in), what that names that is gone since is dropped, and
    /// Talk shows `conversation`.
    func enter(world id: UUID, conversation: UUID, hasPage: (UUID) -> Bool) {
        var now = place
        if let world, world != id.uuidString {
            self.world = id.uuidString
            now = Self.kept(for: id.uuidString)
            editing = nil
        } else if world == nil, keeps {
            world = id.uuidString   // the first world, opened on a first launch
        }
        now.talk = [.conversation(conversation)]
        now.prune(hasPage: hasPage, hasConversation: { _ in true })
        place = now
        if let editing, editing != page { self.editing = nil }
    }

    // MARK: Keeping it

    /// Whether the place is kept: not a scene's, which opens where it says each time.
    private var keeps: Bool { LaunchStart.current.place == nil }

    private static let openWorldKey = "openWorld"   // as `Library` keeps the world last open
    private static func key(_ world: String) -> String { "place." + world }

    private static func kept(for world: String?) -> Place {
        Place.restored(from: world.flatMap { UserDefaults.standard.data(forKey: key($0)) }, lastConversation: nil)
    }

    private func keep() {
        guard keeps, let world else { return }
        UserDefaults.standard.set(place.saved(), forKey: Self.key(world))
    }
}
