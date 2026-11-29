import SwiftUI
import UIKit
import DesignTokens
import WriterCore

/// Where on a page editing starts: what he tapped where it was read (`EntryView`).
enum EditStart: Equatable {
    /// Its title.
    case title
    /// A fact that is typed: text, or a number.
    case field(UUID)
    /// Its writing, at the caret (`Library.cursor`).
    case writing
}

/// How far down one of World's screens he has scrolled. A page's is handed from the page read to
/// the page edited and back, so the page stays where it is when the keyboard comes and goes
/// (docs/design.md, World); and the fade under the line at the screen's head follows it
/// (`underRunningHead`).
@MainActor @Observable final class PageScroll {
    /// Points down from the screen's top. Not watched: it changes at every frame of a scroll.
    @ObservationIgnored var offset: CGFloat = 0 {
        didSet {
            // In eighths, so the fade is set again nine times as it comes in, not at every frame.
            let under = (max(0, min(1, offset / Self.comesIn)) * 8).rounded() / 8
            if under != underHead { underHead = under }
        }
    }
    /// How much of the fade under the screen's head shows, from none to all of it (0 to 1):
    /// none while the screen rests at its top, all once what heads the screen is going under.
    private(set) var underHead: CGFloat = 0

    /// How far the screen scrolls while the fade comes in, in points: less than the room above
    /// a title's letters (`PageMetrics.aboveTitle` and the title's own), so it's all there
    /// before anything reaches the head.
    private static let comesIn: CGFloat = 12
}

extension View {
    /// Keeps `scroll` up to date with how far down this scroll view is.
    func tracking(_ scroll: PageScroll) -> some View {
        onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, offset in
            scroll.offset = offset
        }
    }
}

/// Edit mode: the whole page with the keyboard up (docs/design.md, World), with real paragraph
/// spacing, lists and a formatting bar above the keyboard. Typing is native UITextView (undo,
/// autocorrect, dictation, selection all behave as iOS users expect). The keyboard leaving the
/// page ends it: Done in the bar, a swipe down on the keyboard, or a keyboard's own key.
struct PageEditor: UIViewRepresentable {
    @Environment(Library.self) private var library
    @Environment(Router.self) private var router
    /// Where the keyboard starts. Nil where nothing was tapped (a scene opens a page in Edit
    /// mode, `LaunchStart`): it waits for a tap.
    private let start: EditStart?
    private let scroll: PageScroll
    /// Steps into Focus mode: the bar's button, or ⇧⌘F.
    private let onFocus: () -> Void

    init(start: EditStart?, scroll: PageScroll, onFocus: @escaping () -> Void) {
        self.start = start
        self.scroll = scroll
        self.onFocus = onFocus
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(library: library, router: router, scroll: scroll, onFocus: onFocus)
    }

    func makeUIView(context: Context) -> PageView {
        let tv = PageTextView(usingTextLayoutManager: true)
        tv.delegate = context.coordinator
        tv.backgroundColor = .clear   // the page's screen shows the look's background (`lookBackground`)
        tv.alwaysBounceVertical = true
        tv.keyboardDismissMode = .interactive
        tv.textContainer.lineFragmentPadding = 0   // the writing lines up under the title and fields
        tv.linkTextAttributes = Look.link
        tv.accessibilityLabel = "Writing"          // as the title's is "Title"
        tv.allowsEditingTextAttributes = true      // ⌘B, ⌘I and the Format menu
        tv.textFormattingConfiguration = RichText.formatting
        tv.titleView = context.coordinator.titleView
        tv.onFocus = { [weak coordinator = context.coordinator] in coordinator?.onFocus() }
        tv.onReadingChange = { [weak coordinator = context.coordinator] in coordinator?.readingChanged() }
        // A fact he tapped to edit takes the keyboard itself, once its row is there.
        var startsIn: UUID?
        if case .field(let id)? = start, !library.document.isEmpty { startsIn = id }
        let fields = UIHostingController(rootView: PageFields(startsIn: startsIn) { [weak tv] in tv?.fieldsExtent = $0 }
            .environment(library).environment(router))
        fields.view.backgroundColor = .clear
        fields.safeAreaRegions = []
        tv.fieldsController = fields
        context.coordinator.textView = tv
        context.coordinator.render(selection: nil)
        context.coordinator.begin(start)
        let page = PageView(textView: tv, bar: context.coordinator.formatBar)
        page.onLayout = { [weak coordinator = context.coordinator] in coordinator?.pageLaidOut() }
        return page
    }

    func updateUIView(_ view: PageView, context: Context) {
        context.coordinator.onFocus = onFocus
        // Renamed from elsewhere (the companion filing "Her name is Florica", or its Undo):
        // the title shows it, unless the author is typing in it.
        let title = context.coordinator.titleView
        if !title.isFirstResponder { title.show(library.document.title) }
        context.coordinator.showChanges()
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        let library: Library
        let router: Router
        weak var textView: PageTextView?
        /// Replacing the text moves the selection; that isn't the user moving the caret.
        private var isRendering = false
        /// The paragraphs the text view holds, as last shown or typed: the page differing
        /// from them was changed by something else.
        private var shown: [Paragraph] = []
        private let scroll: PageScroll
        var onFocus: () -> Void
        /// The part of the page that has the keyboard: its writing, its title or a fact.
        private weak var typingIn: UIView?
        lazy var formatBar = FormatBar(onAction: { [weak self] action in self?.perform(action) },
                                       onFocus: { [weak self] in self?.onFocus() },
                                       onDone: { [weak self] in self?.done() })

        /// The page's title above its writing, wrapping as it does where the page is read.
        lazy var titleView: PageTitleView = {
            let title = PageTitleView(editable: true)
            title.show(library.document.title)
            title.onChange = { [weak self] text in self?.library.update { $0.setTitle(text) } }
            title.onReturn = { [weak self] in self?.textView?.becomeFirstResponder() }   // on to the writing
            return title
        }()

        init(library: Library, router: Router, scroll: PageScroll, onFocus: @escaping () -> Void) {
            self.library = library
            self.router = router
            self.scroll = scroll
            self.onFocus = onFocus
            super.init()
            // UIKit posts these on the main thread; selector observers go away with the coordinator.
            let center = NotificationCenter.default
            // Text size changed in Settings: set the page at the new size.
            center.addObserver(self, selector: #selector(textSizeChanged), name: UIContentSizeCategory.didChangeNotification, object: nil)
            // The page's writing, title or a field (all inside the text view) taking the
            // keyboard or giving it up.
            for name in [UITextView.textDidBeginEditingNotification, UITextField.textDidBeginEditingNotification] {
                center.addObserver(self, selector: #selector(beganEditing), name: name, object: nil)
            }
            for name in [UITextView.textDidEndEditingNotification, UITextField.textDidEndEditingNotification] {
                center.addObserver(self, selector: #selector(endedEditing), name: name, object: nil)
            }
            // Undo and Redo (iOS's for typing and styles, the page's own for lists): the page
            // as the text view now shows it.
            for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
                center.addObserver(self, selector: #selector(undid), name: name, object: nil)
            }
        }

        /// The writing's column and its type are the new size's: laying the page out again
        /// finds them changed and sets the writing by them (`readingChanged`). The title sets
        /// itself.
        @objc private func textSizeChanged() {
            textView?.setNeedsLayout()
        }

        @objc private func beganEditing(_ note: Notification) { editing(note, begins: true) }
        @objc private func endedEditing(_ note: Notification) { editing(note, begins: false) }

        /// A part of the page took the keyboard or gave it up. Given up, it's on another part
        /// of the page by the next turn of the main loop (the title's Return goes on to the
        /// writing), or has left the page.
        private func editing(_ note: Notification, begins: Bool) {
            guard let tv = textView, let view = note.object as? UIView, view.isDescendant(of: tv) else { return }
            if begins {
                typingIn = view
                showBar()
            } else if typingIn === view {
                typingIn = nil
                DispatchQueue.main.async { [weak self] in self?.keyboardLeft() }
            }
        }

        /// The bar shows while the page has the keyboard, with its formatting and Focus while
        /// that is in the writing. The `@` menu keeps clear of it.
        private func showBar() {
            guard let tv = textView else { return }
            (tv.superview as? PageView)?.showBar(typingIn != nil, forWriting: typingIn === tv)
            placeMentionMenu()
        }

        /// The keyboard has left the page (a swipe down on it, a keyboard's own key): Edit is
        /// over, and the page is read again. Not while the page itself sent it away: its own
        /// sheet or alert is up, after which iOS gives the keyboard back; nor when the writing
        /// has gone to Focus mode.
        private func keyboardLeft() {
            guard let tv = textView, typingIn == nil else { return }
            showBar()
            let presenting = tv.window?.rootViewController?.presentedViewController != nil
            guard let page = router.editing, page == library.selection, !router.focus,
                  library.fieldsRequest == nil, !presenting else { return }
            router.editing = nil
        }

        /// Done: the keyboard goes, and the page is read again.
        private func done() {
            textView?.window?.endEditing(true)
            router.editing = nil
        }

        /// The page was scrolled: where to, for the page read when Edit ends. The `@` menu
        /// stays by the caret.
        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            placeMentionMenu()
            guard let tv = textView, tv.hasOpened else { return }
            scroll.offset = tv.contentOffset.y + tv.adjustedContentInset.top
        }

        @objc private func undid(_ note: Notification) {
            guard let tv = textView, note.object as? UndoManager === tv.undoManager else { return }
            textViewDidChange(tv)
        }

        private var selection: Range<Int> {
            let r = textView?.selectedRange ?? NSRange()
            return r.location..<(r.location + r.length)
        }

        // MARK: Model → view

        /// Shows the page as stored, keeping the selection.
        func render(selection: NSRange?) {
            guard let tv = textView else { return }
            isRendering = true
            defer { isRendering = false }
            let doc = library.document
            let s = tv.reading.text(of: doc.paragraphs) { RichText.attributed($0, attributes: $1) }
            tv.attributedText = s
            shown = doc.paragraphs
            if let selection {   // within the text, which may now be shorter
                let start = min(selection.location, s.length)
                tv.selectedRange = NSRange(location: start, length: min(selection.length, s.length - start))
            }
            updateTypingAttributes()
            updateFormatBar()
        }

        /// The writing changed underneath (filing a description into this page, its Undo, a
        /// linked page renamed): shown as it is now, or the next keystroke would write the old
        /// text back over it. Not mid-word (marked text) or while Writing Tools works on it.
        func showChanges() {
            guard let tv = textView, tv.markedTextRange == nil, !tv.isWritingToolsActive,
                  library.document.paragraphs != shown else { return }
            render(selection: tv.selectedRange)
            tv.undoManager?.removeAllActions()   // its steps were for the old text
        }

        /// The writing's column, its screen or the text size changed (the Duo folded, unfolded
        /// or turned; a new size in Settings): the writing set for it, with what's typed next.
        func readingChanged() {
            restyle()
            updateTypingAttributes()
        }

        /// Sets the writing again by the text view's `reading` and as its paragraphs now follow
        /// one another, in place (`ReadingType.restyle`): the string isn't replaced, so Undo,
        /// the caret and text still being composed stay as they are.
        private func restyle() {
            guard let tv = textView else { return }
            let selection = tv.selectedRange
            guard tv.reading.restyle(tv.textStorage, trailingKind: library.document.paragraphs.last?.kind) else { return }
            if tv.selectedRange != selection { tv.selectedRange = selection }
        }

        /// New text takes the style before the caret and the caret paragraph's kind.
        private func updateTypingAttributes() {
            guard let tv = textView else { return }
            let paragraphs = library.document.paragraphs
            let (i, offset) = library.document.locate(tv.selectedRange.location)
            let p = paragraphs[i]
            let next = i + 1 < paragraphs.count ? paragraphs[i + 1].kind : nil
            tv.typingAttributes = tv.reading.typingAttributes(kind: p.kind, before: next, style: p.style(at: offset))
        }

        // MARK: View → model

        func textView(_ tv: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            if RichText.unlinkIfEditing(tv, range: range, replacement: text) { return false }
            // Return on an empty list item ends the list, as in Notes.
            guard text == "\n", range.length == 0 else { return true }
            let p = library.document.paragraphs[library.document.locate(range.location).index]
            guard p.kind.isList, p.text.isEmpty else { return true }
            toggleKind(p.kind, in: range.location..<range.location)
            return false
        }

        func textViewDidChange(_ tv: UITextView) {
            // An empty last line has no character to carry its list: the typing attributes
            // say it while the caret is there; otherwise it stays as it was.
            let atEnd = tv.selectedRange.location == tv.textStorage.length
            let trailing = atEnd ? RichText.kind(of: tv.typingAttributes[.paragraphStyle] as? NSParagraphStyle)
                                 : library.document.paragraphs.last?.kind ?? .body
            let paragraphs = RichText.paragraphs(from: tv.attributedText, trailingKind: trailing)
            library.update { $0.setParagraphs(paragraphs) }
            shown = library.document.paragraphs
            // A paragraph made, joined or brought back by Undo: the room under each goes by what
            // now follows it. Not mid-word, where an edit would disturb the keyboard.
            if tv.markedTextRange == nil { restyle() }
            updateFormatBar()
        }

        func textViewDidBeginEditing(_ tv: UITextView) {
            updateFormatBar()   // the @ menu can only appear once writing
        }
        func textViewDidEndEditing(_ tv: UITextView) {
            closeMentionMenu()
        }

        func textViewDidChangeSelection(_ tv: UITextView) {
            RichText.typeAsTheAuthor(tv)
            guard !isRendering else { return }
            let (i, offset) = library.document.locate(tv.selectedRange.location)
            library.cursor = (i, offset)
            updateFormatBar()
        }

        /// Holding a link: Open its page, as tapping it does when not writing.
        func textView(_ tv: UITextView, menuConfigurationFor textItem: UITextItem,
                      defaultMenu: UIMenu) -> UITextItem.MenuConfiguration? {
            guard case .link(let url) = textItem.content, let id = RichText.page(url) else { return .init(menu: defaultMenu) }
            guard let page = library.pages.first(where: { $0.id == id }) else { return nil }
            let open = UIAction(title: "Open “\(page.heading)”", image: UIImage(systemName: Symbols.open)) { [weak self] _ in
                self?.open(id)
            }
            return .init(menu: UIMenu(children: [open]))
        }

        /// Holding or selecting text: iOS's edit menu, its Format what pages keep: Bold and
        /// Italic, and the lists, ticked as the format bar shows them.
        func textView(_ tv: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
            let selected = range.location..<(range.location + range.length)
            let kind = library.document.paragraphs[library.document.locate(range.location).index].kind
            let lists = [(ParagraphKind.bullet, "Bulleted List", "list.bullet"), (.numbered, "Numbered List", "list.number")]
                .map { list, title, symbol in
                    UIAction(title: title, image: UIImage(systemName: symbol), state: kind == list ? .on : .off) { [weak self] _ in
                        self?.toggleKind(list, in: selected)
                        self?.updateFormatBar()
                    }
                }
            return RichText.editMenu(suggestedActions, more: lists)
        }

        /// Tapping a link opens its page.
        func textView(_ tv: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction) -> UIAction? {
            guard case .link(let url) = textItem.content, let page = RichText.page(url) else { return defaultAction }
            return UIAction { [weak self] _ in self?.open(page) }
        }

        // MARK: @ links

        private func open(_ page: UUID) {
            guard library.pages.contains(where: { $0.id == page }) else { return }
            DispatchQueue.main.async { [router] in router.follow(to: page) }   // this editor goes away
        }

        /// Turns the typed `@query` into a link to `page`, then a plain space.
        /// Typed into the text view like any text, so Undo takes it back.
        private func link(to page: UUID, title: String, replacing range: Range<Int>, in index: Int) {
            guard let tv = textView else { return }
            let start = library.document.paragraphStarts[index] + range.lowerBound
            tv.selectedRange = NSRange(location: start, length: range.count)
            tv.insertText(title + " ")
            tv.textStorage.addAttribute(.link, value: RichText.url(page),
                                        range: NSRange(location: start, length: title.utf16.count))
            textViewDidChange(tv)   // save the link with the text
            UISelectionFeedbackGenerator().selectionChanged()
        }

        /// The `@` menu: shown while the caret ends an `@query`, updated as it grows.
        private var mentionMenu: MentionMenu?

        private func updateMentionMenu(at caret: (index: Int, offset: Int)) {
            let sections = mentionSections(at: caret)
            guard let tv = textView, tv.window != nil, tv.isFirstResponder, !sections.isEmpty else { return closeMentionMenu() }
            if let menu = mentionMenu, menu.presentingViewController != nil {
                menu.sections = sections
                placeMentionMenu()
                return
            }
            var host = tv.window?.rootViewController
            while let next = host?.presentedViewController { host = next }
            let menu = MentionMenu()
            menu.sections = sections
            menu.popoverPresentationController?.sourceView = tv
            // Under it the page goes on as it was: typing, taps that move the caret, and the
            // bar over the keyboard.
            menu.popoverPresentationController?.passthroughViews = [tv.superview ?? tv]
            mentionMenu = menu
            guard placeMentionMenu() else {
                mentionMenu = nil   // nowhere by the caret yet: it comes at his next letter
                return
            }
            host?.present(menu, animated: true) { [weak self, weak menu] in self?.logMentionPlace(menu) }
        }

        /// TRIAL: where iOS put the list against what it was given, for the phone's log. What
        /// iOS keeps at the display's edges besides (`MentionMenu.kept`) has only been measured
        /// on the simulator.
        private func logMentionPlace(_ menu: MentionMenu?) {
            guard let menu, let window = menu.view.window, let popover = menu.popoverPresentationController else { return }
            trialLog("MENTION list at \(menu.view.convert(menu.view.bounds, to: nil)) asked \(menu.preferredContentSize)"
                     + " margins \(popover.popoverLayoutMargins) safe \(window.safeAreaInsets) window \(window.bounds.size)"
                     + " kept \(MentionMenu.kept(by: window.traitCollection))")
        }

        /// Puts the `@` menu by the caret, in the page's own leaf and clear of the bar over the
        /// keyboard (docs/design-review.md, 8 and 22): as wide as the page's column, its arrow
        /// at the caret (Kevin, 2026-11-22, chose the arrow), under the caret's line where two
        /// of its rows fit, else on the side with more room; and no taller than that room, its
        /// rows scrolling. The list is given its size and its side here, so it lies where the
        /// page means it to whatever iOS makes of the rest; the display's margins for it are
        /// drawn in to the column above the bar besides, should iOS move it at all (left to the
        /// whole display, iOS laid it across the fold and over the bar). Called whenever its
        /// place may have changed: its rows, the caret, the page scrolled or laid out again.
        /// Returns whether there is a place for it now.
        @discardableResult private func placeMentionMenu() -> Bool {
            guard let menu = mentionMenu, let tv = textView, let page = tv.superview as? PageView, let window = tv.window,
                  let popover = menu.popoverPresentationController, let end = tv.selectedTextRange?.end else { return false }
            let caret = tv.caretRect(for: end)
            // The page's column, from under the line at its head down to the bar, in the text
            // view's own coordinates (which scroll with it, as the caret's do).
            let side = (tv.bounds.width - Look.column(tv.bounds.width)) / 2
            let room = tv.convert(page.clearOfBar, from: page).insetBy(dx: side, dy: Spacing.gap)
            // What is left for its rows on each side of the caret's line, past its arrow.
            let under = room.maxY - caret.maxY - MentionMenu.arrow, over = caret.minY - MentionMenu.arrow - room.minY
            // The caret's line is out of sight, or there is no room either side of it. Scrolled
            // away by hand: no menu until he types on. Otherwise typing has just moved the line
            // and the page is about to bring it back into view: the menu waits where it is for
            // that scroll, which places it again.
            guard room.width > 0, caret.minY.isFinite, caret.maxY > room.minY, caret.minY < room.maxY,
                  max(under, over) > 0 else {
                if tv.isDragging || tv.isDecelerating { closeMentionMenu() }
                return false
            }
            let goesUnder = menu.showsLeast(within: under) || under >= over
            let size = CGSize(width: room.width, height: menu.height(within: goesUnder ? under : over))
            let arrow: UIPopoverArrowDirection = goesUnder ? .up : .down   // the arrow points back at the caret
            // The column above the bar, as margins in from the display's edges. iOS keeps a
            // popover inside the safe area and above the keyboard by itself, and a little in
            // from the leading edge besides (`MentionMenu.kept`), and takes these margins in
            // from there, so they are measured from there too. (Measured from the
            // display's foot instead, the keyboard's height was taken off twice: the list was
            // left a strip at the head of the page, 17 pt of it folded, and lay over the
            // title. Second render, 2026-11-28.)
            let column = tv.convert(room, to: nil), safe = window.safeAreaInsets
            let foot = min(window.bounds.maxY - safe.bottom, page.convert(page.keyboardLayoutGuide.layoutFrame, to: nil).minY)
            let kept = MentionMenu.kept(by: window.traitCollection)   // iOS's own, at the leading edge
            // No margin at the top: the list is no taller than the room over the caret's line,
            // so it never reaches the column's top, and what iOS keeps there besides (more than
            // the head of a page) would only take the last of its rows.
            let margins = UIEdgeInsets(top: 0, left: max(0, column.minX - safe.left - kept),
                                       bottom: max(0, foot - column.maxY),
                                       right: max(0, window.bounds.maxX - safe.right - column.maxX))
            // iOS keeps a popover on the side of the caret it came up on. Where the other side
            // is the one for it now (the keyboard has come up under a list that had the whole
            // page below the caret), it comes up again there.
            if menu.presentingViewController != nil, popover.permittedArrowDirections != arrow {
                mentionMenu = nil
                // (Once it has gone: brought up while the old one was still going, the new
                // one never came. Fourth render, 2026-11-29.)
                menu.dismiss(animated: false) { [weak self] in self?.updateFormatBar() }
                return false
            }
            guard menu.preferredContentSize != size || popover.sourceRect != caret || popover.popoverLayoutMargins != margins
            else { return true }
            menu.preferredContentSize = size
            popover.sourceRect = caret
            popover.permittedArrowDirections = arrow   // before it comes up: after, iOS doesn't ask again
            popover.popoverLayoutMargins = margins
            popover.containerView?.setNeedsLayout()   // a popover already up moves there
            return true
        }

        /// The page was laid out again (the keyboard came up under it, the Duo was folded or
        /// unfolded): the `@` menu's place is found again, once the writing has been set for
        /// the page's new size.
        func pageLaidOut() {
            guard mentionMenu != nil else { return }
            DispatchQueue.main.async { [weak self] in self?.placeMentionMenu() }
        }

        private func closeMentionMenu() {
            mentionMenu?.dismiss(animated: true)
            mentionMenu = nil
        }

        /// This page, then the others matching the `@query` at the caret (all of
        /// them for a bare `@`), then a new page by that name if none has it.
        private func mentionSections(at caret: (index: Int, offset: Int)) -> [[MentionMenu.Item]] {
            let doc = library.document, p = doc.paragraphs[caret.index]
            guard selection.isEmpty, p.link(at: caret.offset) == nil,
                  let mention = Mention.query(in: p.text, caret: caret.offset) else { return [] }
            func item(_ page: WriterCore.Document) -> MentionMenu.Item {
                // Its name as print sets it, as the page itself shows it; the link takes it as typed.
                MentionMenu.Item(title: Typeset.printed(page.heading), kind: library.type(of: page)?.name) { [weak self] in
                    self?.link(to: page.id, title: page.heading, replacing: mention.range, in: caret.index)
                }
            }
            var others = library.pages
                .filter { $0.id != doc.id && !$0.heading.isEmpty && Mention.matches(mention.query, $0.heading) }
                .map(item)
            let title = mention.query.trimmingCharacters(in: .whitespaces)
            if !title.isEmpty, !library.pages.contains(where: { $0.heading.localizedCaseInsensitiveCompare(title) == .orderedSame }) {
                others.append(MentionMenu.Item(title: "Create page “\(title)”", creates: true, creating: title) { [weak self] in
                    guard let self else { return }
                    link(to: library.addPage(titled: title), title: title, replacing: mention.range, in: caret.index)
                })
            }
            // This page by its title: an untitled page's heading is its own first line, @query and all.
            let current = !doc.heading.isEmpty && (mention.query.isEmpty || Search.range(of: mention.query, in: doc.title) != nil)
                ? [item(doc)] : []
            return [current, others].filter { !$0.isEmpty }
        }

        // MARK: Formatting

        private func perform(_ action: FormatBar.Action) {
            guard let tv = textView else { return }
            switch action {
            case .style(let style):
                // iOS's own Bold and Italic, as ⌘B, ⌘I and the edit menu's Format: Undo takes
                // them back, and with nothing selected they're for what's typed next.
                if style == .bold { tv.toggleBoldface(nil) } else { tv.toggleItalics(nil) }
                if !selection.isEmpty { textViewDidChange(tv) }
            case .list(let kind):
                toggleKind(kind, in: selection)
            }
            updateFormatBar()
            UISelectionFeedbackGenerator().selectionChanged()
        }

        /// Makes the paragraphs in `range` a `kind` list, or plain when all already are, as one
        /// step Undo takes back.
        private func toggleKind(_ kind: ParagraphKind, in range: Range<Int>) {
            let before = library.document.paragraphs
            library.update { $0.toggleKind(kind, in: range) }
            render(selection: textView?.selectedRange)
            undoably(back: before, named: kind == .numbered ? "Numbered List" : "Bulleted List")
        }

        /// Registers putting the page's paragraphs back as they were, and redoing it the same way.
        private func undoably(back paragraphs: [Paragraph], named name: String) {
            guard let undo = textView?.undoManager else { return }
            undo.registerUndo(withTarget: self) { coordinator in
                let now = coordinator.library.document.paragraphs
                coordinator.library.update { $0.setParagraphs(paragraphs) }
                coordinator.render(selection: coordinator.textView?.selectedRange)
                coordinator.undoably(back: now, named: name)
            }
            undo.setActionName(name)
        }

        private func updateFormatBar() {
            guard let tv = textView else { return }
            let doc = library.document, range = selection
            func active(_ style: InlineStyle) -> Bool {
                range.isEmpty ? RichText.style(of: tv.typingAttributes[.font] as? UIFont).contains(style)
                              : doc.has(style, in: range)
            }
            let caret = doc.locate(range.lowerBound)
            let p = doc.paragraphs[caret.index]
            // Caret in a link: a button to open its page (tapping the link itself may just place the caret).
            let linked = range.isEmpty ? p.link(at: caret.offset).flatMap { link in library.pages.first { $0.id == link.page } } : nil
            let open = linked.map { page in
                FormatBar.OpenButton(name: page.heading, page: page.id) { [weak self] in
                    self?.open(page.id)
                }
            }
            formatBar.update(bold: active(.bold), italic: active(.italic), kind: p.kind, open: open)
            updateMentionMenu(at: caret)
        }

        /// Edit begins: the caret where he tapped the writing or last wrote in it
        /// (`Library.cursor`, which Focus mode keeps too); then, once the page is laid out, the
        /// page where it was scrolled to while read, and the keyboard where he tapped (`start`).
        /// A new page starts in its title, as a new note does in Notes.
        func begin(_ start: EditStart?) {
            guard let tv = textView else { return }
            let doc = library.document
            let p = min(library.cursor.paragraph, doc.paragraphs.count - 1)
            let loc = doc.paragraphStarts[p] + min(library.cursor.offset, doc.paragraphs[p].length)
            tv.selectedRange = NSRange(location: loc, length: 0)
            updateTypingAttributes()
            let start = doc.isEmpty ? .title : start
            tv.onOpen = { [weak self, weak tv] in
                guard let self, let tv else { return }
                tv.scroll(to: scroll.offset)
                switch start {
                case .title:
                    titleView.selectedRange = NSRange(location: (titleView.text as NSString).length, length: 0)
                    titleView.becomeFirstResponder()
                case .writing:
                    tv.becomeFirstResponder()
                    tv.scrollRangeToVisible(tv.selectedRange)
                case .field, nil: break   // the fact takes the keyboard itself (`PageFields`); a scene's waits for its tap
                }
            }
        }
    }
}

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
    /// Where the capsule may be: the page's column (`Look.column`) and, each side, as far
    /// again as Done's white shape is in from the capsule's end, so that shape ends on the
    /// column's edge.
    private let room = UILayoutGuide()
    private static let doneInset: CGFloat = Spacing.tight
    private static var mostRoom: CGFloat { Look.measure + 2 * doneInset }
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

        let sides = 2 * (Look.margin - Self.doneInset)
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
/// (`Look.column`), down the page by `PageMetrics` as where the page is read (`EntryView`). It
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
        SceneMetrics.report(self, as: .writing)   // measured in a scene (Scenes/)
        #endif
        guard let title = titleView else { return }
        // The title, fields and writing share the reading column's left edge.
        let column = Look.column(bounds.width)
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
