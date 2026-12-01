import SwiftUI
import UIKit
import DesignTokens
import WriterCore

/// A page read (Kevin, 2026-11-27: "I do love reading a good wiki", but not keeping one: "I want to
/// feel like my world is growing itself and I'm uncovering it"): the editor's page with typing off
/// (docs/design.md, World). Its title, its kind and its facts sit where the editor has them, and its
/// writing is set as the editor sets it, with its punctuation as print sets it (`Typeset`) and the
/// names of the world's other pages linked, as a wiki links them. Under
/// it, where else the world mentions it, quoting the sentence. Everything shown is the author's
/// own words, and tapping them edits them there: the title, a fact, or the writing where there's
/// no name to follow (`edit`); the keyboard comes up and nothing else moves.
struct EntryView: View {
    @Environment(Library.self) private var library
    @Environment(Navigator.self) private var navigator
    /// Read so a new text size sets the page again at that size.
    @Environment(\.dynamicTypeSize) private var textSize
    let page: WriterCore.Document
    /// How far down the page he is, kept for the page edited, which opens there (`PageScroll`).
    let scroll: PageScroll
    /// Only read: no fact's control changes it, and a tap edits nothing (the page opened from a
    /// conversation; Kevin, 2026-12-01: "no editing should be available in this view, it should
    /// be read only").
    var readOnly = false
    /// Starts editing where he tapped.
    let edit: (EditStart) -> Void
    /// The editor's controls ask for the field with the keyboard; none here has it.
    @FocusState private var noField: UUID?

    var body: some View {
        let type = library.type(of: page)
        let facts = library.fields(of: page).compactMap { field in page.values[field.id].map { (field: field, value: $0) } }
        let mentions = WikiEntry.mentions(of: page, in: library.pagesAtRest, schema: library.schema)   // as typing last paused
        let written = page.paragraphs.contains { !$0.text.allSatisfy(\.isWhitespace) }
        // Set here, not in the scroll view's content, which is made again as the page is scrolled.
        let text = written ? writing : nil
        // The writing starts `aboveWriting` under what heads the page. The kind's line, where it's
        // the last of that, keeps part of the room under itself (`pageKindLine`).
        let aboveWriting = facts.isEmpty ? PageMetrics.kindLineToWriting : PageMetrics.aboveWriting
        // Turned to for the words a message put here: the writing brings them into view.
        let reveals = navigator.revealing == page.id
        PageScroller(scroll: scroll) { viewport in
            // Down the page by `PageMetrics`, as the editor has it (`PageTextView`, `PageFields`).
            VStack(alignment: .leading, spacing: 0) {
                // The whole title, as the editor shows it: a page's name in a link stops at 80 characters.
                PageTitle(title: Typeset.printed(page.displayTitle))
                    .padding(.top, PageMetrics.aboveTitle)
                    .contentShape(.rect)
                    .onTapGesture { edit(.title) }
                if let type {
                    Text(type.name)
                        .role(.label)
                        #if DEBUG
                        .sceneMeasuresKind()   // measured in a scene (Debug/Scenes/)
                        #endif
                        .pageKindLine()
                } else {
                    // A page of no kind keeps the kind's line, empty: every page then has one
                    // rhythm down from its title, and its writing is where the editor has it
                    // (which offers Add Type on that line), so nothing moves when Edit begins.
                    // The editor's own label, unseen, so the line is as tall as the editor's
                    // at every text size: with nothing on it, it was 16 pt shorter at the
                    // large one.
                    Label("Add Type", systemImage: Symbols.kind)
                        .role(.label)
                        .hidden()
                        .pageKindLine()
                        .accessibilityHidden(true)
                }
                if !facts.isEmpty {
                    factRows(facts)
                }
                if let text {
                    PageWriting(page: page.id, text: text, reveals: reveals, onTap: editWriting)
                        .padding(.top, aboveWriting)
                } else if facts.isEmpty {
                    Text("Nothing more is known of it yet. Talk about it, and what you say gathers here.")
                        .role(.body)
                        .padding(.top, aboveWriting)
                        .contentShape(.rect)
                        .onTapGesture(perform: editAtEnd)
                }
                // The rest of the leaf under what's written: a tap there goes on writing.
                Color.clear
                    .frame(maxWidth: .infinity, minHeight: mentions.isEmpty ? PageMetrics.bottom : PageMetrics.beforeHeading,
                           maxHeight: .infinity)
                    .contentShape(.rect)
                    .onTapGesture(perform: editAtEnd)
                    .accessibilityHidden(true)
                // At the foot of the page, wherever the writing ends (Kevin, 2026-12-01: "can
                // mentions always be bottom aligned?").
                if !mentions.isEmpty {
                    mentionedIn(mentions)
                        .padding(.bottom, PageMetrics.bottom)
                }
            }
            // As tall as what shows of the page, so it takes a tap all the way down the leaf.
            .frame(maxWidth: .infinity, minHeight: viewport, alignment: .topLeading)
            .readingColumn()
            // Tapping his words edits them; VoiceOver has it as an action of the page.
            .accessibilityAction(named: "Edit", editAtEnd)
        }
        // The writing has been told by now (it is set in the same pass), or there is none to
        // show them in: either way the asking is over.
        .onChange(of: reveals, initial: true) { _, reveals in
            guard reveals else { return }
            DispatchQueue.main.async { [navigator, id = page.id] in
                if navigator.revealing == id { navigator.revealing = nil }
            }
        }
    }

    /// The writing he reads: empty lines at its end are where the next words would go, and
    /// aren't shown.
    private var readParagraphs: [Paragraph] {
        Array(page.paragraphs.reversed().drop { $0.text.allSatisfy(\.isWhitespace) }.reversed())
    }

    /// Edits the writing where he tapped it: `printed` UTF-16 units into it as it's shown,
    /// which is that place in what he typed (`Typeset.typedPlace`).
    private func editWriting(atPrinted printed: Int) {
        library.cursor = Typeset.typedPlace(ofPrinted: printed, in: readParagraphs.map(\.text))
        edit(.writing)
    }

    /// Goes on writing at the end of the page.
    private func editAtEnd() {
        let last = page.paragraphs.count - 1
        library.cursor = (last, page.paragraphs[last].length)
        edit(.writing)
    }

    /// The writing as the editor sets it (`ReadingType`, with its bold, italic and lists), its
    /// own `@` links and the names of the world's other pages linked, and its punctuation as
    /// print sets it. What's stored stays as typed.
    private var writing: NSAttributedString {
        let paragraphs = readParagraphs
        // Not in a column yet: the text view sets it for the one it's given (`ReadingTextView`).
        return ReadingType(columnWidth: 0, displayScale: 0).text(of: paragraphs) { paragraph, attributes in
            // The words his last message put here are marked, so what has just landed shows
            // (`Library.fresh`); the rest reads as print. Every placed word is marked where the
            // page is edited, and listed in Changes (docs/ai-charter.md: "marked as placed").
            let text = RichText.attributed(paragraph, fresh: library.fresh, attributes: attributes)
            var at = 0
            for piece in WikiEntry.pieces(of: paragraph.text, linking: library.pagesAtRest, except: page.id) {
                let range = NSRange(location: at, length: piece.text.utf16.count)
                // The author's own `@` link wins where there is one.
                if let id = piece.page, text.attribute(.link, at: at, effectiveRange: nil) == nil {
                    text.addAttribute(.link, value: RichText.url(id), range: range)
                }
                at += range.length
            }
            // Last to first, so each change's place is still where it was in the typed text.
            for change in Typeset.changes(in: paragraph.text).reversed() {
                text.replaceCharacters(in: NSRange(location: change.range.lowerBound, length: change.range.count),
                                       with: change.replacement)
            }
            return text
        }
    }

    /// The facts as the editor has them (`PageFields`): each name beside its value, the two
    /// centred on a row (`inFactRow`), while the two columns fit; else each fact one block, its
    /// name over its value (`FactBlock`). A tap on a fact changes it, as where the page is
    /// edited: a typed one takes the keyboard there; a page's name, a date, a choice or a yes or
    /// no is the editor's own control (`FieldValueView`), its page opened from its menu (Kevin,
    /// 2026-11-29: "It's also not immediately evident how to edit these fields, at least the
    /// ones with a link").
    private func factRows(_ facts: [(field: FieldDefinition, value: FieldValue)]) -> some View {
        ViewThatFits(in: .horizontal) {
            Grid(alignment: .leading, horizontalSpacing: PageMetrics.factColumnSpacing,
                 verticalSpacing: PageMetrics.factRowSpacing) {
                ForEach(facts, id: \.field.id) { fact in
                    GridRow {
                        if readOnly {
                            name(fact.field).inFactRow()
                            read(fact.value).inFactRow()
                        } else if fact.field.kind.isTyped {
                            name(fact.field).inFactRow().onTapGesture { edit(.field(fact.field.id)) }
                            value(fact.value).inFactRow().onTapGesture { edit(.field(fact.field.id)) }
                        } else {
                            name(fact.field).inFactRow()
                            control(fact.field, place: .row)
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: PageMetrics.factRowSpacing) {
                ForEach(facts, id: \.field.id) { fact in
                    if readOnly {
                        FactBlock { name(fact.field) } value: { read(fact.value) }
                    } else if fact.field.kind.isTyped {
                        FactBlock { name(fact.field) } value: { value(fact.value) }
                            .onTapGesture { edit(.field(fact.field.id)) }
                    } else {
                        control(fact.field, place: .block)   // its name over it, the whole block the control
                    }
                }
            }
        }
    }

    /// A fact changed by the editor's own control for its kind, on this page.
    private func control(_ field: FieldDefinition, place: FieldValueView.Place) -> some View {
        FieldValueView(field: field, value: Binding { page.values[field.id] } set: { value in
            guard library.selection == page.id else { return }   // the page in front is the one open
            library.update { $0.values[field.id] = value }
        }, focused: $noField, place: place)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func name(_ field: FieldDefinition) -> some View {
        Text(field.name).role(.label)
    }

    /// A typed value as print sets it.
    private func value(_ value: FieldValue) -> some View {
        Text(Typeset.printed(value.display { pageName($0) } ?? "")).role(.value)
    }

    /// A value where the page is only read: as print sets it, a page's name leading to that page.
    @ViewBuilder private func read(_ value: FieldValue) -> some View {
        if case .page(let id) = value, let name = pageName(id) {
            // In the accent, as a link is: set on the words, which the role's own ink is under.
            Button { navigator.follow(to: id) } label: {
                Text(AttributedString(name, attributes: AttributeContainer().foregroundColor(Color.emphasis))).role(.value)
            }
            .buttonStyle(.plain)
        } else {
            self.value(value)
        }
    }

    /// Where else the world mentions it: each page as the front page lists it, with the sentence
    /// there that does, in the author's words.
    private func mentionedIn(_ mentions: [WikiEntry.Mention]) -> some View {
        VStack(alignment: .leading, spacing: PageMetrics.afterHeading) {
            Text("Mentioned In")
                .role(.heading)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: Spacing.row) {
                ForEach(mentions, id: \.page) { mention in
                    if let other = library.page(mention.page)?.document {
                        Button { navigator.follow(to: other.id) } label: {
                            EntityRow(name: Typeset.printed(other.displayTitle),
                                      line: mention.quote.map { Typeset.printed("\"\($0)\"") } ?? Typeset.printed(other.preview),
                                      isNew: library.unseen.contains(other.id), wholeLine: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    /// The name of the world's page `id`, if it's there.
    private func pageName(_ id: UUID) -> String? {
        library.page(id).map { Typeset.printed($0.document.displayName) }
    }
}

/// The scroll view a page is read in. It opens as far down as the page was left (`PageScroll`:
/// where it was while edited, or before he turned to another), keeps that up to date, and tells
/// its content how much of it shows at once. A view of its own, so that neither scrolling the
/// page nor the height arriving sets the page's contents again.
private struct PageScroller<Content: View>: View {
    let scroll: PageScroll
    @ViewBuilder let content: (_ viewport: CGFloat) -> Content
    @State private var position: ScrollPosition
    @State private var viewport: CGFloat = 0

    init(scroll: PageScroll, @ViewBuilder content: @escaping (_ viewport: CGFloat) -> Content) {
        self.scroll = scroll
        self.content = content
        _position = State(initialValue: ScrollPosition(y: scroll.offset))
    }

    var body: some View {
        ScrollView { content(viewport) }
            .scrollPosition($position)
            .scrollEdgeEffectStyle(.soft, for: .bottom)   // softened under the box, as the conversation is
            .tracking(scroll)
            .onScrollGeometryChange(for: CGFloat.self) {
                $0.containerSize.height - $0.contentInsets.top - $0.contentInsets.bottom
            } action: { _, height in
                viewport = max(0, height)
            }
    }
}

/// The page's writing as the editor shows it, with typing off: a stock text view that doesn't
/// scroll, sized to its text, so its lines break as the editor's do. A link opens its page; a
/// tap anywhere else on it edits it there (`onTap`, with how far into the text shown).
private struct PageWriting: UIViewRepresentable {
    @Environment(Library.self) private var library
    @Environment(Navigator.self) private var navigator
    /// Whose writing it is (for Find in Page, `PageFind`).
    let page: UUID
    let text: NSAttributedString
    /// The page was turned to for the words marked in it: they are brought into view.
    let reveals: Bool
    let onTap: (Int) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(library: library, navigator: navigator, onTap: onTap) }

    func makeUIView(context: Context) -> ReadingTextView {
        let tv = ReadingTextView(usingTextLayoutManager: true)
        tv.isEditable = false
        tv.isScrollEnabled = false
        tv.clipsToBounds = false   // the mark behind placed words reaches a little past the column's edge
        tv.backgroundColor = .clear
        tv.textContainerInset = .zero
        tv.textContainer.lineFragmentPadding = 0   // as the editor's, on the column's edge
        tv.accessibilityLabel = "Writing"
        tv.delegate = context.coordinator
        PageFind.register(tv, for: page)
        tv.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        // Beside the text view's own taps: a link's still opens its page, and holding still selects.
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.delegate = context.coordinator
        tv.addGestureRecognizer(tap)
        // VoiceOver's Edit, here where it reads the writing: on from its end.
        tv.accessibilityCustomActions = [UIAccessibilityCustomAction(name: "Edit") { [weak tv, weak coordinator = context.coordinator] _ in
            guard let tv, let coordinator else { return false }
            coordinator.onTap(tv.textStorage.length)
            return true
        }]
        return tv
    }

    func updateUIView(_ tv: ReadingTextView, context: Context) {
        context.coordinator.onTap = onTap
        tv.show(text)
        if reveals { tv.revealMarked() }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView tv: ReadingTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite else { return nil }
        return CGSize(width: width, height: tv.height(in: width))
    }

    @MainActor final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate {
        let library: Library
        let navigator: Navigator
        var onTap: (Int) -> Void

        init(library: Library, navigator: Navigator, onTap: @escaping (Int) -> Void) {
            self.library = library
            self.navigator = navigator
            self.onTap = onTap
        }

        /// A tap on the writing edits it there, the caret at the nearest place between two
        /// letters. Not on a name: that leads to its page, by the text view's own handling.
        @objc func tapped(_ tap: UITapGestureRecognizer) {
            guard tap.state == .ended, let tv = tap.view as? UITextView else { return }
            let point = tap.location(in: tv)
            if let letter = tv.characterRange(at: point), tv.firstRect(for: letter).contains(point) {
                let at = tv.offset(from: tv.beginningOfDocument, to: letter.start)
                if at < tv.textStorage.length, tv.textStorage.attribute(.link, at: at, effectiveRange: nil) != nil { return }
            }
            guard let place = tv.closestPosition(to: point) else { return }
            onTap(tv.offset(from: tv.beginningOfDocument, to: place))
        }

        /// With words selected, a tap only lets go of them.
        func gestureRecognizerShouldBegin(_ tap: UIGestureRecognizer) -> Bool {
            (tap.view as? UITextView)?.selectedRange.length == 0
        }

        func gestureRecognizer(_ tap: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }

        /// Words selected: a sideways swipe leaves the page where it is (`Leaves`).
        func textViewDidChangeSelection(_ tv: UITextView) {
            if tv.selectedRange.length > 0 { ReadingTextView.selecting = tv as? ReadingTextView }
        }

        /// Tapping a link opens its page.
        func textView(_ tv: UITextView, primaryActionFor textItem: UITextItem, defaultAction: UIAction) -> UIAction? {
            guard case .link(let url) = textItem.content, let page = RichText.page(url) else { return defaultAction }
            return UIAction { [weak self] _ in self?.open(page) }
        }

        /// Holding a link: Open its page, as in the editor.
        func textView(_ tv: UITextView, menuConfigurationFor textItem: UITextItem,
                      defaultMenu: UIMenu) -> UITextItem.MenuConfiguration? {
            guard case .link(let url) = textItem.content, let id = RichText.page(url) else { return .init(menu: defaultMenu) }
            guard let page = library.pages.first(where: { $0.id == id }) else { return nil }
            let open = UIAction(title: "Open “\(page.displayName)”", image: UIImage(systemName: Symbols.open)) { [weak self] _ in
                self?.open(id)
            }
            return .init(menu: UIMenu(children: [open]))
        }

        private func open(_ page: UUID) {
            guard library.pages.contains(where: { $0.id == page }) else { return }
            DispatchQueue.main.async { [navigator] in navigator.follow(to: page) }   // this page goes away
        }
    }
}

/// The text view of the page's writing where the page is read. It keeps the writing set for the
/// column it's given (`ReadingType`), setting it again in place when that changes, as the
/// editor's does (`PageTextView`).
final class ReadingTextView: UITextView {
    /// The one he last selected words in.
    static weak var selecting: ReadingTextView?

    /// Words of a page are selected where it's read, on the screen: a sideways swipe then moves
    /// nothing, so dragging over them to select more never moves the page (`Leaves`).
    static var wordsSelected: Bool {
        guard let tv = selecting else { return false }
        // Only while it's the one being used: a text view put down keeps its selection unseen,
        // and kept every swipe on the page from turning it.
        return tv.isFirstResponder && tv.window != nil && tv.selectedRange.length > 0
    }

    /// The writing as it was handed over, before it was set for a column: what the next is
    /// compared with.
    private var source: NSAttributedString?
    /// How the writing is set now; nil until it's measured for a column.
    private var reading: ReadingType?

    /// Whether the marked words are to be brought into view once the writing is laid out, and
    /// whether by scrolling there in his sight (the page was already showing) or opening there.
    private var reveal: (wanted: Bool, animated: Bool) = (false, false)

    /// Brings the words marked as just placed (`RichText`'s highlight) into view, once the
    /// writing is laid out on the screen: the page was turned to for them (`Navigator.revealing`).
    func revealMarked() {
        guard !reveal.wanted else { return }
        reveal = (true, window != nil)
        setNeedsLayout()
    }

    /// The scroll view the page is read in is scrolled so the first of the marked words stands
    /// a third of the way down what shows of it, clear of the fades at the head and over the
    /// box; left alone where they are in view already. `tries` more turns of the run loop are
    /// waited while the page around the writing isn't laid out yet.
    private func bringMarkedIntoView(animated: Bool, tries: Int = 3) {
        var view = superview
        while let above = view, !(above is UIScrollView) { view = above.superview }
        guard let scroller = view as? UIScrollView, window != nil else { return }
        var marked: NSRange?
        textStorage.enumerateAttribute(.textHighlightStyle, in: NSRange(location: 0, length: textStorage.length)) { value, range, stop in
            if value != nil { marked = range; stop.pointee = true }
        }
        guard let marked, let from = position(from: beginningOfDocument, offset: marked.location),
              let to = position(from: from, offset: marked.length), let range = textRange(from: from, to: to) else { return }
        let lines = selectionRects(for: range).map(\.rect).filter { !$0.isNull && !$0.isEmpty }
        guard let first = lines.first else { return }
        let words = convert(lines.dropFirst().reduce(first) { $0.union($1) }, to: scroller)
        guard scroller.contentSize.height >= words.maxY || tries == 0 else {
            DispatchQueue.main.async { [weak self] in self?.bringMarkedIntoView(animated: animated, tries: tries - 1) }
            return
        }
        let insets = scroller.adjustedContentInset, clear = Spacing.section
        let top = scroller.contentOffset.y + insets.top, shows = scroller.bounds.height - insets.top - insets.bottom
        guard words.minY < top + clear || words.maxY > top + shows - clear else { return }
        let lead = max(clear, (shows - words.height) / 3)
        let least = -insets.top, most = max(least, scroller.contentSize.height - scroller.bounds.height + insets.bottom)
        let y = min(max(words.minY - lead - insets.top, least), most)
        scroller.setContentOffset(CGPoint(x: scroller.contentOffset.x, y: y), animated: animated)
    }

    /// Shows `text`, unless it's what is showing.
    func show(_ text: NSAttributedString) {
        guard text != source else { return }
        source = text
        attributedText = text
        reading = nil
    }

    /// How tall the writing is in a column `width` wide, its lines set for that column.
    func height(in width: CGFloat) -> CGFloat {
        set(for: width)
        return ceil(sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        #if DEBUG
        SceneMetrics.report(self, as: .writing)   // measured in a scene (Debug/Scenes/)
        #endif
        // Laid out in a column, or on a screen, it wasn't last measured for: set for this one,
        // and measured again.
        if bounds.width > 0, set(for: bounds.width) { invalidateIntrinsicContentSize() }
        if reveal.wanted, window != nil, bounds.width > 0 {
            let animated = reveal.animated
            reveal = (false, false)
            // A turn of the run loop on: the page around the writing is laid out in this one.
            DispatchQueue.main.async { [weak self] in self?.bringMarkedIntoView(animated: animated) }
        }
    }

    /// Sets the writing for a column `width` wide, if it isn't; returns whether it had to.
    @discardableResult private func set(for width: CGFloat) -> Bool {
        let reading = ReadingType(columnWidth: width, displayScale: traitCollection.displayScale)
        guard reading != self.reading else { return false }
        self.reading = reading
        reading.restyle(textStorage)
        return true
    }
}
