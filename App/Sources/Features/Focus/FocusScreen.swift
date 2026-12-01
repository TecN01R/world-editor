import Combine
import SwiftUI
import UIKit
import DesignTokens

/// Focus mode over everything (docs/design.md; docs/focus-mode.md), shown by `AppShell` across
/// the whole display while `Navigator.focus` is on: the writing, one paragraph to a page, and its
/// two buttons, Exit Focus and Done, in iOS's bar (on the Duo, its side column under the clock,
/// where every screen's are; Kevin, 2026-12-01, of two circles the app set at the writing's top:
/// "Is iOS putting these buttons at the top or are we (and if so, should they be there?)"). The
/// bar shows on entering and then goes; a tap outside the text brings it back
/// (`Navigator.focusControls`, kept by `FocusEditor`). VoiceOver users always have it: hidden,
/// the buttons couldn't be reached.
///
/// Focus is for writing: the keyboard is up throughout. Exit Focus goes back to the page being
/// edited, which takes the keyboard over (`PageEditor`); Done, or the keyboard going away by
/// any other means, leaves Focus and Edit both, and the page is read again.
struct FocusScreen: View {
    @Environment(Navigator.self) private var navigator
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    var body: some View {
        @Bindable var navigator = navigator
        let showsControls = navigator.focusControls || voiceOver
        NavigationStack {
            FocusEditor(showsControls: $navigator.focusControls)
                .ignoresSafeArea()   // the whole display: the bar comes and goes over the writing, which never reflows
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Exit Focus", systemImage: Symbols.exitFocus, action: exitFocus)
                            .keyboardShortcut(.cancelAction)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done", systemImage: Symbols.done, action: done)
                    }
                }
                .toolbarVisibility(showsControls ? .visible : .hidden, for: .navigationBar)
        }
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
