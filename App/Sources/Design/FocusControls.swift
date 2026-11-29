import SwiftUI
import DesignTokens

/// Focus mode's two controls (docs/design.md, The few controls outside the box; docs/focus-mode.md):
/// Exit Focus and Done, drawn over the writing as glass circles a touch target across, growing
/// with the text size. Done is the one that finishes: white, as Send is.
struct FocusControls: View {
    /// Back to the page being edited.
    let exitFocus: () -> Void
    /// The keyboard away, and the page read again.
    let done: () -> Void
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = Sizing.minimumTarget

    var body: some View {
        GlassEffectContainer {
            HStack(spacing: Spacing.gap) {
                Button(action: exitFocus) { symbol("Exit Focus", Symbols.exitFocus).foregroundStyle(.emphasis) }
                    .glassEffect(.regular.interactive(), in: .circle)
                    .keyboardShortcut(.cancelAction)
                Button(action: done) { symbol("Done", Symbols.done).fontWeight(.semibold).foregroundStyle(.surface) }
                    .glassEffect(.regular.tint(.emphasis).interactive(), in: .circle)
            }
        }
    }

    /// A control's one symbol, named for VoiceOver, the whole circle taking the tap.
    private func symbol(_ title: LocalizedStringKey, _ name: String) -> some View {
        Label(title, systemImage: name)
            .labelStyle(.iconOnly)
            .frame(width: size, height: size)
            .contentShape(.circle)
    }
}
