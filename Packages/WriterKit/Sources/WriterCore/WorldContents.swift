import Foundation

/// The author's world by kind, for Pages (docs/design.md, Pages and a page): his
/// pages under each kind, the kind most lately added to first, and within it the page most
/// lately changed first. The pages of no kind come after them, in the same order.
///
/// "Lately" is when he last wrote on a page or it was made (its `modified` date), or when his
/// words from the conversation last went into it (`grown`): filing them doesn't change a page's
/// own date (`Document.setParagraphsAsIs`), and a page he has just talked about is the one the
/// front page should show first.
public struct WorldContents: Equatable, Sendable {
    /// One kind's pages. `kind` is nil for the pages that have none, or one since deleted.
    public struct Section: Equatable, Sendable {
        public var kind: PageType?
        public var pages: [Document]
    }

    /// Kinds with no pages are left out.
    public var sections: [Section]
    /// Every page, whatever its kind, the one most lately added to first (Pages' All).
    public var latestFirst: [Document]

    /// The contents of `pages` (those in Recently Deleted left out), their kinds from `schema`.
    /// Pages changed at the same moment keep the order they came in, and kinds whose latest
    /// pages were, the schema's.
    /// - Parameter grown: when his words from the conversation last went into a page, by page
    ///   (`FilingRecord.grown`).
    public init(pages: [Document], schema: Schema, grown: [UUID: Date] = [:]) {
        func lately(_ page: Document) -> Date { max(page.modified, grown[page.id] ?? .distantPast) }
        let latestFirst = pages.filter { $0.deleted == nil }.enumerated()
            .sorted { (lately($0.element), $1.offset) > (lately($1.element), $0.offset) }
            .map(\.element)
        let known = Set(schema.types.map(\.id))
        let ofAKind = schema.types.enumerated().compactMap { order, kind -> (order: Int, section: Section)? in
            let pages = latestFirst.filter { $0.type == kind.id }
            return pages.isEmpty ? nil : (order, Section(kind: kind, pages: pages))
        }
        .sorted { (lately($0.section.pages[0]), $1.order) > (lately($1.section.pages[0]), $0.order) }
        .map(\.section)
        let ofNone = latestFirst.filter { page in page.type.map { !known.contains($0) } ?? true }
        sections = ofAKind + (ofNone.isEmpty ? [] : [Section(kind: nil, pages: ofNone)])
        self.latestFirst = latestFirst
    }
}
