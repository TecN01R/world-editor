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
    /// Told when the keyboard comes to the field and when it leaves.
    var typing: (Bool) -> Void = { _ in }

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
        context.coordinator.names.pages = pages
        context.coordinator.names.except = except
        NameLinking.learn(pages)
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

    @MainActor final class Coordinator: NSObject, UITextViewDelegate {
        var parent: MessageField
        /// His pages' names in what he types (`NameLinking`).
        let names = NameLinking()

        init(_ parent: MessageField) { self.parent = parent }

        func textViewDidBeginEditing(_ view: UITextView) { parent.typing(true) }
        func textViewDidEndEditing(_ view: UITextView) { parent.typing(false) }

        func textViewDidChange(_ view: UITextView) {
            guard let view = view as? MessageTextView, !names.isCapitalising else { return }
            names.capitalise(view)
            parent.text = view.text
            restyle(view, blooming: true)
            // Past its most lines it scrolls, as a message field does.
            let most = ceil((view.font?.lineHeight ?? 0) * MessageField.mostLines)
            view.isScrollEnabled = view.sizeThatFits(CGSize(width: view.bounds.width, height: .greatestFiniteMagnitude)).height > most
        }

        /// The names coloured, and the placeholder shown while it's empty.
        func restyle(_ view: MessageTextView, blooming: Bool) {
            view.placeholder.isHidden = !view.text.isEmpty
            names.colour(view, ink: Ink.ink, blooming: blooming)
            view.typingAttributes = [.font: Role.writing.font, .foregroundColor: Ink.ink]   // what he types next isn't blue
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
