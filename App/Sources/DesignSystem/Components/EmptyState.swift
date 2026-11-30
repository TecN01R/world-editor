import SwiftUI

/// What a screen says when there's nothing in it yet: iOS's own empty state, naming what's
/// missing ("No Pages Yet") and how it fills (docs/design.md, Names).
struct EmptyState: View {
    /// What's missing: "No Pages Yet".
    let missing: String
    /// How it fills.
    let fills: String

    var body: some View {
        ContentUnavailableView { Text(missing) } description: { Text(fills) }
    }
}
