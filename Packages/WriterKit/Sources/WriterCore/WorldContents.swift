import Foundation

/// The author's world as a book's contents, for its front page (docs/design.md, World): his
/// pages under each kind, the kind most lately added to first, and within it the page most
/// lately changed first. The pages of no kind come after them, in the same order.
///
/// "Lately" is a page's `modified` date: when he last wrote on it, or when it was made. Words
/// filed into a page that was already there don't change that date (`Document.setParagraphsAsIs`),
/// so they don't move the page or its kind up.
public struct WorldContents: Equatable, Sendable {
    /// One kind's pages. `kind` is nil for the pages that have none, or one since deleted.
    public struct Section: Equatable, Sendable {
        public var kind: PageType?
        public var pages: [Document]
    }

    /// Kinds with no pages are left out.
    public var sections: [Section]

    /// The contents of `pages` (those in Recently Deleted left out), their kinds from `schema`.
    /// Pages changed at the same moment keep the order they came in, and kinds whose latest
    /// pages were, the schema's.
    public init(pages: [Document], schema: Schema) {
        let latestFirst = pages.filter { $0.deleted == nil }.enumerated()
            .sorted { ($0.element.modified, $1.offset) > ($1.element.modified, $0.offset) }
            .map(\.element)
        let known = Set(schema.types.map(\.id))
        let ofAKind = schema.types.enumerated().compactMap { order, kind -> (order: Int, section: Section)? in
            let pages = latestFirst.filter { $0.type == kind.id }
            return pages.isEmpty ? nil : (order, Section(kind: kind, pages: pages))
        }
        .sorted { ($0.section.pages[0].modified, $1.order) > ($1.section.pages[0].modified, $0.order) }
        .map(\.section)
        let ofNone = latestFirst.filter { page in page.type.map { !known.contains($0) } ?? true }
        sections = ofAKind + (ofNone.isEmpty ? [] : [Section(kind: nil, pages: ofNone)])
    }
}
