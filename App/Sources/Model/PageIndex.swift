import CoreSpotlight
import WriterCore

/// The open world's pages in the phone's private, on-device Spotlight index, so they
/// show up in the system's Spotlight search and open here. Each title and paragraph is
/// its own item, so a result is the passage that matched. The index never leaves the
/// device; results are always the author's own text, never generated text
/// (docs/ai-charter.md, "Search and curation").
enum PageIndex {
    private static var index: CSSearchableIndex { .default() }

    /// When a world opens: the index holds its pages only, so the system's search
    /// stays within the open world.
    /// `pages` come with their fields' text ("Species: Elf").
    @MainActor
    static func start(with pages: [(WriterCore.Document, String)]) {
        let items = pages.flatMap { page, fields in Self.items(page, fields: fields) }
        Task {
            try? await index.deleteAllSearchableItems()
            try? await index.indexSearchableItems(items)
        }
    }

    static func update(_ page: WriterCore.Document, fields: String) {
        index.deleteSearchableItems(withDomainIdentifiers: [page.id.uuidString]) { _ in
            index.indexSearchableItems(items(page, fields: fields))
        }
    }

    static func remove(_ id: UUID) {
        index.deleteSearchableItems(withDomainIdentifiers: [id.uuidString])
    }

    /// The title, the field values, then each paragraph, as items of the page's domain, by
    /// `Search`'s ids, which `Search.Item(id:)` reads back when a result is tapped (tested in
    /// WriterKit, `testItemIdsRoundTrip`).
    private static func items(_ page: WriterCore.Document, fields: String) -> [CSSearchableItem] {
        Search.passages(of: page, fields: fields).map { item, text in
            let attributes = CSSearchableItemAttributeSet(contentType: .text)
            attributes.title = page.heading
            attributes.textContent = text
            attributes.contentModificationDate = page.modified
            return CSSearchableItem(uniqueIdentifier: item.id, domainIdentifier: page.id.uuidString, attributeSet: attributes)
        }
    }
}
