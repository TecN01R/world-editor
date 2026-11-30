import SwiftUI
import UIKit

/// iOS's swipe from the edge back to the sidebar, kept where its Back button is hidden for the
/// sidebar button (folded: `AppShell.sidebarButton`). Hiding Back takes the swipe with it, as
/// iOS does (Kevin, 2026-11-30: "Nor does a swipe to open"). It's iOS's own swipe, given back,
/// and only where there's something to go back to: a swipe with nothing under it would leave the
/// navigation stuck, a known UIKit trap.
struct KeepsSwipeBack: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController {
        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            // Folded, the stack of what's open is itself on the sidebar's: both take the swipe.
            var stack = navigationController
            while let navigation = stack {
                for swipe in [navigation.interactivePopGestureRecognizer, navigation.interactiveContentPopGestureRecognizer] {
                    swipe?.delegate = Guard.shared   // kept alive by itself: a gesture holds its delegate weakly
                    swipe?.isEnabled = true
                }
                stack = navigation.navigationController
            }
        }
    }

    /// Lets a swipe back begin only where there's a screen to go back to.
    final class Guard: NSObject, UIGestureRecognizerDelegate {
        static let shared = Guard()

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let navigation = gesture.view.flatMap(Self.navigation(of:)) else { return false }
            return navigation.viewControllers.count > 1
        }

        /// The navigation controller whose view a swipe is on.
        private static func navigation(of view: UIView) -> UINavigationController? {
            var responder: UIResponder? = view
            while let next = responder {
                if let navigation = next as? UINavigationController { return navigation }
                responder = next.next
            }
            return nil
        }
    }
}
