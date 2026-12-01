import SwiftUI
import UIKit
import DesignTokens

extension View {
    /// Sets a bar of the app's own at the foot of a screen level with iOS's button there (the
    /// search button at the foot of the Duo's column): a capsule `height` tall has its middle
    /// on the button's (Kevin, 2026-11-30, of the message field standing higher than search:
    /// "Should the input and the search not be aligned"). With the keyboard up there's no
    /// button beside it, and it keeps the usual space over the keyboard.
    func atBarFoot(height: CGFloat) -> some View { modifier(AtBarFoot(height: height)) }
}

private struct AtBarFoot: ViewModifier {
    let height: CGFloat
    @State private var keyboardUp = false

    func body(content: Content) -> some View {
        content
            .padding(.top, Spacing.inset)
            .padding(.bottom, keyboardUp ? Spacing.inset : Layout.footButtonMiddle - height / 2)
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardUp = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardUp = false }
    }
}
