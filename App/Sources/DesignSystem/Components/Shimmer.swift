import SwiftUI
import DesignTokens

/// A band of light sweeping across words while what they say is under way ("Thinking…",
/// "Adding to your pages…"), as Claude shows "Running" (Kevin's picture of it, 2026-11-30): the
/// letters a little dim, each lit as the band passes. SwiftUI's own way to draw text a glyph at a
/// time (`TextRenderer`). With Reduce Motion, or once done, the words stand plain.
private struct Shimmer: TextRenderer, Animatable {
    /// Where the band is: 0 before the words, 1 past them.
    var phase: Double
    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    /// How wide the band is, as a share of the words.
    private static let band = 0.3
    /// How bright the letters are away from the band.
    private static let dim = 0.45

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let lines = Array(layout)
        let left = lines.map { $0.typographicBounds.rect.minX }.min() ?? 0
        let right = lines.map { $0.typographicBounds.rect.maxX }.max() ?? 1
        let width = max(right - left, 1)
        let center = phase * (1 + 2 * Self.band) - Self.band
        for line in lines {
            for run in line {
                for glyph in run {
                    let at = (glyph.typographicBounds.rect.midX - left) / width
                    let light = max(0, 1 - abs(at - center) / Self.band)
                    var lit = context
                    lit.opacity = Self.dim + (1 - Self.dim) * light
                    lit.draw(glyph)
                }
            }
        }
    }
}

private struct Shimmering: ViewModifier {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = 0.0

    /// One sweep across the words, then the next.
    private static let sweep = Motion.arrival * 2.5

    func body(content: Content) -> some View {
        if active, !reduceMotion {
            content
                .textRenderer(Shimmer(phase: phase))
                .onAppear {
                    phase = 0
                    withAnimation(.linear(duration: Self.sweep).repeatForever(autoreverses: false)) { phase = 1 }
                }
        } else {
            content
        }
    }
}

extension View {
    /// The words in this view shimmer while `active` (`Shimmer`).
    func shimmering(_ active: Bool = true) -> some View { modifier(Shimmering(active: active)) }
}
