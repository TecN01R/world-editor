import Foundation
import Observation
import WriterCore

/// One page of the open world, observed on its own (`Library.page(_:)`): a keystroke on it
/// changes only this, so it redraws only what shows this page. Before, every page was one
/// observed array, and a keystroke redrew everything that read any page: the drawers, under the
/// card, Connections, the box (the rebuild's audit, 2026-11-30).
@MainActor @Observable final class PageModel: Identifiable {
    nonisolated let id: UUID
    /// The page as it is now.
    var document: WriterCore.Document {
        didSet {
            if document.heading != heading { heading = document.heading }
            if document.type != type { type = document.type }
        }
    }
    /// Its name and its kind, kept apart from the rest of it: what shows only these (a link, a
    /// line under a message) is redrawn when they change, not at every key typed in the page.
    private(set) var heading: String
    private(set) var type: UUID?

    init(_ document: WriterCore.Document) {
        id = document.id
        self.document = document
        heading = document.heading
        type = document.type
    }
}
