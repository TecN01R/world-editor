import SwiftUI

/// Focus mode over both leaves (docs/design.md; docs/focus-mode.md): shown by `Leaves` across
/// the whole display while `Router.focus` is on. Until the page's editor hands it over, Focus
/// mode still draws inside the page being edited (`EditorView`), and this shows nothing.
struct FocusScreen: View {
    var body: some View { EmptyView() }
}
