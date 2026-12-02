import SwiftUI
import UIKit
import WriterCore

/// Behind the inspector's page: closes iOS's inspector when iOS shows it with no page to show.
///
/// On Kevin's phone (iOS 27.2.1) the split view showed its inspector by itself, empty, at launch
/// and on a new conversation, with the app's own state saying it was closed (his screenshots,
/// 2026-12-01 and 12-02: "what is this blank area here", "Useless screen on the side"; then, of
/// the app's own layout tried in its place: "use iOS's panels bro just don't call them at funny
/// times"). CI's simulator never showed it, whatever was tapped, so what sets it off isn't known.
/// This sees the inspector on the display while nothing is beside, tells the split view to hide
/// it, and notes it in the log (`INSPECTOR EMPTY`), which is how the cause is to be found.
struct InspectorWatch: UIViewRepresentable {
    /// A page is beside: the inspector is meant to show.
    let wanted: Bool
    /// The inspector showed with nothing to show and no split view was found to hide it: for
    /// the shell to close it its own way.
    let stuck: () -> Void

    func makeUIView(context: Context) -> Watcher { Watcher() }

    func updateUIView(_ view: Watcher, context: Context) {
        view.stuck = stuck
        view.wanted = wanted
    }

    final class Watcher: UIView {
        var stuck: () -> Void = {}
        var wanted = false {
            didSet {
                if wanted { lastWanted = .now }
                check()
            }
        }
        /// When a page was last beside: its going away is given time to finish first.
        private var lastWanted = Date.distantPast
        /// Said once for each time it shows empty, not at every layout while it does.
        private var told = false

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
        }
        required init?(coder: NSCoder) { fatalError() }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            check()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            check()
        }

        private func check() {
            guard !wanted, let window, onDisplay(in: window) else { told = false; return }
            guard !told else { return }
            // A page just closed: iOS is putting the inspector away itself. Looked at again after.
            let closing = Date.now.timeIntervalSince(lastWanted)
            guard closing > Self.settle else {
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.settle) { [weak self] in self?.check() }
                return
            }
            told = true
            let split = sequence(first: self as UIResponder, next: \.next).lazy.compactMap { $0 as? UISplitViewController }.first
            split?.hide(.inspector)
            DiagnosticLog.shared.note("INSPECTOR EMPTY", .flag("split view", split != nil))
            if split == nil { stuck() }
        }

        /// Some of it shows on the display: a hidden column is off it, or has no size.
        private func onDisplay(in window: UIWindow) -> Bool {
            let shown = convert(bounds, to: window).intersection(window.bounds)
            return !shown.isNull && shown.width > 1 && shown.height > 1
        }

        /// How long a closing inspector is left to finish, in seconds.
        private static let settle: TimeInterval = 1
    }
}
