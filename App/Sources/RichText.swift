import UIKit
import WriterCore

/// Converts between the document model (text + style runs + paragraph kind)
/// and the attributed strings the text views edit. Bold and italic live in
/// font traits, so UIKit's own ⌘B/⌘I and Format menu stay in sync for free.
enum RichText {
    static func font(_ base: UIFont, _ style: InlineStyle) -> UIFont {
        var traits = base.fontDescriptor.symbolicTraits
        if style.contains(.bold) { traits.insert(.traitBold) } else { traits.remove(.traitBold) }
        if style.contains(.italic) { traits.insert(.traitItalic) } else { traits.remove(.traitItalic) }
        guard let d = base.fontDescriptor.withSymbolicTraits(traits) else { return base }
        return UIFont(descriptor: d, size: base.pointSize)
    }

    static func style(of font: UIFont?) -> InlineStyle {
        guard let traits = font?.fontDescriptor.symbolicTraits else { return [] }
        var style: InlineStyle = []
        if traits.contains(.traitBold) { style.insert(.bold) }
        if traits.contains(.traitItalic) { style.insert(.italic) }
        return style
    }

    /// `text` with `attributes`, its fonts adjusted for each run, its `@` links marked, and
    /// the words placed from the author's messages marked and highlighted: all of them, or
    /// only those of the placements in `fresh` (where a page is read: what has just landed).
    static func attributed(_ text: String, runs: [StyleRun], links: [PageLink] = [], placed: [PlacedRun] = [],
                           fresh: Set<UUID>? = nil, attributes: [NSAttributedString.Key: Any]) -> NSMutableAttributedString {
        let s = NSMutableAttributedString(string: text, attributes: attributes)
        if let base = attributes[.font] as? UIFont {
            for run in runs where run.location + run.length <= s.length {
                s.addAttribute(.font, value: font(base, run.style), range: NSRange(location: run.location, length: run.length))
            }
        }
        for link in links where link.location + link.length <= s.length {
            s.addAttribute(.link, value: url(link.page), range: NSRange(location: link.location, length: link.length))
        }
        for run in placed where run.location + run.length <= s.length {
            let range = NSRange(location: run.location, length: run.length)
            s.addAttribute(.placed, value: run.placement.uuidString, range: range)
            if fresh?.contains(run.placement) ?? true {
                s.addAttributes([.textHighlightStyle: NSAttributedString.TextHighlightStyle.default,
                                 .textHighlightColorScheme: NSAttributedString.TextHighlightColorScheme.default], range: range)
            }
        }
        return s
    }

    /// What typing never continues: a link, or the mark and highlight of placed words
    /// (what the author types is theirs).
    static let notContinued: [NSAttributedString.Key] = [.link, .placed, .textHighlightStyle, .textHighlightColorScheme]

    /// Typing beside a link or placed words never extends them.
    @MainActor static func typeAsTheAuthor(_ tv: UITextView) {
        for key in notContinued { tv.typingAttributes[key] = nil }
    }

    /// The paragraph as the text views show it: every placed word highlighted where it's
    /// edited, only those of `fresh` where it's read.
    static func attributed(_ p: Paragraph, fresh: Set<UUID>? = nil,
                           attributes: [NSAttributedString.Key: Any]) -> NSMutableAttributedString {
        attributed(p.text, runs: p.runs, links: p.links, placed: p.placed, fresh: fresh, attributes: attributes)
    }

    // MARK: Edit menu

    /// The edit menu as iOS suggests it, its Format holding only what pages keep (Kevin,
    /// 2026-11-24): iOS's own Bold and Italic, then `more` (the lists, in Edit mode). Its
    /// "More…" (iOS's whole Format panel: fonts, sizes, colours, text styles, alignment…) and
    /// anything else in it go. Format is iOS's Format, Font or Text Style menu, or whichever
    /// holds Bold or Italic itself, its Bold and Italic gathered from however iOS nests them.
    @MainActor static func editMenu(_ suggested: [UIMenuElement], more: [UIMenuElement] = []) -> UIMenu {
        UIMenu(children: keepingPageFormatting(suggested, more: more))
    }

    @MainActor private static let pageFormattingActions: Set<Selector> = [#selector(UIResponder.toggleBoldface(_:)),
                                                                          #selector(UIResponder.toggleItalics(_:))]
    @MainActor private static let formatMenus: Set<UIMenu.Identifier> = [.format, .font, .textStyle]

    @MainActor private static func isPageFormatting(_ element: UIMenuElement) -> Bool {
        (element as? UICommand).map { pageFormattingActions.contains($0.action) } ?? false
    }

    /// Bold and Italic in `menu`, however deep.
    @MainActor private static func pageFormatting(in menu: UIMenu) -> [UIMenuElement] {
        menu.children.flatMap { child -> [UIMenuElement] in
            if isPageFormatting(child) { return [child] }
            return (child as? UIMenu).map(pageFormatting(in:)) ?? []
        }
    }

    /// `elements` with Format rebuilt, however deep; menus without Bold or Italic stay as they are.
    @MainActor private static func keepingPageFormatting(_ elements: [UIMenuElement], more: [UIMenuElement]) -> [UIMenuElement] {
        elements.map { element in
            guard let menu = element as? UIMenu else { return element }
            let boldAndItalic = pageFormatting(in: menu)
            guard !boldAndItalic.isEmpty else { return element }
            if formatMenus.contains(menu.identifier) || menu.children.contains(where: isPageFormatting) {
                return menu.replacingChildren(boldAndItalic + more)
            }
            return menu.replacingChildren(keepingPageFormatting(menu.children, more: more))
        }
    }

    /// iOS's Format panel, should iOS still offer it by some other way than the edit menu's
    /// "More…": only what pages keep (bold, italic and the lists; underline and strikethrough
    /// come with them and aren't kept).
    @MainActor static let formatting = UITextFormattingViewController.Configuration(groups: [
        .group([.component(.fontAttributes, .automatic)]),
        .group([.component(.listStyles, .automatic)]),
    ])

    // MARK: @ links

    static func url(_ page: UUID) -> URL { URL(string: "world-editor://page/\(page.uuidString)")! }

    static func page(_ url: URL) -> UUID? {
        url.scheme == "world-editor" && url.host == "page" ? UUID(uuidString: url.lastPathComponent) : nil
    }

    /// Editing inside an `@` link, rather than typing beside it, turns the
    /// link back into plain `@text` so `@` can suggest again. Then makes the
    /// edit itself (undoably, through the text view) and returns true; returns
    /// false when no link was touched and the edit should go ahead as usual.
    @MainActor static func unlinkIfEditing(_ tv: UITextView, range: NSRange, replacement text: String) -> Bool {
        let s = tv.textStorage
        guard s.length > 0 else { return false }
        let probe = min(max(0, range.location - (range.length == 0 ? 1 : 0)), s.length - 1)
        var link = NSRange()
        guard s.attribute(.link, at: probe, longestEffectiveRange: &link,
                          in: NSRange(location: 0, length: s.length)) != nil else { return false }
        let touches = range.length == 0
            ? range.location > link.location && range.location < NSMaxRange(link)             // typing inside
            : NSIntersectionRange(range, link).length > 0                                     // deleting part of it
                && !(range.location <= link.location && NSMaxRange(range) >= NSMaxRange(link))
        guard touches else { return false }
        var plain = s.attributes(at: link.location, effectiveRange: nil)
        for key in notContinued { plain[key] = nil }
        // The link's words, plain, with their "@" back: typed like any text, so Undo takes
        // it back too. (Replacing the whole link isn't an edit inside one, so this returns.)
        let words = (s.string as NSString).substring(with: link)
        tv.typingAttributes = plain
        guard let start = tv.position(from: tv.beginningOfDocument, offset: link.location),
              let end = tv.position(from: start, offset: link.length),
              let whole = tv.textRange(from: start, to: end) else { return false }
        tv.replace(whole, withText: "@" + words)
        // Then the edit itself, one character on where it's past the "@".
        tv.selectedRange = range.location >= link.location
            ? NSRange(location: range.location + 1, length: range.length)
            : NSRange(location: range.location, length: range.length + 1)   // began before the link: takes the "@" too
        tv.typingAttributes = plain
        if text.isEmpty { tv.deleteBackward() } else { tv.insertText(text) }
        return true
    }

    /// `@` links in `range`, relative to its start.
    static func links(in s: NSAttributedString, range: NSRange? = nil) -> [PageLink] {
        let range = range ?? NSRange(location: 0, length: s.length)
        var links: [PageLink] = []
        s.enumerateAttribute(.link, in: range) { value, r, _ in
            if let url = value as? URL, let page = page(url) {
                links.append(PageLink(location: r.location - range.location, length: r.length, page: page))
            }
        }
        return links
    }

    /// Words placed from the author's messages in `range`, relative to its start.
    static func placed(in s: NSAttributedString, range: NSRange? = nil) -> [PlacedRun] {
        let range = range ?? NSRange(location: 0, length: s.length)
        var placed: [PlacedRun] = []
        s.enumerateAttribute(.placed, in: range) { value, r, _ in
            if let id = (value as? String).flatMap(UUID.init) {
                placed.append(PlacedRun(location: r.location - range.location, length: r.length, placement: id))
            }
        }
        return placed
    }

    /// Style runs of `range`, relative to its start.
    static func runs(in s: NSAttributedString, range: NSRange? = nil) -> [StyleRun] {
        let range = range ?? NSRange(location: 0, length: s.length)
        var runs: [StyleRun] = []
        s.enumerateAttribute(.font, in: range) { value, r, _ in
            let style = Self.style(of: value as? UIFont)
            if !style.isEmpty { runs.append(StyleRun(location: r.location - range.location, length: r.length, style: style)) }
        }
        return runs
    }

    // MARK: Lists

    // One shared list per kind: TextKit numbers consecutive paragraphs that
    // carry the same list, so separate runs restart at 1.
    @MainActor static let bulletList = NSTextList(markerFormat: .disc, options: 0)
    @MainActor static let numberedList = NSTextList(markerFormat: .decimal, options: 0)

    @MainActor static func list(for kind: ParagraphKind) -> NSTextList? {
        switch kind {
        case .body: nil
        case .bullet: bulletList
        case .numbered: numberedList
        }
    }

    static func kind(of style: NSParagraphStyle?) -> ParagraphKind {
        guard let list = style?.textLists.last else { return .body }
        return list.markerFormat == .decimal ? .numbered : .bullet
    }

    /// The whole text view's content as paragraphs. The final line has no
    /// character to carry its paragraph style when empty, so `trailingKind`
    /// (the typing attributes' list) stands in for it.
    static func paragraphs(from s: NSAttributedString, trailingKind: ParagraphKind) -> [Paragraph] {
        let ns = s.string as NSString
        var result: [Paragraph] = []
        var location = 0
        while true {
            let end = ns.range(of: "\n", range: NSRange(location: location, length: ns.length - location)).location
            let lineEnd = end == NSNotFound ? ns.length : end
            let range = NSRange(location: location, length: lineEnd - location)
            let kind: ParagraphKind
            if location < ns.length {
                kind = Self.kind(of: s.attribute(.paragraphStyle, at: location, effectiveRange: nil) as? NSParagraphStyle)
            } else {
                kind = trailingKind   // empty final line
            }
            result.append(Paragraph(text: ns.substring(with: range), kind: kind,
                                    runs: runs(in: s, range: range), links: links(in: s, range: range),
                                    placed: placed(in: s, range: range)))
            guard end != NSNotFound else { return result }
            location = end + 1
        }
    }
}

extension NSAttributedString.Key {
    /// Words the companion placed from one of the author's messages: the `Placement`'s id.
    static let placed = NSAttributedString.Key("app.world-editor.placed")
}
