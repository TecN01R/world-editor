import SwiftUI
import UIKit
import DesignTokens
import WriterCore

/// The bar above the keyboard while a page's writing is typed in (docs/design.md, The field):
/// Bold, Italic, bulleted and numbered list, plus Open while the caret is in a link, and
/// nothing else, as Notes' bar over its keyboard; like Notes', one capsule across the whole
/// width, its buttons spread evenly along it (Kevin's screenshot of Notes, 2026-12-01: "Notes
/// format bar"; ours had been a short capsule at the left). Focus and Done are in iOS's bar with the
/// page's other buttons (Kevin, 2026-12-01, asked how he'd reorganize them there: "Yes"). iOS's
/// own toolbar, in its Liquid Glass (Kevin, 2026-11-30: "should go back to stock Liquid Glass as
/// should everything else that's custom"); it was a capsule of the app's own drawing.
final class FormatBar: UIView {
    enum Action { case style(InlineStyle), list(ParagraphKind) }

    /// Open, for the link at the caret.
    struct OpenButton {
        /// The page's name.
        let name: String
        /// The page it opens, so a button is never reused for another page.
        let page: UUID
        let action: () -> Void
    }

    private let toolbar = UIToolbar()
    /// Bold, Italic and the two lists, each shown chosen while the caret's text is so.
    private var formatting: [UIBarButtonItem] = []
    /// Open, while the caret is in a link.
    private var extra: UIBarButtonItem?

    init(onAction: @escaping (Action) -> Void) {
        super.init(frame: CGRect(x: 0, y: 0, width: 320, height: Sizing.minimumTarget))
        formatting = [Self.item("bold", "Bold") { onAction(.style(.bold)) },
                      Self.item("italic", "Italic") { onAction(.style(.italic)) },
                      Self.item("list.bullet", "Bulleted List") { onAction(.list(.bullet)) },
                      Self.item("list.number", "Numbered List") { onAction(.list(.numbered)) }]
        toolbar.translatesAutoresizingMaskIntoConstraints = false
        addSubview(toolbar)
        NSLayoutConstraint.activate([
            toolbar.leadingAnchor.constraint(equalTo: leadingAnchor),
            toolbar.trailingAnchor.constraint(equalTo: trailingAnchor),
            toolbar.topAnchor.constraint(equalTo: topAnchor),
            toolbar.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        arrange()
        tintAdjustmentMode = .normal   // stays bright while the @ menu is up, as in Notes
    }
    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: toolbar.sizeThatFits(CGSize(width: bounds.width, height: .greatestFiniteMagnitude)).height)
    }

    private static func item(_ symbol: String, _ label: String, action: @escaping () -> Void) -> UIBarButtonItem {
        let item = UIBarButtonItem(image: UIImage(systemName: symbol), primaryAction: UIAction { _ in action() })
        item.accessibilityLabel = label
        return item
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        spread()
    }

    /// The formatting buttons given equal shares of the bar's width, so iOS draws them in one
    /// capsule across it (items side by side share one glass shape). With Open shown, each
    /// takes its own width, Open's name being of any length.
    private func spread() {
        let margins = toolbar.directionalLayoutMargins
        let room = bounds.width - margins.leading - margins.trailing - Spacing.inset * 2   // the capsule's own ends
        let share = extra == nil && room > 0 ? (room / CGFloat(formatting.count)).rounded(.down) : 0
        for item in formatting where item.width != share { item.width = share }
    }

    /// Shows what the bar offers now: the formatting, with Open after it.
    private func arrange() {
        toolbar.setItems(formatting + (extra.map { [$0] } ?? []) + [.flexibleSpace()], animated: false)
        setNeedsLayout()
    }

    /// The extra button beside formatting, so the bar's only rebuilt when it changes.
    private var shownExtra: String?

    /// Formatting, plus a button to open the link at the caret.
    func update(bold: Bool, italic: Bool, kind: ParagraphKind, open: OpenButton?) {
        for (item, on) in zip(formatting, [bold, italic, kind == .bullet, kind == .numbered]) { item.isSelected = on }
        let key = open.map { "\($0.name) \($0.page)" }
        guard key != shownExtra else { return }
        shownExtra = key
        extra = open.map { open in
            let item = UIBarButtonItem(title: "Open \(open.name)", primaryAction: UIAction { _ in open.action() })
            item.accessibilityLabel = "Open \(open.name)"
            return item
        }
        arrange()
    }
}
