import SwiftUI
import DesignTokens

/// Undo, with one look everywhere: an icon button labelled Undo. Where it sits says what it
/// takes back, for VoiceOver too (`accessibilityLabel`).
struct UndoButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Undo", systemImage: "arrow.uturn.backward")
                .labelStyle(.iconOnly)
                // A touch target each way (docs/design.md: "with a 44 pt target"), all of it the button's.
                .frame(minWidth: Sizing.minimumTarget, minHeight: Sizing.minimumTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)   // in a list, only the button takes the tap, not its row
    }
}
