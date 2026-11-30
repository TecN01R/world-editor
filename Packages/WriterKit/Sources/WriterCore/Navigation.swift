import Foundation

/// Where the author is in the app (docs/design.md, The shell): what's open beside the sidebar
/// (a conversation, Pages or Connections), the screens pushed over it, and what's open beside
/// that (a page beside a conversation, or a page's own conversation beside the page). Kept per
/// world and restored before the first frame, so the app opens where he left off. Every change
/// goes through the intent methods below, whose rules are tested here rather than in the app.
///
/// What is shown over a page for a time (Edit, Focus mode) isn't a place to come back to and
/// isn't here.
public struct Navigation: Codable, Equatable, Sendable {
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
    }

    /// What's open beside the space, as Claude opens an artifact beside its chat: a page (with
    /// the pages followed from it, so Back retraces them there too), or a page's own conversation.
    public enum Beside: Hashable, Sendable {
        case pages([UUID])
        case conversation(about: UUID)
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

    /// The page whose own conversation is open beside it.
    public var talkingAbout: UUID? {
        guard case .conversation(let page)? = beside else { return nil }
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
    /// page leads to. Not when it's the screen in front already (a page's link to itself).
    public mutating func push(_ route: Route) {
        guard path.last != route else { return }
        path.append(route)
        if path.count > Self.longestTrail { path.removeFirst(path.count - Self.longestTrail) }
    }

    /// Back from the screen in front of the space. False when nothing is pushed.
    @discardableResult public mutating func back() -> Bool {
        guard !path.isEmpty else { return false }
        path.removeLast()
        if let page = talkingAbout, pageInFront != page { beside = nil }   // its conversation goes with its page
        return true
    }

    /// A page named in the conversation (under his message, in a reply) opened beside it.
    public mutating func openBeside(page: UUID) {
        beside = .pages([page])
    }

    /// Follows a name in the page beside the conversation: pushed there, so its Back retraces it.
    public mutating func followBeside(to page: UUID) {
        guard case .pages(var trail)? = beside, trail.last != page else { return }
        trail.append(page)
        if trail.count > Self.longestTrail { trail.removeFirst(trail.count - Self.longestTrail) }
        beside = .pages(trail)
    }

    /// Back in the page beside the conversation. False at its first page.
    @discardableResult public mutating func backBeside() -> Bool {
        guard case .pages(var trail)? = beside, trail.count > 1 else { return false }
        trail.removeLast()
        beside = .pages(trail)
        return true
    }

    /// The page beside the conversation moved into the conversation's place, full, with the
    /// pages followed there; Back returns to the conversation.
    public mutating func expand() {
        guard case .pages(let trail)? = beside else { return }
        beside = nil
        for page in trail { push(.page(page)) }
    }

    /// Opens `page`'s own conversation beside it. A page beside a conversation is expanded
    /// first, so the page and its conversation stand side by side.
    public mutating func talk(about page: UUID) {
        if pageBeside == page { expand() }
        if pageInFront != page { push(.page(page)) }
        beside = .conversation(about: page)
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
        switch beside {
        case .pages(let trail)?:
            var pages: [UUID] = []
            for page in trail where hasPage(page) && pages.last != page { pages.append(page) }
            beside = pages.isEmpty ? nil : .pages(pages)
        case .conversation(let page)?:
            if !hasPage(page) || pageInFront != page { beside = nil }
        case nil: break
        }
    }

    private static func page(_ route: Route) -> UUID? {
        guard case .page(let id) = route else { return nil }
        return id
    }

    // MARK: Saving it

    public func saved() -> Data? { try? JSONEncoder().encode(self) }

    /// Where to open: what was saved, if it reads; else where the app before this shell was
    /// (`Place`, saved as `legacy`): its conversation, and the page it showed over it if World
    /// was in front; else `lastConversation`. What it names may have been deleted since: `prune`
    /// it against the world it opens in.
    public static func restored(from saved: Data?, legacy: Data? = nil, lastConversation: UUID?) -> Navigation {
        if let saved, let navigation = try? JSONDecoder().decode(Navigation.self, from: saved) { return navigation }
        let place = legacy.flatMap { try? JSONDecoder().decode(Place.self, from: $0) }
        var navigation = Navigation(space: (place?.talk.last.map { route -> UUID in
            switch route { case .conversation(let id): id }
        } ?? lastConversation).map(Space.conversation))
        if let place, place.tab == .world, let page = place.pageShown { navigation.push(.page(page)) }
        return navigation
    }
}

// MARK: Saved form

// Saved by one version of the app and read by the next, so the form is written out here
// rather than left to follow the Swift names:
//
//     {"space": {"conversation": "<id>"} | "pages" | "connections",
//      "path": [{"page": "<id>"}, "recentlyDeleted"],
//      "beside": {"pages": ["<id>"]} | {"conversationAbout": "<id>"},
//      "kind": "<id>"}
//
// and read forgivingly: what this version doesn't know (a later version's) is left out and the
// rest kept.

extension Navigation {
    private enum Key: String, CodingKey { case space, path, beside, kind }

    public init(from decoder: any Decoder) throws {
        let saved = try decoder.container(keyedBy: Key.self)
        space = try? saved.decodeIfPresent(Space.self, forKey: .space)
        path = (try? saved.decode([Readable<Route>].self, forKey: .path))?.compactMap(\.value) ?? []
        beside = try? saved.decodeIfPresent(Beside.self, forKey: .beside)
        kind = try? saved.decodeIfPresent(UUID.self, forKey: .kind)
    }

    public func encode(to encoder: any Encoder) throws {
        var saved = encoder.container(keyedBy: Key.self)
        try saved.encodeIfPresent(space, forKey: .space)
        try saved.encode(path, forKey: .path)
        try saved.encodeIfPresent(beside, forKey: .beside)
        try saved.encodeIfPresent(kind, forKey: .kind)
    }

    /// One screen of a saved trail, or nothing where it can't be read.
    private struct Readable<Value: Decodable>: Decodable {
        let value: Value?
        init(from decoder: any Decoder) throws { value = try? Value(from: decoder) }
    }
}

/// What is only itself is saved as a word; what carries an id, as an object naming it.
private enum Part: String, CodingKey { case conversation, page, pages, conversationAbout }

private func word(_ decoder: any Decoder) -> String? { try? decoder.singleValueContainer().decode(String.self) }

private func unknown(_ decoder: any Decoder) -> DecodingError {
    .dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a place this version knows"))
}

extension Navigation.Space: Codable {
    public init(from decoder: any Decoder) throws {
        switch word(decoder) {
        case "pages": self = .pages
        case "connections": self = .connections
        case nil: self = .conversation(try decoder.container(keyedBy: Part.self).decode(UUID.self, forKey: .conversation))
        default: throw unknown(decoder)
        }
    }

    public func encode(to encoder: any Encoder) throws {
        switch self {
        case .conversation(let id):
            var saved = encoder.container(keyedBy: Part.self)
            try saved.encode(id, forKey: .conversation)
        case .pages:
            var saved = encoder.singleValueContainer()
            try saved.encode("pages")
        case .connections:
            var saved = encoder.singleValueContainer()
            try saved.encode("connections")
        }
    }
}

extension Navigation.Route: Codable {
    public init(from decoder: any Decoder) throws {
        switch word(decoder) {
        case "recentlyDeleted": self = .recentlyDeleted
        case nil: self = .page(try decoder.container(keyedBy: Part.self).decode(UUID.self, forKey: .page))
        default: throw unknown(decoder)
        }
    }

    public func encode(to encoder: any Encoder) throws {
        switch self {
        case .page(let id):
            var saved = encoder.container(keyedBy: Part.self)
            try saved.encode(id, forKey: .page)
        case .recentlyDeleted:
            var saved = encoder.singleValueContainer()
            try saved.encode("recentlyDeleted")
        }
    }
}

extension Navigation.Beside: Codable {
    public init(from decoder: any Decoder) throws {
        let saved = try decoder.container(keyedBy: Part.self)
        if let page = try saved.decodeIfPresent(UUID.self, forKey: .conversationAbout) {
            self = .conversation(about: page)
        } else if let trail = try saved.decodeIfPresent([UUID].self, forKey: .pages), !trail.isEmpty {
            self = .pages(trail)
        } else {
            throw unknown(decoder)
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var saved = encoder.container(keyedBy: Part.self)
        switch self {
        case .pages(let trail): try saved.encode(trail, forKey: .pages)
        case .conversation(let page): try saved.encode(page, forKey: .conversationAbout)
        }
    }
}
