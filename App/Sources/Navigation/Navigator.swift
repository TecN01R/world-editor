import Foundation
import Observation
import SwiftUI
import WriterCore

/// Where the author is, and what's shown over it for a time (docs/design.md, The shell). The
/// place itself is WriterCore's `Navigation`, changed only through its intent methods; this adds
/// Edit, Focus mode, a sheet, a sent message's scroll, the sidebar folded open. None of it is
/// kept: the app opens in a new conversation each time (Kevin, 2026-12-01: "remove any logic that
/// remembers what page I was last on and always start me on a new conversation when I launch
/// the app"). The only code that changes `navigation`.
@MainActor @Observable
final class Navigator {
    /// What's open, what's pushed over it and what's beside it.
    private(set) var navigation: Navigation

    /// The page in Edit mode: the keyboard on it, where he tapped.
    var editing: UUID? {
        didSet { if editing != oldValue { writing = false } }   // until the new page's writing takes the keyboard
    }
    /// The writing of the page in Edit has the keyboard, not its title or a fact: Focus is
    /// offered (`PageEditor` keeps it).
    var writing = false
    /// A page opened by Edit in the page beside, for it to go into Edit as it opens, at the end
    /// of its writing (`PageScreen`).
    var editsAsItOpens: UUID?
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
    /// What Find in Conversation is looking for, marked in the messages while its bar is up.
    var findingText = ""
    /// Counts messages sent, so the conversation comes to its end on each.
    var sent = 0
    /// A page opened at the words a message put there, to be brought into view once.
    var revealing: UUID?
    /// Folded, the sidebar is in front (the split view's own compact column).
    var sidebarInFront = false
    /// The Duo is folded, where there's no room beside: a page's conversation beside it becomes
    /// the screen over it, and beside it again unfolded (`Navigation.fold`, `unfold`; set by
    /// `AppShell`).
    var folded = false {
        didSet { if folded { navigation.fold() } else { navigation.unfold() } }
    }
    /// A message the search found, to be brought into view and marked once its conversation
    /// opens (Kevin, 2026-11-30: "Jump to message?").
    var revealingMessage: UUID?

    /// The world he's in, once it has opened.
    private var entered: UUID?

    init() {
        let start = LaunchStart.current
        navigation = start.navigation ?? Navigation()   // a scene's screen; else nothing yet (`enter`)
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

    /// Whether a page is beside the conversation.
    var besideShown: Bool { navigation.pageBeside != nil }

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

    /// Recently Deleted, from the sidebar: over Pages, where its pages came from.
    func openRecentlyDeleted() {
        let already = navigation.space == .pages
        open(.pages)
        push(.recentlyDeleted)
        // Folded, choosing it moves the split view only when what's open changes.
        if already { sidebarInFront = false }
    }

    /// A page named in the conversation, opened beside it; at the words a message put there.
    func show(page: UUID, atWords: Bool = false) {
        if page != self.page { editing = nil }
        if navigation.talkBeside != nil {
            navigation.follow(to: page)   // from a page's conversation beside it: on to that page, in front
        } else {
            navigation.openBeside(page: page)
        }
        if atWords { revealing = page }
    }

    /// Opens a page from outside the app (Spotlight): pushed over what's open, nothing beside.
    func reveal(page: UUID) {
        editing = nil
        sidebarInFront = false
        navigation.closeBeside()
        navigation.push(.page(page))
    }

    /// A name followed in a page: on in the same place, so Back retraces it; from the page
    /// beside, full, the conversation behind it (`Navigation.follow`).
    func follow(to page: UUID) {
        if page != self.page { editing = nil }
        navigation.follow(to: page)
    }

    func back() {
        editing = nil
        navigation.back()
    }

    /// Edit, in the page beside the conversation: the page itself in the conversation's place,
    /// which goes into Edit as it opens (`editsAsItOpens`).
    func editBeside() {
        guard let page = navigation.pageBeside else { return }
        navigation.expand()
        editsAsItOpens = page
    }

    /// The page's own conversation: unfolded, beside the page, which stays in front; folded,
    /// pushed over it, Back returning to the page.
    func talk(about page: UUID) {
        editing = nil
        navigation.talk(about: page, beside: !folded)
    }

    func closeBeside() {
        if navigation.pageBeside == editing { editing = nil }
        navigation.closeBeside()
    }

    /// Drops the pages since deleted from where he is (`Navigation.prune`); a conversation deleted
    /// is the sidebar's to leave (`Sidebar.delete`).
    func prune(hasPage: (UUID) -> Bool) {
        navigation.prune(hasPage: hasPage, hasConversation: { _ in true })
        if let editing, editing != page { self.editing = nil }
    }

    // MARK: The world

    /// A world opened, at launch or switched to: `conversation`, a new one, with nothing over or
    /// beside it. (A scene's screen, set before the first frame, stays, checked against the world.)
    func enter(world id: UUID, conversation: UUID, hasPage: (UUID) -> Bool, hasConversation: (UUID) -> Bool) {
        var now = entered == nil || entered == id ? navigation : Navigation()
        entered = id
        now.prune(hasPage: hasPage, hasConversation: hasConversation)
        if now.space == nil { now.space = .conversation(conversation) }
        if folded { now.fold() } else { now.unfold() }
        navigation = now
        if let editing, editing != page { self.editing = nil }
    }
}
