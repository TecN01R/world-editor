import SwiftUI

/// A row's swipe to delete, as iOS has it: its destructive button, which takes the row away at
/// once, a full swipe as well (Kevin, 2026-12-02: "just build the list in the most ootb way
/// possible", after a question raised from the swipe came late or from the wrong place).
struct DeleteAction: View {
    let title: LocalizedStringKey
    let action: () -> Void

    init(_ title: LocalizedStringKey = "Delete", action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(title, systemImage: Symbols.delete, role: .destructive, action: action)
    }
}
