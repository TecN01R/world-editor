import SwiftUI

/// A row's swipe to delete, in iOS's red. Where it asks first, it isn't the destructive role,
/// with which iOS takes the row away at once and the question went with it (Kevin, 2026-12-02:
/// "Never even got to tap delete bud"); where it doesn't ask, it is (`asks: false`).
struct DeleteAction: View {
    let title: LocalizedStringKey
    var asks = true
    let action: () -> Void

    init(_ title: LocalizedStringKey = "Delete", asks: Bool = true, action: @escaping () -> Void) {
        self.title = title
        self.asks = asks
        self.action = action
    }

    var body: some View {
        if asks {
            Button(title, systemImage: Symbols.delete, action: action).tint(Color(uiColor: .systemRed))
        } else {
            Button(title, systemImage: Symbols.delete, role: .destructive, action: action)
        }
    }
}
