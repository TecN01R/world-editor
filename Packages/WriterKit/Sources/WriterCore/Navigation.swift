import Foundation

/// Where the author is in the app (docs/design.md, The shell): what's open beside the sidebar
/// (a conversation, Pages or Connections), the screens pushed over it, and the page open beside
/// a conversation, as Claude opens an artifact beside its chat: one of the world's conversations,
/// or a page's own, pushed, with that page beside it. Never kept: the app opens in a new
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

    /// The page open beside a conversation. One at a time, as Claude's artifact panel shows one;
    /// a trail of several is still read from what an earlier version kept.
    public enum Beside: Hashable, Sendable {
        case pages([UUID])
    }

    public var space: Space?
    public var path: [Route]
    public var beside: Beside?
    /// The kind Pages shows; nil for All.
    public var kind: UUID?

    public init(space: Space? = nil, path: [Route] = [], beside: Beside? = nil, kind: UUID? = nil) {
        self.space = space
        self.path = path
        self.beside = beside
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

    /// The page open beside the conversation: the one that goes with what he says.
    public var pageBeside: UUID? {
        guard case .pages(let trail)? = beside else { return nil }
        return trail.last
    }

    /// The page whose own conversation is in front.
    public var talkingAbout: UUID? {
        guard case .talk(let page)? = path.last else { return nil }
        return page
    }

    // MARK: Moving

    /// Opens a conversation, Pages or Connections from the sidebar: nothing is pushed over it
    /// and nothing is beside it, as switching chats in Claude closes its artifact.
    public mutating func open(_ space: Space) {
        self.space = space
        path = []
        beside = nil
    }

    /// Pushes a screen over the space: a card's page, Recently Deleted, or a page a name in a
    /// page leads to. A screen already behind him is gone back to, not opened a second time, so
    /// two pages that name each other never grow the trail (Kevin, 2026-12-01: "I could be like
    /// 40 nested and I could see it be annoying"); the one in front already (a page's link to
    /// itself) stays as it is.
    public mutating func push(_ route: Route) {
        if let behind = path.firstIndex(of: route) {
            path.removeSubrange((behind + 1)...)
            return
        }
        path.append(route)
        if path.count > Self.longestTrail { path.removeFirst(path.count - Self.longestTrail) }
    }

    /// Back from the screen in front of the space. False when nothing is pushed.
    @discardableResult public mutating func back() -> Bool {
        guard let last = path.popLast() else { return false }
        // Back from a page's conversation to the page itself: the page beside it goes too.
        if case .talk(let page) = last, pageInFront == page { beside = nil }
        return true
    }

    /// A page named in the conversation (under his message, in a reply, in the page beside it)
    /// opened beside it, in place of the one there.
    public mutating func openBeside(page: UUID) {
        beside = .pages([page])
    }

    /// The page beside the conversation moved into the conversation's place, full, with the
    /// pages followed there; Back returns to the conversation.
    public mutating func expand() {
        guard case .pages(let trail)? = beside else { return }
        beside = nil
        for page in trail { push(.page(page)) }
    }

    /// A name followed in the page beside the conversation: that page full, with the one beside
    /// behind it and the conversation behind that, so Back retraces them (Kevin, 2026-12-01, of
    /// a link followed inside the page beside: "There's no back navigation here"). Beside a
    /// page's own conversation, the page is behind the conversation already.
    public mutating func follow(fromBeside page: UUID) {
        guard let shown = pageBeside else { push(.page(page)); return }
        beside = nil
        if talkingAbout != shown { push(.page(shown)) }
        push(.page(page))
    }

    /// Opens `page`'s own conversation, pushed, with the page beside it, as a world
    /// conversation has a page beside it.
    public mutating func talk(about page: UUID) {
        if talkingAbout != page { push(.talk(about: page)) }
        beside = .pages([page])
    }

    /// Folded, what's beside a conversation covers it: the page beside a page's own conversation
    /// goes, leaving the conversation he asked for; a page opened from a conversation stays, over
    /// it, as Claude's artifact does.
    public mutating func fold() {
        if let page = pageBeside, talkingAbout == page { beside = nil }
    }

    public mutating func closeBeside() {
        beside = nil
    }

    // MARK: Keeping it true

    /// Drops what is no longer there: a conversation or a page since deleted. A deleted
    /// conversation leaves the space empty, for the app to open another; a trail closes up over
    /// a deleted page, and where that leaves the same screen twice running, once.
    public mutating func prune(hasPage: (UUID) -> Bool, hasConversation: (UUID) -> Bool) {
        if let conversation, !hasConversation(conversation) { (space, path, beside) = (nil, [], nil) }
        var kept: [Route] = []
        for route in path where Self.page(route).map(hasPage) != false && kept.last != route { kept.append(route) }
        path = kept
        if case .pages(let trail)? = beside {
            var pages: [UUID] = []
            for page in trail where hasPage(page) && pages.last != page { pages.append(page) }
            beside = pages.isEmpty ? nil : .pages(pages)
        }
    }

    /// The page a screen is, or is about.
    private static func page(_ route: Route) -> UUID? {
        switch route {
        case .page(let id), .talk(let id): id
        case .recentlyDeleted: nil
        }
    }
}
