import SwiftUI
import UIKit
import DesignTokens

/// SwiftUI content of a known size in iOS's own zooming scroll view, as Photos zooms a picture
/// (Kevin, 2026-11-27, of Connections: "Won't the inability to zoom the connections be a
/// problem?"): pinch to zoom around the fingers, double-tap to zoom in, and again to see it all.
///
/// It opens with all of the content in view: at full size in the middle of the view where it
/// fits, else zoomed out until it does, with the screen's margin around it at every zoom. The
/// view is as wide as the screen it is in, so the content opens inside it whatever that screen's
/// width and place on the display, and still does after the Duo is folded or unfolded.
///
/// Zoomed out past `reach`, what the content holds is too small to touch. It is then made
/// without its controls (`content(false)`), and a tap brings the place tapped to full size.
///
/// The zoom is UIKit's, a transform on the content's view that SwiftUI isn't told of. So the
/// content is made of views, never one `Canvas` over all of it: a canvas draws only what it
/// takes to be on the display, at full size, and zoomed out the rest of it stayed blank.
struct ZoomingScroll<Content: View>: UIViewRepresentable {
    /// How big the content is at full size.
    let size: CGSize
    /// The zoom from which the content's controls are big enough to touch.
    let reach: CGFloat
    /// The content: with its controls where they can be touched, else only drawn.
    @ViewBuilder let content: (_ withinReach: Bool) -> Content

    func makeCoordinator() -> Coordinator { Coordinator(content: content) }

    func makeUIView(context: Context) -> SizedScrollView {
        let coordinator = context.coordinator
        let scroll = SizedScrollView()
        scroll.delegate = coordinator
        scroll.backgroundColor = .clear
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        scroll.maximumZoomScale = 2
        // Its insets are its own (`Coordinator.centre`): the margin, and what puts content
        // smaller than the view in its middle. The view itself is laid out clear of the edges.
        scroll.contentInsetAdjustmentBehavior = .never
        let host = coordinator.host
        host.view.backgroundColor = .clear
        host.view.clipsToBounds = false   // nothing a card draws is cut at the content's edge
        host.safeAreaRegions = []   // the content is laid out by its own coordinates, not the screen's edges
        host.view.frame = CGRect(origin: .zero, size: size)
        coordinator.size = size
        coordinator.reach = reach
        scroll.addSubview(host.view)
        scroll.contentSize = size
        let double = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.doubleTapped(_:)))
        double.numberOfTapsRequired = 2
        scroll.addGestureRecognizer(double)
        coordinator.tap.addTarget(coordinator, action: #selector(Coordinator.tapped(_:)))
        coordinator.tap.require(toFail: double)   // the first of two taps isn't a tap of its own
        scroll.addGestureRecognizer(coordinator.tap)
        // As it is first laid out, and whenever its screen changes size.
        scroll.onResize = { [weak coordinator] scroll in coordinator?.fit(scroll) }
        return scroll
    }

    func updateUIView(_ scroll: SizedScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.content = content
        coordinator.reach = reach
        if coordinator.size != size {
            coordinator.resize(to: size, in: scroll)   // the world grew, or the text size changed
        } else {
            coordinator.settled(scroll)   // the same size, at a `reach` that may be new
        }
        coordinator.show()
    }

    @MainActor final class Coordinator: NSObject, UIScrollViewDelegate {
        let host: UIHostingController<Content>
        var content: (Bool) -> Content
        var size: CGSize = .zero
        var reach: CGFloat = 1
        /// A tap where the content is too small to touch. Off while the content is within
        /// reach, where a tap is for what was tapped.
        let tap = UITapGestureRecognizer()
        /// Whether the content can be touched at the zoom the view has settled at: until it
        /// has been laid out, and so zoomed, it isn't.
        private var withinReach = false

        /// The side margin of every screen (docs/design.md, Space, shape and motion), kept around
        /// the content.
        private var margin: CGFloat { Spacing.margin }

        init(content: @escaping (Bool) -> Content) {
            self.content = content
            host = UIHostingController(rootView: content(false))
        }

        /// The content as it is now, with or without its controls.
        func show() { host.rootView = content(withinReach) }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { host.view }

        func scrollViewDidZoom(_ scrollView: UIScrollView) { centre(scrollView) }

        func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
            settled(scrollView)
        }

        /// The view has a size, or a new one, or the content has. The smallest zoom shows all
        /// of the content between the view's margins, and no further out; and a view that
        /// showed all of it, as it does when it opens, goes on showing all of it.
        func fit(_ scroll: UIScrollView) {
            let room = CGSize(width: scroll.bounds.width - 2 * margin, height: scroll.bounds.height - 2 * margin)
            guard room.width > 0, room.height > 0, size.width > 0, size.height > 0 else { return }
            let all = min(room.width / size.width, room.height / size.height, 1)
            // It showed all of the content (a view not yet zoomed has its zoom and its smallest
            // both at 1; the little over is for a pinch let go below the smallest zoom, which
            // springs back to it, give or take a rounding), or would now show more than all.
            let showsAll = scroll.zoomScale <= max(scroll.minimumZoomScale * 1.001, all)
            scroll.minimumZoomScale = all
            if showsAll { scroll.zoomScale = all }
            centre(scroll)
            if showsAll { scroll.contentOffset = CGPoint(x: -scroll.contentInset.left, y: -scroll.contentInset.top) }
            settled(scroll)
        }

        /// The content has a new size: at the zoom the view has, and then as `fit` leaves it.
        func resize(to size: CGSize, in scroll: UIScrollView) {
            self.size = size
            let zoom = scroll.zoomScale
            // (By its bounds and centre: a zoomed view's frame isn't its own to set.)
            host.view.bounds.size = size
            host.view.center = CGPoint(x: size.width * zoom / 2, y: size.height * zoom / 2)
            scroll.contentSize = CGSize(width: size.width * zoom, height: size.height * zoom)
            fit(scroll)
        }

        /// The zoom has come to rest (a pinch or a tap's zoom has ended, or `fit` has set it):
        /// the content is within reach or it isn't, and is made again when that changes.
        func settled(_ scroll: UIScrollView) {
            guard scroll.bounds.width > 0 else { return }   // not laid out yet: `fit` comes first
            let within = scroll.zoomScale >= reach
            tap.isEnabled = !within
            guard within != withinReach else { return }
            withinReach = within
            show()
        }

        /// The margin around the content at every zoom and, beyond it, what puts content
        /// smaller than the view in the view's middle.
        private func centre(_ scroll: UIScrollView) {
            let x = max(margin, (scroll.bounds.width - scroll.contentSize.width) / 2)
            let y = max(margin, (scroll.bounds.height - scroll.contentSize.height) / 2)
            let inset = UIEdgeInsets(top: y, left: x, bottom: y, right: x)
            if scroll.contentInset != inset { scroll.contentInset = inset }
        }

        /// A tap on content too small to touch: the place tapped comes to full size.
        @objc func tapped(_ tap: UITapGestureRecognizer) {
            guard let scroll = tap.view as? UIScrollView else { return }
            zoomIn(scroll, at: tap.location(in: host.view))
        }

        /// Zoomed out: in to full size where it was tapped. Otherwise: out to see it all.
        @objc func doubleTapped(_ tap: UITapGestureRecognizer) {
            guard let scroll = tap.view as? UIScrollView else { return }
            if scroll.zoomScale < 1 {
                zoomIn(scroll, at: tap.location(in: host.view))
            } else {
                scroll.setZoomScale(scroll.minimumZoomScale, animated: true)
            }
        }

        /// To full size, with `point` of the content in the middle of the view.
        private func zoomIn(_ scroll: UIScrollView, at point: CGPoint) {
            let width = scroll.bounds.width, height = scroll.bounds.height
            scroll.zoom(to: CGRect(x: point.x - width / 2, y: point.y - height / 2, width: width, height: height), animated: true)
        }
    }
}

/// A scroll view that says when its size has changed: as it is first laid out, and when the Duo
/// is folded, unfolded or turned.
final class SizedScrollView: UIScrollView {
    var onResize: ((UIScrollView) -> Void)?
    private var laidOut = CGSize.zero

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != laidOut else { return }
        laidOut = bounds.size
        onResize?(self)
    }
}
