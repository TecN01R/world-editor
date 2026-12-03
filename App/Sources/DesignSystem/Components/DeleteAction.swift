import SwiftUI
import DesignTokens

/// A row's swipe to delete, as iOS draws it, in its red (Kevin, 2026-11-30, of it covered by the
/// app's own controls: "This action should go back to stock Liquid Glass"). It asks first, so it
/// isn't the destructive role, which has iOS take the row away at once: the row went, came back
/// as nothing was deleted, and took the question with it before it could be answered (Kevin,
/// 2026-12-02: "Never even got to tap delete bud"). The question waits for the swipe to close.
struct DeleteAction: View {
    let title: LocalizedStringKey
    let action: () -> Void

    init(_ title: LocalizedStringKey = "Delete", action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(title, systemImage: Symbols.delete) { askOnceClosed(action) }
            .tint(Color(uiColor: .systemRed))
    }
}

/// Runs `ask` once a row's swipe or held menu has finished closing, so the action sheet it
/// raises can grow out of the row: raised while the row was still moving, the sheet went with it
/// (Kevin, 2026-12-02: "The sheet immediately cancels out"), and raised from the list instead it
/// didn't come from the row ("this popover ... does not emanate from it").
@MainActor func askOnceClosed(_ ask: @escaping () -> Void) {
    DispatchQueue.main.asyncAfter(deadline: .now() + Motion.standard + Motion.quick, execute: ask)
}
