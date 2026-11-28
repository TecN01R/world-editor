import Foundation

/// Where the author is in the app (docs/design.md, The two leaves): which of its two leaves
/// is in front, Talk or World, and the trail in each. Kept per world and restored before the
/// first frame, so the app opens where he left off. Unfolded, both leaves show; the one in
/// front is then the one he last acted in, which is the one he sees when he folds the Duo.
///
/// Only what a trail holds is here. What is shown over a page for a time (Edit, Focus mode)
/// isn't a place to come back to and isn't restored.
public struct Place: Codable, Equatable, Sendable {
    public enum Tab: String, Codable, Sendable {
        case talk, world
    }

    /// What Talk shows: the world's conversation.
    public enum TalkRoute: Codable, Hashable, Sendable {
        case conversation(UUID)
    }

    /// What World has turned to from its front page.
    public enum WorldRoute: Codable, Hashable, Sendable {
        case page(UUID)
        case connections
        case recentlyDeleted
    }

    public var tab: Tab
    /// Talk's trail: the world's conversation, once it's known.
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

    /// The page World shows, in front or not: the last of its trail, when that is a page.
    public var pageShown: UUID? {
        guard case .page(let id)? = world.last else { return nil }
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
        open(.page(page))
    }

    /// Goes straight to `page` from outside World (what his words did in the conversation, a
    /// name the box found, a Spotlight result): World in front, the page the one screen on its
    /// trail, so back from it is the front page.
    public mutating func reveal(page: UUID) {
        tab = .world
        world = [.page(page)]
    }

    /// Brings World in front and pushes `route` on its trail, unless it is already the screen
    /// in front: Connections or Recently Deleted from the front page, or a page.
    public mutating func open(_ route: WorldRoute) {
        tab = .world
        guard world.last != route else { return }
        world.append(route)
        keepNewestScreens()
    }

    /// Back the way he came in World: the page before, and at last the front page. False at
    /// the front page, where there's nothing to go back to.
    @discardableResult public mutating func back() -> Bool {
        guard !world.isEmpty else { return false }
        world.removeLast()
        return true
    }

    private mutating func keepNewestScreens() {
        if world.count > Self.longestTrail { world.removeFirst(world.count - Self.longestTrail) }
    }

    // MARK: Keeping it true

    /// Drops what is no longer there to go back to: a conversation or a page since deleted.
    /// Talk falls back to its list; World's trail closes up over the gap, and where that
    /// leaves the same screen twice running, once.
    public mutating func prune(hasPage: (UUID) -> Bool, hasConversation: (UUID) -> Bool) {
        talk.removeAll { route in
            switch route {
            case .conversation(let id): !hasConversation(id)
            }
        }
        var kept: [WorldRoute] = []
        for route in world {
            if case .page(let id) = route, !hasPage(id) { continue }
            if kept.last != route { kept.append(route) }
        }
        world = kept
    }

    // MARK: Saving it

    /// The place as it is saved (see Saved form, below).
    public func saved() -> Data? {
        try? JSONEncoder().encode(self)
    }

    /// The place to open in: the one saved, if it reads; else Talk, in `lastConversation` if
    /// there is one (where the app opened before places were kept), else its list. What it
    /// names may have been deleted since: `prune` it against the world it opens in.
    public static func restored(from saved: Data?, lastConversation: UUID?) -> Place {
        if let saved, var place = try? JSONDecoder().decode(Place.self, from: saved) {
            place.keepNewestScreens()
            return place
        }
        return Place(tab: .talk, talk: lastConversation.map { [.conversation($0)] } ?? [])
    }
}

// MARK: Saved form

// A place is saved by one version of the app and read by the next, so its saved form is
// written out here rather than left to follow the Swift names:
//
//     {"tab": "world", "talk": [{"conversation": "<id>"}],
//      "world": [{"page": "<id>"}, "connections", "recentlyDeleted"]}
//
// and it is read forgivingly: a screen this version doesn't know (a later version's) is
// left out of its trail and the rest kept; a tab it doesn't know is Talk.

extension Place {
    private enum Key: String, CodingKey { case tab, talk, world }

    public init(from decoder: any Decoder) throws {
        let saved = try decoder.container(keyedBy: Key.self)
        tab = (try? saved.decode(Tab.self, forKey: .tab)) ?? .talk
        talk = Self.known(try saved.decodeIfPresent([Readable<TalkRoute>].self, forKey: .talk))
        world = Self.known(try saved.decodeIfPresent([Readable<WorldRoute>].self, forKey: .world))
    }

    public func encode(to encoder: any Encoder) throws {
        var saved = encoder.container(keyedBy: Key.self)
        try saved.encode(tab, forKey: .tab)
        try saved.encode(talk, forKey: .talk)
        try saved.encode(world, forKey: .world)
    }

    /// The screens of a saved trail that this version knows, in order, one of them never
    /// twice running (leaving one out can bring the same screen together).
    private static func known<Route: Equatable>(_ trail: [Readable<Route>]?) -> [Route] {
        var routes: [Route] = []
        for case let route? in (trail ?? []).map(\.route) where routes.last != route { routes.append(route) }
        return routes
    }

    /// One screen of a saved trail, or nothing where it can't be read.
    private struct Readable<Route: Decodable>: Decodable {
        let route: Route?
        init(from decoder: any Decoder) throws { route = try? Route(from: decoder) }
    }
}

extension Place.TalkRoute {
    private enum Key: String, CodingKey { case conversation }

    public init(from decoder: any Decoder) throws {
        self = .conversation(try decoder.container(keyedBy: Key.self).decode(UUID.self, forKey: .conversation))
    }

    public func encode(to encoder: any Encoder) throws {
        var saved = encoder.container(keyedBy: Key.self)
        switch self {
        case .conversation(let id): try saved.encode(id, forKey: .conversation)
        }
    }
}

extension Place.WorldRoute {
    private enum Key: String, CodingKey { case page }
    /// The screens that are only themselves, by the word each is saved as.
    private static let named: [String: Place.WorldRoute] = ["connections": .connections, "recentlyDeleted": .recentlyDeleted]

    public init(from decoder: any Decoder) throws {
        if let name = try? decoder.singleValueContainer().decode(String.self) {
            guard let route = Self.named[name] else {
                throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "No screen is saved as \(name)"))
            }
            self = route
        } else {
            self = .page(try decoder.container(keyedBy: Key.self).decode(UUID.self, forKey: .page))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        switch self {
        case .page(let id):
            var saved = encoder.container(keyedBy: Key.self)
            try saved.encode(id, forKey: .page)
        case .connections, .recentlyDeleted:
            var saved = encoder.singleValueContainer()
            try saved.encode(Self.named.first { $0.value == self }!.key)
        }
    }
}
