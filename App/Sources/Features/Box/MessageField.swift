import SwiftUI
import UIKit
import WriterCore

/// What he's typing, in iOS's own text view, as his pages are written in: his words in New York,
/// growing to eight lines, then scrolling; the names of his pages turning blue as he types them,
/// as they link once sent, their letters swelling one after another as iMessage's Bloom does
/// (`Bloom`; Kevin, 2026-11-30: "make it do that little Bloom or Ripple animation when it
/// detects a page in your outgoing chat and turn it blue. In the chat box itself"). SwiftUI's text field can't colour part of its text. Pastes
/// come in plain (`PlainPasteTextView`).
struct MessageField: UIViewRepresentable {
    @Binding var text: String
    /// The app's one instruction, shown while the field is empty.
    let placeholder: String
    /// The pages whose names it finds, and the one it doesn't (a page's own conversation).
    let pages: [WriterCore.Document]
    let except: UUID

    /// The most lines it grows to before it scrolls.
    static let mostLines: CGFloat = 8

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MessageTextView {
        let view = MessageTextView()
        view.delegate = context.coordinator
        view.font = Role.writing.font
        view.textColor = Ink.ink
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.isScrollEnabled = false
        view.accessibilityLabel = "Message"   // the placeholder alone gives VoiceOver no name for it
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateUIView(_ view: MessageTextView, context: Context) {
        context.coordinator.parent = self
        Self.learn(pages)
        view.placeholder.text = placeholder
        if view.text != text {   // sent, and cleared
            view.text = text
            context.coordinator.restyle(view, blooming: false)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView view: MessageTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0 else { return nil }
        let fits = view.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        let most = ceil((view.font?.lineHeight ?? fits) * Self.mostLines)
        return CGSize(width: width, height: min(fits, most))
    }

    /// `text` with every page's name in it given the page's capitals: what's sent, as the field
    /// does a name once he's typed past it (`Coordinator.capitalise`).
    static func capitalised(_ text: String, pages: [WriterCore.Document], except: UUID) -> String {
        var result = ""
        for piece in WikiEntry.pieces(of: text, linking: pages, except: except) {
            let page = piece.page.flatMap { id in pages.first { $0.id == id } }
            result += page.flatMap { Coordinator.capitals(of: piece.text, in: $0.heading) } ?? piece.text
        }
        return result
    }

    /// His pages' names, taught to iOS's spelling dictionary, so its own autocorrect and spell
    /// check know them: a name misspelled is corrected to it, and never underlined (Kevin,
    /// 2026-11-30: "Spelling if misspelled?"). Each word once a launch.
    private static var learnt: Set<String> = []
    @MainActor private static func learn(_ pages: [WriterCore.Document]) {
        for page in pages {
            for word in page.heading.split(whereSeparator: { !$0.isLetter && $0 != "'" && $0 != "\u{2019}" }).map(String.init)
            where word.count >= 3 && word.first?.isUppercase == true && !learnt.contains(word) {
                learnt.insert(word)
                if !UITextChecker.hasLearnedWord(word) { UITextChecker.learnWord(word) }
            }
        }
    }

    @MainActor final class Coordinator: NSObject, UITextViewDelegate {
        var parent: MessageField
        /// The pages named in the text as it last was, so a newly named one blooms.
        private var named: Set<UUID> = []

        init(_ parent: MessageField) { self.parent = parent }

        /// A page's name being given its capitals, so the change it makes isn't taken for his.
        private var capitalising = false

        func textViewDidChange(_ view: UITextView) {
            parent.text = view.text
            guard let view = view as? MessageTextView, !capitalising else { return }
            capitalise(view)
            restyle(view, blooming: true)
            // Past its most lines it scrolls, as a message field does.
            let most = ceil((view.font?.lineHeight ?? 0) * MessageField.mostLines)
            view.isScrollEnabled = view.sizeThatFits(CGSize(width: view.bounds.width, height: .greatestFiniteMagnitude)).height > most
        }

        /// Gives a page's name he has finished typing the page's own capitals ("old tamsin": "Old
        /// Tamsin"; Kevin, 2026-11-30: "Should this not autocorrect to proper capitalization?"), as
        /// iOS's autocorrect does a word: once something follows it, through the text view's own
        /// editing, so Undo takes it back. Only its capitals: the letters are his.
        private func capitalise(_ view: MessageTextView) {
            guard view.markedTextRange == nil else { return }
            let text = view.text ?? ""
            let length = (text as NSString).length
            var at = 0
            for piece in WikiEntry.pieces(of: text, linking: parent.pages, except: parent.except) {
                let range = NSRange(location: at, length: (piece.text as NSString).length)
                at = NSMaxRange(range)
                guard let page = piece.page.flatMap({ id in parent.pages.first { $0.id == id } }),
                      NSMaxRange(range) < length,   // finished: something follows it
                      let proper = Self.capitals(of: piece.text, in: page.heading), proper != piece.text,
                      let start = view.position(from: view.beginningOfDocument, offset: range.location),
                      let end = view.position(from: start, offset: range.length),
                      let words = view.textRange(from: start, to: end) else { continue }
                let selected = view.selectedRange
                capitalising = true
                view.replace(words, withText: proper)
                capitalising = false
                view.selectedRange = selected   // the same length: the caret where it was
            }
            parent.text = view.text
        }

        /// `typed` as `name` writes it: the whole name, or the word of it typed; nil if neither.
        static func capitals(of typed: String, in name: String) -> String? {
            let key = typed.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            func same(_ s: some StringProtocol) -> Bool {
                s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil) == key
            }
            if same(name.trimmingCharacters(in: .whitespaces)) { return name.trimmingCharacters(in: .whitespaces) }
            return name.split(whereSeparator: { !$0.isLetter && $0 != "'" && $0 != "\u{2019}" }).first(where: same).map(String.init)
        }

        /// The names blooming now, by page (`Bloom`).
        private var blooms: [UUID: Bloom] = [:]

        /// Colours the names of his pages in the text, and blooms any newly named.
        func restyle(_ view: MessageTextView, blooming: Bool) {
            view.placeholder.isHidden = !view.text.isEmpty
            // Not while a word is still being put together (a keyboard's marked text).
            guard view.markedTextRange == nil else { return }
            let text = view.text ?? ""
            var found: [UUID: NSRange] = [:]
            var at = 0
            for piece in WikiEntry.pieces(of: text, linking: parent.pages, except: parent.except) {
                let length = (piece.text as NSString).length
                if let page = piece.page { found[page] = NSRange(location: at, length: length) }
                at += length
            }
            // A bloom runs on while he types on, and stops only when its name changes: a letter
            // of it deleted, no longer a page's name, or moved by what's typed before it (Kevin,
            // 2026-11-30: "immediately ends if you type another character which shouldn't happen").
            for (page, bloom) in blooms where found[page] != bloom.range {
                bloom.stop()
                blooms[page] = nil
            }
            let storage = view.textStorage
            let selected = view.selectedRange
            storage.beginEditing()
            storage.addAttribute(.foregroundColor, value: Ink.ink, range: NSRange(location: 0, length: storage.length))
            for range in found.values { storage.addAttribute(.foregroundColor, value: view.tintColor as Any, range: range) }
            for bloom in blooms.values { storage.addAttribute(.foregroundColor, value: UIColor.clear, range: bloom.range) }
            storage.endEditing()
            view.selectedRange = selected
            view.typingAttributes = [.font: Role.writing.font, .foregroundColor: Ink.ink]   // what he types next isn't blue
            if blooming {
                for (page, range) in found where !named.contains(page) {
                    let bloom = Bloom.start(in: view, range: range, color: view.tintColor) { [weak self, weak view] in
                        guard let self, let view else { return }
                        self.blooms[page] = nil
                        self.restyle(view, blooming: false)   // the name shows again, blue
                    }
                    guard let bloom else { continue }
                    blooms[page] = bloom
                    storage.addAttribute(.foregroundColor, value: UIColor.clear, range: range)   // under its letters' copies
                }
            }
            named = Set(found.keys)
        }
    }
}

/// The message field's text view: its placeholder, the app's own instruction, in the app's face.
final class MessageTextView: PlainPasteTextView {
    let placeholder = UILabel()

    override init(frame: CGRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        placeholder.font = Role.body.font
        placeholder.textColor = .placeholderText
        placeholder.isAccessibilityElement = false
        placeholder.translatesAutoresizingMaskIntoConstraints = false
        addSubview(placeholder)
        NSLayoutConstraint.activate([
            placeholder.leadingAnchor.constraint(equalTo: leadingAnchor),
            placeholder.centerYAnchor.constraint(equalTo: centerYAnchor),
            placeholder.trailingAnchor.constraint(lessThanOrEqualTo: frameLayoutGuide.trailingAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }
}
