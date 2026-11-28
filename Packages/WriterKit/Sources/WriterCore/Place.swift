import Foundation

/// Where the author is in the app (docs/design.md, Places and movement): which of its two
/// places is in front, and the trail of screens pushed in each. Kept per world and restored
/// before the first frame, so the app opens where he left off; each tab keeps its own trail
/// while he is in the other.
///
/// Only what a trail holds is here. What is shown over a screen for a moment (a page peeked
/// from the conversation, Edit, Focus mode) isn't a place to come back to and isn't restored.
public struct Place: Codable, Equatable, Sendable {
    public enum Tab: String, Codable, Sendable {
        case talk, world
    }

    /// A screen pushed in Talk, over the list of conversations.
    public enum TalkRoute: Codable, Hashable, Sendable {
        case conversation(UUID)
    }

    /// A screen pushed in World, over its front page.
    public enum WorldRoute: Codable, Hashable, Sendable {
        case page(UUID)
        case connections
        case recentlyDeleted
    }

    public var tab: Tab
    /// Talk's trail: empty at the list of conversations.
    public var talk: [TalkRoute]
    /// World's trail: empty at the front page; a page tapped in a page is pushed, so Back
    /// retraces the way he came.
    public var world: [WorldRoute]

    public init(tab: Tab = .talk, talk: [TalkRoute] = [], world: [WorldRoute] = []) {
        self.tab = tab
        self.talk = talk
        self.world = world
    }

    /// The most screens a trail keeps: following names from page to page for an evening
    /// shouldn't leave hundreds of screens alive behind the one in front. The oldest go.
    public static let longestTrail = 40

    // MARK: Where he is

    /// The page in front, if a page is: the last of World's trail while World is in front.
    public var pageInFront: UUID? {
        guard tab == .world, case .page(let id)? = world.last else { return nil }
        return id
    }

    /// The conversation in front, if one is.
    public var conversationInFront: UUID? {
        guard tab == .talk, case .conversation(let id)? = talk.last else { return nil }
        return id
    }

    // MARK: Moving

    /// Goes to `conversation` in Talk: from the list, from New Conversation, or the one the
    /// app opens in. Talk's trail is the list and that conversation, whatever it was.
    public mutating func show(conversation: UUID) {
        tab = .talk
        talk = [.conversation(conversation)]
    }

    /// Follows a name to its page from within World: pushed on the trail, unless it is the
    /// page already in front (a page's link to itself goes nowhere).
    public mutating func follow(to page: UUID) {
        tab = .world
        if world.last != .page(page) { push(.page(page)) }
    }

    /// Goes straight to `page` from outside the app (a Spotlight result): World in front, the
    /// page the one screen on its trail, so Back is the front page.
    public mutating func reveal(page: UUID) {
        tab = .world
        world = [.page(page)]
    }

    /// Opens one of World's own screens from its front page.
    public mutating func open(_ route: WorldRoute) {
        tab = .world
        if world.last != route { push(route) }
    }

    private mutating func push(_ route: WorldRoute) {
        world.append(route)
        if world.count > Self.longestTrail { world.removeFirst(world.count - Self.longestTrail) }
    }

    // MARK: Keeping it true

    /// Drops what is no longer there to go back to: a conversation or a page since deleted.
    /// Talk falls back to its list; World's trail closes up over the gap, and where that
    /// leaves the same screen twice running, once.
    public mutating func prune(hasPage: (UUID) -> Bool, hasConversation: (UUID) -> Bool) {
        talk.removeAll { route in
            if case .conversation(let id) = route { return !hasConversation(id) }
            return false
        }
        var kept: [WorldRoute] = []
        for route in world {
            if case .page(let id) = route, !hasPage(id) { continue }
            if kept.last != route { kept.append(route) }
        }
        world = kept
    }

    // MARK: Saving it

    /// The place as it is saved.
    public func saved() -> Data? {
        try? JSONEncoder().encode(self)
    }

    /// The place to open in: the one saved, if it reads; else Talk, in `lastConversation` if
    /// there is one (where the app opened before places were kept), else its list.
    public static func restored(from saved: Data?, lastConversation: UUID?) -> Place {
        if let saved, var place = try? JSONDecoder().decode(Place.self, from: saved) {
            if place.world.count > longestTrail { place.world.removeFirst(place.world.count - longestTrail) }
            return place
        }
        return Place(tab: .talk, talk: lastConversation.map { [.conversation($0)] } ?? [])
    }
}
