import Foundation

/// Where the author is in the app (docs/design.md, The shell): what's open beside the sidebar
/// (a conversation, Pages or Connections), the screens pushed over it, and what's open beside it,
/// as Claude opens an artifact beside its chat: the page a conversation opened, or, unfolded, a
/// page's own conversation beside its page. What he came for is in front, on the left; what it
/// opened is beside it (Kevin, 2026-12-02: "The primary content should always be on the left or
/// full width when unfolded; so a conversation opening a preview is on the left whereas on the
/// page the page is primary and the conversation is the sheet"). Never kept: the app opens in a new
/// conversation each time (Kevin, 2026-12-01). Every change goes through the intent methods
/// below, whose rules are tested here rather than in the app.
///
/// What is shown over a page for a time (Edit, Focus mode) isn't a place to come back to and
/// isn't here.
public struct Navigation: Equatable, Sendable {
    /// What's open beside the sidebar.
    public enum Space: Hashable, Sendable {
        case conversation(UUID)
        case pages
        case connections
    }

    /// A screen pushed over the space.
    public enum Route: Hashable, Sendable {
        case page(UUID)
        case recentlyDeleted
        /// A page's own conversation.
        case talk(about: UUID)
    }

    public var space: Space?
    public var path: [Route]
    /// The page open beside the conversation, the one that goes with what he says: one at a
    /// time, as Claude's artifact panel shows one.
    public var pageBeside: UUID?
    /// The page whose own conversation is open beside it, unfolded: the page stays in front.
    /// Only ever the page in front's (`keepBesideTrue`). Folded, its conversation is a screen
    /// pushed over it (`Route.talk`).
    public private(set) var talkBeside: UUID?
    /// The kind Pages shows; nil for All.
    public var kind: UUID?

    public init(space: Space? = nil, path: [Route] = [], pageBeside: UUID? = nil, kind: UUID? = nil) {
        self.space = space
        self.path = path
        self.pageBeside = pageBeside
        self.kind = kind
    }

    /// The most screens a trail keeps: following names from page to page for an evening
    /// shouldn't leave hundreds of screens alive behind the one in front. The oldest go.
    public static let longestTrail = 40

    // MARK: Where he is

    /// The world conversation open, if a conversation is the space.
    public var conversation: UUID? {
        guard case .conversation(let id)? = space else { return nil }
        return id
    }

    /// The page in front in the detail: the last screen pushed, when that is a page.
    public var pageInFront: UUID? {
        guard case .page(let id)? = path.last else { return nil }
        return id
    }

    /// The page whose own conversation is the screen in front (folded).
    public var talkInFront: UUID? {
        guard case .talk(let page)? = path.last else { return nil }
        return page
    }

    /// The page whose own conversation is open: in front, or beside the page.
    public var talkingAbout: UUID? { talkInFront ?? talkBeside }

    // MARK: Moving

    /// Opens a conversation, Pages or Connections from the sidebar: nothing is pushed over it
    /// and nothing is beside it, as switching chats in Claude closes its artifact.
    public mutating func open(_ space: Space) {
        self.space = space
        path = []
        (pageBeside, talkBeside) = (nil, nil)
    }

    /// Pushes a screen over the space: a card's page, Recently Deleted, or a page a name in a
    /// page leads to. A screen already behind him is gone back to, not opened a second time, so
    /// two pages that name each other never grow the trail (Kevin, 2026-12-01: "I could be like
    /// 40 nested and I could see it be annoying"); the one in front already (a page's link to
    /// itself) stays as it is.
    public mutating func push(_ route: Route) {
        if let behind = path.firstIndex(of: route) {
            path.removeSubrange((behind + 1)...)
        } else {
            path.append(route)
            if path.count > Self.longestTrail { path.removeFirst(path.count - Self.longestTrail) }
        }
        keepBesideTrue()
    }

    /// Back from the screen in front of the space. False when nothing is pushed.
    @discardableResult public mutating func back() -> Bool {
        guard let last = path.popLast() else { return false }
        // Back from a page's conversation: a page it opened beside it goes with it.
        if case .talk = last { pageBeside = nil }
        keepBesideTrue()
        return true
    }

    /// A page named in the conversation (under his message, in a reply, in the page beside it)
    /// opened beside it, in place of the one there.
    public mutating func openBeside(page: UUID) {
        talkBeside = nil
        pageBeside = page
    }

    /// The page beside the conversation moved into the conversation's place, full; Back returns
    /// to the conversation.
    public mutating func expand() {
        guard let page = pageBeside else { return }
        pageBeside = nil
        push(.page(page))
    }

    /// A name followed: on in the same place, so Back retraces it. From the page beside the
    /// conversation, that page full, the conversation behind it: the preview only looked, so it
    /// isn't a step to go back through (Kevin, 2026-12-01: "it should go back to the conversation
    /// when I hit back not the entry from the preview I never maximized / edited").
    public mutating func follow(to page: UUID) {
        pageBeside = nil
        push(.page(page))
    }

    /// Opens `page`'s own conversation: `beside` the page, which stays in front (unfolded, with
    /// the page in front), or else pushed over it.
    public mutating func talk(about page: UUID, beside: Bool) {
        if beside, pageInFront == page {
            (pageBeside, talkBeside) = (nil, page)
        } else if talkInFront != page {
            push(.talk(about: page))
        }
    }

    /// Folded, there's no room beside: a page's conversation beside it becomes the screen over
    /// it, Back returning to the page. A page opened from a conversation stays, over it, as
    /// Claude's artifact does.
    public mutating func fold() {
        guard let page = talkBeside else { return }
        talkBeside = nil
        push(.talk(about: page))
    }

    /// Unfolded, a page's conversation over its page goes beside it, the page in front again.
    public mutating func unfold() {
        guard let page = talkInFront, path.dropLast().last == .page(page) else { return }
        path.removeLast()
        (pageBeside, talkBeside) = (nil, page)
    }

    public mutating func closeBeside() {
        (pageBeside, talkBeside) = (nil, nil)
    }

    // MARK: Keeping it true

    /// Drops what is no longer there: a conversation or a page since deleted. A deleted
    /// conversation leaves the space empty, for the app to open another; a trail closes up over
    /// a deleted page, and where that leaves the same screen twice running, once.
    public mutating func prune(hasPage: (UUID) -> Bool, hasConversation: (UUID) -> Bool) {
        if let conversation, !hasConversation(conversation) { (space, path, pageBeside, talkBeside) = (nil, [], nil, nil) }
        var kept: [Route] = []
        for route in path where Self.page(route).map(hasPage) != false && kept.last != route { kept.append(route) }
        path = kept
        if let page = pageBeside, !hasPage(page) { pageBeside = nil }
        keepBesideTrue()
    }

    /// A page's conversation is beside it only while that page is the one in front.
    private mutating func keepBesideTrue() {
        if let page = talkBeside, pageInFront != page { talkBeside = nil }
    }

    /// The page a screen is, or is about.
    private static func page(_ route: Route) -> UUID? {
        switch route {
        case .page(let id), .talk(let id): id
        case .recentlyDeleted: nil
        }
    }
}
