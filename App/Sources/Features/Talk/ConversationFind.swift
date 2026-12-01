import SwiftUI
import UIKit

/// Find in Conversation, in iOS's own find bar, the one Find in Page opens (`PageFind`), as Notes'
/// Find in Note is: over the keyboard, with its count and its arrows from match to match. A
/// conversation isn't one text view, so the bar is given a session of its own that counts the
/// messages saying what's typed and shows each (Kevin, 2026-11-30: "I want the search in the
/// conversation itself to do the same jump"). It draws nothing itself.
struct ConversationFind: UIViewRepresentable {
    @Binding var isShown: Bool
    /// Looks for what's typed: how many messages say it.
    let count: (String) -> Int
    /// Shows one of them, by its place among them, the oldest first; nil, none.
    let show: (Int?) -> Void
    /// How much of the screen's top the bar takes, when iOS sets it there instead of on the
    /// keyboard (the keyboard split or floating, or a hardware one): the conversation makes room.
    var room: (CGFloat) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> Host {
        let view = Host()
        let find = UIFindInteraction(sessionDelegate: context.coordinator)
        view.addInteraction(find)
        view.find = find
        return view
    }

    func updateUIView(_ view: Host, context: Context) {
        context.coordinator.parent = self
        view.room = room
        guard let find = view.find, isShown != find.isFindNavigatorVisible else { return }
        let shown = isShown
        // After this update: presenting makes the view the first responder, which changes state.
        DispatchQueue.main.async {
            guard shown != find.isFindNavigatorVisible else { return }
            if shown {
                view.becomeFirstResponder()
                find.presentFindNavigator(showingReplace: false)
            } else {
                find.dismissFindNavigator()
            }
        }
    }

    /// What the find bar belongs to: it takes the keyboard for the bar's field.
    /// Over the conversation, so a bar iOS sets in it is over the words (it was behind them:
    /// Kevin's screenshot, 2026-11-30), and letting every touch but the bar's through.
    final class Host: UIView {
        var find: UIFindInteraction?
        var room: (CGFloat) -> Void = { _ in }
        private var taken: CGFloat = 0

        override var canBecomeFirstResponder: Bool { true }

        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            let hit = super.hitTest(point, with: event)
            return hit === self ? nil : hit
        }

        override func didAddSubview(_ subview: UIView) {
            super.didAddSubview(subview)
            setNeedsLayout()
        }

        override func willRemoveSubview(_ subview: UIView) {
            super.willRemoveSubview(subview)
            // Measured again at the next layout, and only while on screen: iOS also calls this
            // as the view itself is being freed, when taking a weak hold of it to measure later
            // crashed the app (the phone's crash report, 2026-12-01 17:04, folding and unfolding).
            if window != nil { setNeedsLayout() }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            measure()
        }

        /// How far down a bar set at the top of this view comes.
        private func measure() {
            let bars = subviews.filter { !$0.isHidden && $0.frame.minY < bounds.midY }
            let now = bars.map(\.frame.maxY).max() ?? 0
            guard now != taken else { return }
            taken = now
            DispatchQueue.main.async { [room] in room(now) }
        }
    }

    @MainActor final class Coordinator: NSObject, UIFindInteractionDelegate {
        var parent: ConversationFind

        init(_ parent: ConversationFind) { self.parent = parent }

        func findInteraction(_ interaction: UIFindInteraction, sessionFor view: UIView) -> UIFindSession? {
            Session(count: { [weak self] in self?.parent.count($0) ?? 0 },
                    show: { [weak self] in self?.parent.show($0) })
        }

        func findInteraction(_ interaction: UIFindInteraction, didEnd session: UIFindSession) {
            parent.show(nil)
            parent.isShown = false
        }
    }

    /// The bar's finding: the newest match first, as a conversation is read from its end, the
    /// arrows going round.
    private final class Session: UIFindSession {
        private let count: (String) -> Int
        private let show: (Int?) -> Void
        private var found = 0
        private var shown: Int?

        init(count: @escaping (String) -> Int, show: @escaping (Int?) -> Void) {
            self.count = count
            self.show = show
            super.init()
        }

        override var resultCount: Int { found }
        override var highlightedResultIndex: Int { shown ?? NSNotFound }
        override var searchResultDisplayStyle: UIFindSession.SearchResultDisplayStyle {
            get { .currentAndTotal }
            set {}
        }
        override var supportsReplacement: Bool { false }
        override var allowsReplacementForCurrentlyHighlightedResult: Bool { false }

        override func performSearch(query: String, options: UITextSearchOptions?) {
            found = count(query)
            shown = found > 0 ? found - 1 : nil
            show(shown)
        }

        override func highlightNextResult(in direction: UITextStorageDirection) {
            guard found > 0 else { return }
            shown = ((shown ?? 0) + (direction == .forward ? 1 : -1) + found) % found
            show(shown)
        }

        override func invalidateFoundResults() {
            found = 0
            shown = nil
            show(nil)
        }

        override func performSingleReplacement(query: String, replacementString: String, options: UITextSearchOptions?) {}
        override func replaceAll(searchQuery: String, replacementString: String, options: UITextSearchOptions?) {}
    }
}
