import UIKit

/// The text view each page's writing is shown in, read or edited, by page: the page's Find in
/// Page opens iOS's own find bar in it, as Notes and Safari have (Kevin, 2026-11-30: "Ok go
/// stock for the pages").
@MainActor enum PageFind {
    private final class Held { weak var view: UITextView? }
    private static var views: [UUID: Held] = [:]

    /// `view` shows `page`'s writing now, and finds in it.
    static func register(_ view: UITextView, for page: UUID) {
        view.isFindInteractionEnabled = true
        let held = Held()
        held.view = view
        views[page] = held
        views = views.filter { $0.value.view != nil }
    }

    /// Opens iOS's find bar in `page`'s writing: with Replace where it's being edited.
    static func open(in page: UUID) {
        guard let view = views[page]?.view else { return }
        view.findInteraction?.presentFindNavigator(showingReplace: view.isEditable)
    }
}
