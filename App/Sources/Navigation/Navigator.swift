import Foundation
import Observation
import SwiftUI
import WriterCore

/// Where the author is, and what's shown over it for a time (docs/design.md, The shell). The
/// place itself is WriterCore's `Navigation`, changed only through its intent methods and kept per
/// world; this adds what isn't a place to come back to: Edit, Focus mode, a sheet, a sent
/// message's scroll, the sidebar folded open. The only code that changes `navigation`.
@MainActor @Observable
final class Navigator {
    /// What's open, what's pushed over it and what's beside it; saved for the world as it changes.
    private(set) var navigation: Navigation {
        didSet { if navigation != oldValue { keep() } }
    }

    /// The page in Edit mode: the keyboard on it, where he tapped.
    var editing: UUID?
    /// Focus mode, over everything (docs/focus-mode.md).
    var focus = false
    /// Focus mode's controls showing (on entering and on a tap, then fading).
    var focusControls = false

    /// A sheet over everything: Changes, or the companion's instructions.
    enum Showing: String, Identifiable, Sendable {
        case changes, instructions
        var id: String { rawValue }
    }
    var showing: Showing?
    /// Counts messages sent, so the conversation comes to its end on each.
    var sent = 0
    /// A page opened at the words a message put there, to be brought into view once.
    var revealing: UUID?
    /// Folded, the sidebar is in front (the split view's own compact column).
    var sidebarInFront = false
    /// The Duo is folded: what's beside a conversation takes the whole display (set by `AppShell`).
    var folded = false
    /// A message the search found, to be brought into view and marked once its conversation
    /// opens (Kevin, 2026-11-30: "Jump to message?").
    var revealingMessage: UUID?

    /// The world the place is kept for.
    private var world: String?

    init(start: LaunchStart = .current) {
        if let navigation = start.navigation {
            self.navigation = navigation
        } else {
            let world = UserDefaults.standard.string(forKey: Self.openWorldKey)
            self.world = world
            self.navigation = Self.kept(for: world)
        }
        editing = start.mode == .read ? nil : page
        focus = start.mode == .focus
    }

    // MARK: Where he is

    var space: Navigation.Space? { navigation.space }
    var conversation: UUID? { navigation.conversation }
    /// The page he's looking at: the one beside the conversation, or the one in front of the
    /// detail. Only ever one shows; it's the library's open page (`Library.selection`).
    var page: UUID? { navigation.pageBeside ?? navigation.pageInFront }

    /// The screens pushed over the space, for the detail's navigation stack.
    var path: [Navigation.Route] {
        get { navigation.path }
        set {
            editing = nil
            while navigation.path.count > newValue.count, navigation.back() {}
            for route in newValue.dropFirst(navigation.path.count) { navigation.push(route) }
        }
    }

    /// The pages followed beside the conversation after its first, for the inspector's stack.
    var besideTrail: [UUID] {
        get {
            guard case .pages(let trail)? = navigation.beside else { return [] }
            return Array(trail.dropFirst())
        }
        set {
            editing = nil
            while besideTrail.count > newValue.count, navigation.backBeside() {}
            for page in newValue.dropFirst(besideTrail.count) { navigation.followBeside(to: page) }
        }
    }

    /// Whether a page is beside the conversation.
    var besideShown: Bool {
        get { navigation.beside != nil }
        set { if !newValue { closeBeside() } }
    }

    /// The kind Pages shows, nil for All.
    var kind: UUID? {
        get { navigation.kind }
        set { navigation.kind = newValue }
    }

    // MARK: Moving

    /// Opens a conversation, Pages or Connections from the sidebar.
    func open(_ space: Navigation.Space) {
        editing = nil
        // (Folded, the sidebar's list shows what was chosen itself: moving the split view as
        // well, the two collided, and the screen shown never heard it had appeared.)
        navigation.open(space)
    }

    /// Opens a conversation the search found, at the message it was found in: one of the world's,
    /// or a page's own (`page`), pushed over its page (`talk(about:)`).
    func open(conversation id: UUID, ofPage page: UUID?, at message: UUID?) {
        let already = page == nil ? navigation.conversation == id : navigation.talkingAbout == page
        revealingMessage = message
        if let page {
            open(.pages)
            push(.page(page))
            talk(about: page)
        } else {
            open(.conversation(id))
        }
        // Folded, choosing it moves the split view only when what's open changes.
        if already { sidebarInFront = false }
    }

    /// Pushes a screen over the space: a card's page, Recently Deleted.
    func push(_ route: Navigation.Route) {
        editing = nil
        navigation.push(route)
    }

    /// A page named in the conversation, opened beside it; at the words a message put there.
    func show(page: UUID, atWords: Bool = false) {
        if page != self.page { editing = nil }
        navigation.openBeside(page: page)
        if atWords { revealing = page }
    }

    /// Opens a page from outside the app (Spotlight): pushed over what's open, nothing beside.
    func reveal(page: UUID) {
        editing = nil
        sidebarInFront = false
        navigation.closeBeside()
        navigation.push(.page(page))
    }

    /// A name followed in a page: on in the same place, so Back retraces it.
    func follow(to page: UUID) {
        if page != self.page { editing = nil }
        if navigation.pageBeside != nil { navigation.followBeside(to: page) } else { navigation.push(.page(page)) }
    }

    func back() {
        editing = nil
        navigation.back()
    }

    /// The page beside the conversation, in the conversation's place.
    func expand() { navigation.expand() }

    /// The page's own conversation, pushed, with the page beside it. Folded, where the page
    /// would cover the conversation he asked for, the conversation alone; Back is the page.
    func talk(about page: UUID) {
        editing = nil
        navigation.talk(about: page)
        if folded { navigation.closeBeside() }
    }

    func closeBeside() {
        if navigation.pageBeside == editing { editing = nil }
        navigation.closeBeside()
    }

    /// Drops what's been deleted from where he is (`Navigation.prune`).
    func prune(hasPage: (UUID) -> Bool, hasConversation: (UUID) -> Bool) {
        navigation.prune(hasPage: hasPage, hasConversation: hasConversation)
        if let editing, editing != page { self.editing = nil }
    }

    // MARK: The world

    /// A world opened: its own place, kept, with what it names checked against it. With no
    /// conversation open, `conversation`, the one he was last in or a new one.
    func enter(world id: UUID, conversation: UUID, hasPage: (UUID) -> Bool, hasConversation: (UUID) -> Bool) {
        var now = navigation
        if let world, world != id.uuidString {
            self.world = id.uuidString
            now = Self.kept(for: id.uuidString)
            editing = nil
        } else if world == nil, keeps {
            world = id.uuidString   // the first world, opened on a first launch
        }
        now.prune(hasPage: hasPage, hasConversation: hasConversation)
        if now.space == nil { now.space = .conversation(conversation) }   // what's beside it kept (a scene's)
        navigation = now
        if let editing, editing != page { self.editing = nil }
    }

    // MARK: Keeping it

    /// A scene's place isn't kept: it would be where the app opened next time.
    private var keeps: Bool { LaunchStart.current.navigation == nil }

    private static let openWorldKey = "openWorld"   // as `Library` keeps the world last open
    private static func key(_ world: String) -> String { "navigation." + world }
    /// Where the two leaves kept their place, read once into the new shell's.
    private static func legacyKey(_ world: String) -> String { "place." + world }

    private static func kept(for world: String?) -> Navigation {
        let defaults = UserDefaults.standard
        return Navigation.restored(from: world.flatMap { defaults.data(forKey: key($0)) },
                                   legacy: world.flatMap { defaults.data(forKey: legacyKey($0)) },
                                   lastConversation: nil)
    }

    private func keep() {
        guard keeps, let world else { return }
        UserDefaults.standard.set(navigation.saved(), forKey: Self.key(world))
    }
}
