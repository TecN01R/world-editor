import SwiftUI
import UIKit
import DesignTokens

/// The curve of the display's own corners, the Duo's rounded screen, as iOS reckons it: for a
/// view laid over the whole display, a corner concentric with its container is the display's
/// own (UIKit's `containerConcentric`, iOS 26). The content slid aside for a menu is rounded to
/// it, so it looks like the screen itself moved (Kevin, 2026-11-30: "just the outer curve ok?
/// So it looks like the curve of the duo screen"). Read by `DisplayShape.Probe`, laid over the
/// whole display; until then, and wherever iOS gives none, a sheet's corners.
@MainActor @Observable final class DisplayShape {
    static let shared = DisplayShape()

    /// The radius of the display's corners, in points.
    private(set) var corner: CGFloat = Radius.sheet

    /// A view over the whole display, drawing nothing, that finds the curve of its corners.
    struct Probe: UIViewRepresentable {
        func makeUIView(context: Context) -> ProbeView { ProbeView() }
        func updateUIView(_ view: ProbeView, context: Context) {}
    }

    final class ProbeView: UIView {
        /// What it last found.
        private var found: CGFloat?

        override init(frame: CGRect) {
            super.init(frame: frame)
            cornerConfiguration = .uniformCorners(radius: .containerConcentric())
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) { nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            let corner = effectiveRadius(corner: .topLeft)
            guard corner != found else { return }
            found = corner
            // TRIAL: what iOS gives, and over what (nothing, and the sheet's corners stay).
            trialLog(String(format: "DISPLAY corner %.1f pt over %.0f by %.0f", corner, bounds.width, bounds.height))
            if corner > 0 { DisplayShape.shared.corner = corner }
        }
    }
}
