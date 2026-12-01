import SwiftUI
import DesignTokens

extension View {
    /// What the search found, marked a moment as it comes into view (a message opened from the
    /// sidebar's search: Kevin, 2026-11-30, "Jump to message?"): a wash of the accent behind it.
    func foundMark(_ shown: Bool) -> some View {
        background {
            if shown {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .fill(.tint.opacity(0.18))
                    .padding(-Spacing.gap)
                    .transition(.opacity)
            }
        }
    }
}
