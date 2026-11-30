import SwiftUI
import UIKit

/// The one button that finishes or is chosen: iOS's prominent glass, white as every control is
/// (`Ink`), its words or symbol in the page's dark. iOS draws them white, for a coloured button,
/// and on the app's white they vanished (Kevin, 2026-11-30: "I can't tell what the label says
/// because it's all white").
extension View {
    func prominentGlass() -> some View {
        buttonStyle(ProminentGlass())
    }
}

private struct ProminentGlass: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            configuration.label.foregroundStyle(.surface)
        }
        .buttonStyle(.glassProminent)
    }
}

extension UIBarButtonItem {
    /// The same in a UIKit bar: prominent, its symbol drawn in the page's dark.
    func prominent() {
        style = .prominent
        let dark = Ink.surface.resolvedColor(with: UITraitCollection { traits in
            traits.userInterfaceStyle = .dark
            traits.userInterfaceLevel = .elevated
        })
        image = image?.withTintColor(dark, renderingMode: .alwaysOriginal)
    }
}
