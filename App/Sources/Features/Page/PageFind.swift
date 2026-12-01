import UIKit

/// The text views each page's writing is shown in, read or edited, by page: the page's Find in
/// Page opens iOS's own find bar in the one on screen, as Notes and Safari have (Kevin,
/// 2026-11-30: "Ok go stock for the pages"). A page can be shown twice at once, beside a
/// conversation and full, so every view is kept, not only the last made: with only the last,
/// Find looked in one no longer on screen and did nothing (Kevin, 2026-12-01: "why does tapping
/// in the search do absolutely nothing?").
@MainActor enum PageFind {
    private final class Held { weak var view: UITextView? }
    private static var views: [UUID: [Held]] = [:]

    /// `view` shows `page`'s writing now, and finds in it.
    static func register(_ view: UITextView, for page: UUID) {
        view.isFindInteractionEnabled = true
        let held = Held()
        held.view = view
        views[page, default: []].append(held)
        views = views.mapValues { $0.filter { $0.view != nil } }.filter { !$0.value.isEmpty }
    }

    /// Opens iOS's find bar in `page`'s writing where it's on screen, the newest first: with
    /// Replace where it's being edited.
    static func open(in page: UUID) {
        guard let view = views[page]?.reversed().compactMap(\.view).first(where: { $0.window != nil && !$0.isHidden }) else { return }
        view.findInteraction?.presentFindNavigator(showingReplace: view.isEditable)
    }
}
