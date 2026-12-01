import Combine
import SwiftUI
import UIKit
import DesignTokens

/// Focus mode over everything (docs/design.md; docs/focus-mode.md), shown by `AppShell` across
/// the whole display while `Navigator.focus` is on: the writing, one paragraph to a page, and its
/// two controls drawn over it at the top trailing corner, Exit Focus and Done. They show on
/// entering and then fade; a tap outside the text brings them back (`Navigator.focusControls`,
/// kept by `FocusEditor`). VoiceOver users always have them: hidden, they couldn't be reached.
///
/// Focus is for writing: the keyboard is up throughout. Exit Focus goes back to the page being
/// edited, which takes the keyboard over (`PageEditor`); Done, or the keyboard going away by
/// any other means, leaves Focus and Edit both, and the page is read again.
struct FocusScreen: View {
    @Environment(Navigator.self) private var navigator
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    /// How much of the writing's page lies outside the display's safe area at each edge (the
    /// Duo's column for the clock, the home indicator): the page fills the display, and the
    /// controls keep clear of what iOS keeps.
    @State private var outside = EdgeInsets()

    var body: some View {
        @Bindable var navigator = navigator
        let showsControls = navigator.focusControls || voiceOver
        FocusEditor(showsControls: $navigator.focusControls, outside: $outside)
            .overlay(alignment: .topTrailing) {
                FocusControls(exitFocus: exitFocus, done: done)
                    .padding(Spacing.inset)
                    .padding(outside)
                    .opacity(showsControls ? 1 : 0)
                    .allowsHitTesting(showsControls)
            }
            .ignoresSafeArea()   // the whole display: the controls draw over the writing, which never reflows
            .accessibilityAddTraits(.isModal)   // nothing under it is VoiceOver's while it's up
            // Focus is for writing, so the keyboard going down (Done, or swiped away) leaves it (Kevin).
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in leave() }
            // And Edit ending by any other way takes Focus with it.
            .onChange(of: navigator.editing) { _, editing in
                if editing == nil { navigator.focus = false }
            }
    }

    /// Back to the page being edited, the keyboard still up.
    private func exitFocus() {
        withAnimation(.smooth(duration: Motion.standard)) { navigator.focus = false }
    }

    /// Closes the keyboard (the iPhone keyboard has no key for it), which leaves Focus.
    private func done() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        leave()   // now, not when the keyboard's notice arrives
    }

    /// Out of Focus and of Edit together, so the page under it is read and doesn't take the
    /// keyboard back.
    private func leave() {
        guard navigator.focus else { return }
        withAnimation(.smooth(duration: Motion.standard)) {
            navigator.editing = nil
            navigator.focus = false
        }
    }
}
