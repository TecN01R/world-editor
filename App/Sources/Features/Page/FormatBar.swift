import SwiftUI
import UIKit
import DesignTokens
import WriterCore

/// The bar above the keyboard while a page is typed in (docs/design.md, The box): Bold, Italic,
/// bulleted and numbered list, plus Open while the caret is in a link; then, at its end, Focus
/// and Done (Kevin, 2026-11-23: "the focus button should move either into the same bar as the
/// formatting OR in its own button in line and next to it, maybe end aligned"). One glass
/// capsule with a small gap below it, kept to the trailing end of the page's column, so Done is
/// always in one place: with the keyboard in the title or a fact, it holds Done alone. The
/// formatting scrolls sideways when it doesn't fit, as in Notes; Focus and Done stay.
/// Customised at Kevin's request: the stock toolbar folds extra items into "•••" and spans
/// the whole keyboard.
///
/// Its buttons grow with the text size only so far, as a bar's do (`largestTextSize`,
/// `barHeight`): at the accessibility sizes the list symbols ran into each other and into Focus,
/// and Done was a tall oval (the first render of the two leaves, 2026-11-28). Past that,
/// pressing and holding a button shows it large (iOS's Large Content Viewer).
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

    private static let gap: CGFloat = Spacing.gap
    /// The largest text size the bar's symbols and words are set at: the largest at which each
    /// of its six buttons is still its least width, 56 pt. (Reckoned from the first render:
    /// the widest symbols, the lists', are 25 pt across at the default size, so about 28 pt
    /// here, with 14 pt each side.) With the room before the first, the six then take 346 pt
    /// of the 350 pt the bar has in the folded Duo's column. A size larger, the lists' buttons
    /// would need some 58 pt each, and the six all of the 350 pt or a little over.
    private static let largestTextSize = UIContentSizeCategory.extraLarge
    /// A touch target tall at the default text size, growing with Dynamic Type as the box's
    /// buttons do: to a quarter over a touch target, and no further.
    private var barHeight: CGFloat {
        min(UIFontMetrics.default.scaledValue(for: Sizing.minimumTarget, compatibleWith: traitCollection),
            Sizing.largestBarButton)
    }
    /// The text size the bar's words are set at: his own, up to `largestTextSize`.
    private var textSize: UITraitCollection {
        let size = traitCollection.preferredContentSizeCategory
        return traitCollection.modifyingTraits { traits in
            traits.preferredContentSizeCategory = size > Self.largestTextSize ? Self.largestTextSize : size
        }
    }
    private lazy var heightConstraint = capsule.heightAnchor.constraint(equalToConstant: barHeight)
    /// Where the capsule may be: the page's column (`Layout.column`) and, each side, as far
    /// again as Done's white shape is in from the capsule's end, so that shape ends on the
    /// column's edge.
    private let room = UILayoutGuide()
    private static let doneInset: CGFloat = Spacing.tight
    private static var mostRoom: CGFloat { Layout.measure + 2 * doneInset }
    private lazy var measure = room.widthAnchor.constraint(lessThanOrEqualToConstant: Self.mostRoom)
    private let capsule = UIVisualEffectView(effect: UIGlassEffect())
    /// The formatting, which scrolls when the column is too narrow for it.
    private let scroll = UIScrollView()
    private let stack = UIStackView()
    /// The room before the formatting's first button, which goes when the formatting does.
    private var beforeFormatting: [NSLayoutConstraint] = []
    /// Focus and Done, which stay.
    private let ends = UIStackView()
    private var buttons: [UIButton] = []
    private let focusButton: UIButton
    /// Open, while the caret is in a link.
    private var extra: UIButton?

    init(onAction: @escaping (Action) -> Void, onFocus: @escaping () -> Void, onDone: @escaping () -> Void) {
        focusButton = Self.button(symbol: Symbols.focus, label: "Focus Mode", action: onFocus)
        super.init(frame: CGRect(x: 0, y: 0, width: 320, height: 44 + Self.gap))
        buttons = [Self.button(symbol: "bold", label: "Bold") { onAction(.style(.bold)) },
                   Self.button(symbol: "italic", label: "Italic") { onAction(.style(.italic)) },
                   Self.button(symbol: "list.bullet", label: "Bulleted List") { onAction(.list(.bullet)) },
                   Self.button(symbol: "list.number", label: "Numbered List") { onAction(.list(.numbered)) }]

        capsule.cornerConfiguration = .capsule()
        capsule.clipsToBounds = true
        // Everything in the capsule is set no larger than this. The bar itself keeps the text
        // size he chose, which is what turns the Large Content Viewer on.
        capsule.maximumContentSizeCategory = Self.largestTextSize
        scroll.showsHorizontalScrollIndicator = false
        stack.axis = .horizontal
        ends.axis = .horizontal
        for v in [capsule, scroll, stack, ends] as [UIView] { v.translatesAutoresizingMaskIntoConstraints = false }
        scroll.addSubview(stack)
        capsule.contentView.addSubview(scroll)
        capsule.contentView.addSubview(ends)
        addSubview(capsule)
        addLayoutGuide(room)
        ends.addArrangedSubview(focusButton)
        ends.addArrangedSubview(Self.button(symbol: Symbols.done, label: "Done", prominent: true, action: onDone))

        let sides = 2 * (Layout.margin - Self.doneInset)
        let across = room.widthAnchor.constraint(equalTo: widthAnchor, constant: -sides)
        across.priority = .defaultHigh   // the page's width less what's kept at its sides, up to the measure
        let fit = scroll.widthAnchor.constraint(equalTo: stack.widthAnchor)
        fit.priority = .defaultHigh   // as wide as its buttons, until the column's width runs out
        let empty = stack.widthAnchor.constraint(equalToConstant: 0)
        empty.priority = .fittingSizeLevel   // no wider than its buttons, with none in it too
        let leading = stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor)
        beforeFormatting = [fit, leading]
        let content = capsule.contentView
        NSLayoutConstraint.activate([
            room.centerXAnchor.constraint(equalTo: centerXAnchor),
            across,
            measure,
            capsule.trailingAnchor.constraint(equalTo: room.trailingAnchor),
            capsule.leadingAnchor.constraint(greaterThanOrEqualTo: room.leadingAnchor),
            capsule.topAnchor.constraint(equalTo: topAnchor),
            heightConstraint,
            ends.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            ends.topAnchor.constraint(equalTo: content.topAnchor),
            ends.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: ends.leadingAnchor),
            scroll.topAnchor.constraint(equalTo: content.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            fit,
            empty,
            leading,
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
        ])
        arrange()
        tintAdjustmentMode = .normal   // stays bright while the @ menu is up, as in Notes
        addInteraction(UILargeContentViewerInteraction())   // press and hold at large text sizes
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (bar: FormatBar, _: UITraitCollection) in
            bar.heightConstraint.constant = bar.barHeight
            bar.measure.constant = Self.mostRoom
            bar.invalidateIntrinsicContentSize()
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: CGSize { CGSize(width: UIView.noIntrinsicMetric, height: barHeight + Self.gap) }

    /// Only the capsule takes touches; taps beside or below it reach the page.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        capsule.frame.contains(point)
    }

    /// A button of the bar: a symbol or words, a touch target at least. `prominent` for the
    /// one that finishes, Done: white, as Send is.
    private static func button(symbol: String? = nil, title: String? = nil, label: String, prominent: Bool = false,
                               action: @escaping () -> Void) -> UIButton {
        var config = UIButton.Configuration.plain()
        config.image = symbol.flatMap { UIImage(systemName: $0) }
        config.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(textStyle: .title3)
        config.title = title
        config.baseForegroundColor = prominent ? Ink.surface : .label
        config.cornerStyle = .capsule
        config.titleLineBreakMode = .byTruncatingTail   // one line; the bar scrolls instead
        config.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 14, bottom: 6, trailing: 14)
        if prominent {
            // Its tick in the leaf's own dark, drawn as it is: a template symbol inside the bar's
            // glass is recoloured for the glass, light on dark, and so vanished on Done's white
            // shape (first full render of the two leaves, 2026-11-28; it showed only with
            // Increase Contrast on, where the glass is plain). Dark only, so one colour.
            let dark = Ink.surface.resolvedColor(with: UITraitCollection { traits in
                traits.userInterfaceStyle = .dark
                traits.userInterfaceLevel = .elevated
            })
            config.image = config.image?.withTintColor(dark, renderingMode: .alwaysOriginal)
            // A white shape inside the capsule, at its end, following its curve.
            config.background.backgroundColor = Ink.emphasis
            config.background.backgroundInsets = NSDirectionalEdgeInsets(top: doneInset, leading: doneInset,
                                                                         bottom: doneInset, trailing: doneInset)
        }
        let b = UIButton(configuration: config, primaryAction: UIAction { _ in action() })
        b.accessibilityLabel = label
        // Pressed and held at the accessibility text sizes, where the bar no longer grows, it
        // shows large: its symbol as a symbol (Done's own is drawn dark, for its white shape).
        b.showsLargeContentViewer = true
        b.largeContentTitle = label
        b.largeContentImage = symbol.flatMap { UIImage(systemName: $0) }
        b.scalesLargeContentImage = true
        b.widthAnchor.constraint(greaterThanOrEqualToConstant: 56).isActive = true   // even slots, as in Notes
        b.setContentCompressionResistancePriority(.required, for: .horizontal)   // scroll, never squeeze
        if !prominent {
            b.configurationUpdateHandler = { b in
                b.configuration?.background.backgroundColor = b.isSelected ? .tertiarySystemFill : .clear
            }
        }
        return b
    }

    /// The writing has the keyboard: its formatting and Focus are offered. With the keyboard
    /// in the title or a fact, Done alone.
    var forWriting = true {
        didSet { if forWriting != oldValue { arrange() } }
    }

    /// Shows what the bar offers now: the formatting, with Open after it, and Focus; or neither.
    private func arrange() {
        for v in stack.arrangedSubviews { v.removeFromSuperview() }
        if forWriting {
            for v in buttons + (extra.map { [$0] } ?? []) { stack.addArrangedSubview(v) }
        }
        for constraint in beforeFormatting { constraint.constant = forWriting ? Spacing.gap : 0 }
        focusButton.isHidden = !forWriting
        scroll.contentOffset = .zero
    }

    /// The extra button beside formatting, so the bar's only rebuilt when it changes.
    private var shownExtra: String?

    /// Formatting, plus a button to open the link at the caret.
    func update(bold: Bool, italic: Bool, kind: ParagraphKind, open: OpenButton?) {
        for (b, on) in zip(buttons, [bold, italic, kind == .bullet, kind == .numbered]) { b.isSelected = on }
        let key = open.map { "\($0.name) \($0.page)" }
        guard key != shownExtra else { return }
        shownExtra = key
        extra = open.map { Self.button(for: $0, textSize: textSize) }
        arrange()
    }

    /// Open, for a link: its words at `textSize`, the bar's own, which stops growing where its
    /// symbols do.
    private static func button(for open: OpenButton, textSize: UITraitCollection) -> UIButton {
        let label = "Open \(open.name)"
        let b = button(title: label, label: label, action: open.action)
        // The page's name is the author's: New York; "Open" is the app's.
        var title = AttributedString("Open ")
        title.uiKit.font = .preferredFont(forTextStyle: .body, compatibleWith: textSize)
        var name = AttributedString(open.name)
        name.uiKit.font = .authored(.body, compatibleWith: textSize)
        b.configuration?.attributedTitle = title + name
        return b
    }
}
