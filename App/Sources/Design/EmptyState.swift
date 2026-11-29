import SwiftUI
import DesignTokens

/// What a screen says while it has nothing to show (docs/design.md, Names): what's missing, and
/// how it fills, which is by talking. The app's own words, centred where the content will be.
struct EmptyState: View {
    /// What's missing: "No Pages Yet".
    let missing: String
    /// How it fills.
    let fills: String

    var body: some View {
        VStack(spacing: Spacing.gap) {
            Text(missing)
                .role(.heading)
                .accessibilityAddTraits(.isHeader)
            Text(fills)
                .role(.body)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
}
