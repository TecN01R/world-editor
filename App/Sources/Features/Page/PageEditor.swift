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
/// (docs/design.md, World).
@MainActor final class PageScroll {
    /// Points down from the screen's top. Not watched: it changes at every frame of a scroll.
    var offset: CGFloat = 0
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
    @Environment(Navigator.self) private var navigator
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
        Coordinator(library: library, navigator: navigator, scroll: scroll, onFocus: onFocus)
    }

    func makeUIView(context: Context) -> PageView {
        let tv = PageTextView(usingTextLayoutManager: true)
        tv.delegate = context.coordinator
        PageFind.register(tv, for: library.document.id)
        tv.backgroundColor = .clear   // the page's screen shows iOS's background behind it
        tv.alwaysBounceVertical = true
        tv.keyboardDismissMode = .interactive
        tv.textContainer.lineFragmentPadding = 0   // the writing lines up under the title and fields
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
            .environment(library).environment(navigator))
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
        let navigator: Navigator
        weak var textView: PageTextView?
        /// Replacing the text moves the selection; that isn't the user moving the caret.
        private var isRendering = false
        /// The paragraphs the text view holds, as last shown or typed: the page differing
        /// from them was changed by something else.
        private var shown: [Paragraph] = []
        private let scroll: PageScroll
        /// His pages' names in his writing, as he types them: in the accent, blooming, given
        /// their capitals, no `@` needed (`NameLinking`).
        private let names = NameLinking()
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

        init(library: Library, navigator: Navigator, scroll: PageScroll, onFocus: @escaping () -> Void) {
            self.library = library
            self.navigator = navigator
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
            guard let page = navigator.editing, page == library.selection, !navigator.focus,
                  library.fieldsRequest == nil, !presenting else { return }
            navigator.editing = nil
        }

        /// Done: the keyboard goes, and the page is read again.
        private func done() {
            textView?.window?.endEditing(true)
            navigator.editing = nil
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
            colourNames(tv, blooming: false)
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
            guard !names.isCapitalising else { return }   // its own edit; taken in below
            names.capitalise(tv)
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
            colourNames(tv, blooming: true)
            updateFormatBar()
        }

        /// The names of his other pages in the writing, in the accent, a newly typed one blooming.
        private func colourNames(_ tv: UITextView, blooming: Bool) {
            names.pages = library.pagesAtRest
            names.except = library.document.id
            NameLinking.learn(names.pages)
            names.colour(tv, ink: Ink.ink, blooming: blooming)
            updateTypingAttributes()   // what he types next is in his words' colour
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
            DispatchQueue.main.async { [navigator] in navigator.follow(to: page) }   // this editor goes away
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
            host?.present(menu, animated: true)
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
            let side = (tv.bounds.width - Layout.column(tv.bounds.width)) / 2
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
