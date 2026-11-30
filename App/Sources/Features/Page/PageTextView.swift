import SwiftUI
import UIKit
import DesignTokens
import WriterCore

/// The page: its text view, with the format bar floating just above the
/// keyboard while the page is typed in. The bar is part of the page, not the keyboard's
/// accessory view: an accessory counts as keyboard, which takes room from what's above it
/// on the Duo (Notes does the same).
final class PageView: UIView {
    let textView: PageTextView
    private let bar: FormatBar
    /// The page was laid out: its size or its bar's place may have changed.
    var onLayout: (() -> Void)?

    /// The part of the page clear of the bar over the keyboard, in the page's own coordinates:
    /// all of it while the bar is away.
    var clearOfBar: CGRect {
        var clear = bounds
        if !bar.isHidden, bar.frame.height > 0 { clear.size.height = max(0, min(bounds.maxY, bar.frame.minY) - bounds.minY) }
        return clear
    }

    init(textView: PageTextView, bar: FormatBar) {
        self.textView = textView
        self.bar = bar
        super.init(frame: .zero)
        keyboardLayoutGuide.followsUndockedKeyboard = true
        for v in [textView, bar] as [UIView] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
        NSLayoutConstraint.activate([
            textView.leadingAnchor.constraint(equalTo: leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: trailingAnchor),
            textView.topAnchor.constraint(equalTo: topAnchor),
            textView.bottomAnchor.constraint(equalTo: bottomAnchor),
            bar.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor),
            bar.bottomAnchor.constraint(equalTo: keyboardLayoutGuide.topAnchor),
        ])
        showBar(false, forWriting: true)
        // Tells the text view the bar floats over its bottom edge, so iOS
        // softens the writing under it, as under a stock toolbar (scroll edge
        // effect). "Automatic" would resolve to none without a stock toolbar.
        let edge = UIScrollEdgeElementContainerInteraction()
        edge.scrollView = textView
        edge.edge = .bottom
        bar.addInteraction(edge)
        textView.bottomEdgeEffect.style = .soft
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let height = bar.isHidden ? 0 : bar.intrinsicContentSize.height   // follows Dynamic Type
        if textView.barHeight != height { textView.barHeight = height }
        onLayout?()
    }

    /// The bar shows only while the page has the keyboard, like the keyboard it sits on:
    /// `forWriting` with its formatting and Focus, for the title or a fact with Done alone.
    func showBar(_ shown: Bool, forWriting: Bool) {
        bar.forWriting = forWriting
        bar.isHidden = !shown
        textView.barHeight = shown ? bar.intrinsicContentSize.height : 0
    }
}

/// The page's text view: the writing, with the title and fields above it in the reading column
/// (`Layout.column`), down the page by `PageMetrics` as where the page is read (`EntryView`). It
/// lays them out whenever its width changes (rotation, fold), and says when the writing's lines
/// are to be set again for it (`onReadingChange`).
final class PageTextView: PlainPasteTextView {
    /// HIG text fields: a Clear button at the trailing end. SwiftUI has no modifier for it,
    /// so the page's fields take UIKit's own, set once for every page.
    private static let clearButtons: Void = {
        UITextField.appearance(whenContainedInInstancesOf: [PageTextView.self]).clearButtonMode = .whileEditing
    }()

    override init(frame: CGRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        keyboardLayoutGuide.followsUndockedKeyboard = true
        _ = Self.clearButtons
        // Leaving the app, iOS lays the page out for the app switcher's snapshots, at full
        // width as if the companion were closed, and coming back it kept those margins beside
        // the companion (Kevin, 2026-11-24): back in front, it's laid out at its real width.
        NotificationCenter.default.addObserver(self, selector: #selector(layOutAgain),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc private func layOutAgain() { setNeedsLayout() }

    /// ⇧⌘F steps into Focus mode while writing (listed when ⌘ is held).
    var onFocus: (() -> Void)?
    override var keyCommands: [UIKeyCommand]? {
        let focus = UIKeyCommand(title: "Focus Mode", action: #selector(enterFocus), input: "f", modifierFlags: [.command, .shift])
        return (super.keyCommands ?? []) + [focus]
    }
    @objc private func enterFocus() { onFocus?() }

    var titleView: PageTitleView? {
        didSet { oldValue?.removeFromSuperview(); titleView.map(addSubview) }   // scrolls with the page
    }

    /// The page's type and fields (SwiftUI), under the title; scrolls with the page.
    var fieldsController: UIViewController? {
        didSet { oldValue?.view.removeFromSuperview(); fieldsController.map { addSubview($0.view) } }
    }

    /// The fields join the screen's view controller, so their menus and
    /// date picker can present.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard let fields = fieldsController else { return }
        if window == nil {
            fields.willMove(toParent: nil)
            fields.removeFromParent()
            return
        }
        var responder = next
        while let r = responder, !(r is UIViewController) { responder = r.next }
        guard fields.parent == nil, let parent = responder as? UIViewController else { return }
        parent.addChild(fields)
        fields.didMove(toParent: parent)
    }
    /// Where the fields end, so the writing starts after them.
    var fieldsExtent = PageFields.Extent() { didSet { if fieldsExtent != oldValue { setNeedsLayout() } } }

    /// How the writing was set at the last layout; nil before the first. Optional on purpose:
    /// iOS makes this view through `usingTextLayoutManager:`, which doesn't run the class's
    /// property initialisers, so a stored default starts as zeroes. As a `ReadingType` that
    /// was a null font, and the editor died setting any page with writing (found by the
    /// first render of the editor's scenes, 2026-11-28).
    private var laidOut: ReadingType?
    /// How the writing is set for the column it has (`ReadingType`): as last laid out, or,
    /// before the first layout, for a column with no width yet.
    var reading: ReadingType { laidOut ?? ReadingType(columnWidth: 0, displayScale: 0) }
    /// `reading` changed: the column's width (the Duo folded, unfolded or turned), the screen
    /// or the text size. The writing is to be set by it again.
    var onReadingChange: (() -> Void)?

    /// The format bar's height while it floats over the bottom of the page.
    var barHeight: CGFloat = 0 { didSet { setNeedsLayout() } }

    /// Called once, a turn of the main loop after the page is first laid out whole (its fields'
    /// height known): the editor then scrolls it to where it was being read, and puts the
    /// keyboard where he tapped.
    var onOpen: (() -> Void)?
    /// `onOpen` has been called: from then on, where the page is scrolled to is his doing.
    private(set) var hasOpened = false

    /// Scrolls the page `offset` points down from its top, or as far as it goes. All of the
    /// writing is laid out first: TextKit only estimates the height of what it hasn't reached,
    /// and by an estimate the page would land somewhere else.
    func scroll(to offset: CGFloat) {
        guard offset > 0 else { return }
        if let layout = textLayoutManager { layout.ensureLayout(for: layout.documentRange) }
        layoutIfNeeded()
        let top = -adjustedContentInset.top
        let bottom = max(top, contentSize.height + adjustedContentInset.bottom - bounds.height)
        contentOffset.y = min(top + offset, bottom)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        #if DEBUG
        SceneMetrics.report(self, as: .writing)   // measured in a scene (Debug/Scenes/)
        #endif
        guard let title = titleView else { return }
        // The title, fields and writing share the reading column's left edge.
        let column = Layout.column(bounds.width)
        let side = (bounds.width - column) / 2
        title.frame = CGRect(x: side, y: PageMetrics.aboveTitle, width: column, height: title.height(in: column))
        var top = title.frame.maxY + PageMetrics.aboveWriting   // where the writing starts
        if let fields = fieldsController?.view {
            // The fields start at the title: the kind's line keeps its own gap above it.
            fields.frame = CGRect(x: side, y: title.frame.maxY, width: column, height: fieldsExtent.height)
            top = fields.frame.maxY + fieldsExtent.gapBelow
        }

        let inset = UIEdgeInsets(top: top, left: side, bottom: PageMetrics.bottom, right: side)
        if textContainerInset != inset { textContainerInset = inset }

        let reading = ReadingType(columnWidth: column, displayScale: traitCollection.displayScale)
        if reading != laidOut {
            laidOut = reading
            onReadingChange?()
        }

        // The format bar floats over the bottom of the page (which stops at the
        // keyboard, though any part still under it counts); keep everything
        // scrollable above them, with a line more while the bar shows: iOS softens
        // what sits just above a floating bar, and the line being typed came out
        // half blurred under it.
        let covered = max(0, bounds.maxY - keyboardLayoutGuide.layoutFrame.minY) + barHeight
            + (barHeight > 0 ? reading.lineHeight : 0)
        if contentInset.bottom != covered {
            let more = covered > contentInset.bottom
            contentInset.bottom = covered
            verticalScrollIndicatorInsets.bottom = covered
            // The keyboard came up over where he's writing (he tapped a line low on the page
            // to edit it): the caret comes up clear of it.
            if more, isFirstResponder { scrollRangeToVisible(selectedRange) }
        }

        if let opened = onOpen, fieldsExtent.height > 0, bounds.height > 0 {
            onOpen = nil
            DispatchQueue.main.async { [weak self] in
                self?.hasOpened = true
                opened()
            }
        }
    }
}
