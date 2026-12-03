import SwiftUI

/// A row's swipe to delete that asks first, in iOS's red. It isn't the destructive role, with
/// which iOS takes the row away at once and the question went with it (Kevin, 2026-12-02:
/// "Never even got to tap delete bud").
struct DeleteAction: View {
    let title: LocalizedStringKey
    let action: () -> Void

    init(_ title: LocalizedStringKey = "Delete", action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(title, systemImage: Symbols.delete, action: action).tint(Color(uiColor: .systemRed))
    }
}
