import SwiftUI

/// A row's swipe to delete, as iOS draws it, in its red (Kevin, 2026-11-30, of it covered by the
/// app's own controls: "This action should go back to stock Liquid Glass").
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
