import UIKit

/// Focus mode's dots, one per page of writing: iOS's own page control, upright at the page's
/// edge (Kevin, 2026-11-30: "should go back to stock Liquid Glass as should everything else
/// that's custom"). A tap or a drag along it moves between pages, and VoiceOver adjusts it.
final class ParagraphRail: UIPageControl {
    /// A page chosen on it.
    var onSelect: ((Int) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        direction = .topToBottom
        hidesForSinglePage = true
        backgroundStyle = .minimal
        addTarget(self, action: #selector(chosen), for: .valueChanged)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// How many pages there are and which is in front. (`empty` was the hand-drawn dots' hollow
    /// for a page with nothing on it yet; iOS's control has one kind of dot.)
    func update(count: Int, current: Int, empty: [Bool]) {
        numberOfPages = count
        currentPage = current
    }

    @objc private func chosen() { onSelect?(currentPage) }
}
