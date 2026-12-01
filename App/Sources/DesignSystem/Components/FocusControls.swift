import SwiftUI
import DesignTokens

/// Focus mode's two controls (docs/design.md, The few controls; docs/focus-mode.md): Exit Focus
/// and Done, over the writing, in iOS's own glass buttons. Done is the one that finishes:
/// prominent, white, as Send is.
struct FocusControls: View {
    /// Back to the page being edited.
    let exitFocus: () -> Void
    /// The keyboard away, and the page read again.
    let done: () -> Void

    var body: some View {
        GlassEffectContainer {
            HStack(spacing: Spacing.gap) {
                Button("Exit Focus", systemImage: Symbols.exitFocus, action: exitFocus)
                    .buttonStyle(.glass)
                    .keyboardShortcut(.cancelAction)
                Button("Done", systemImage: Symbols.done, action: done)
                    .fontWeight(.semibold)
                    .buttonStyle(.glassProminent)
            }
            .labelStyle(.iconOnly)
            .buttonBorderShape(.circle)
            .controlSize(.large)
        }
    }
}
