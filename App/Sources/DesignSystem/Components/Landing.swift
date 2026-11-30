import SwiftUI
import DesignTokens

/// What his words did, for one page they went to (docs/design.md, Talk): the page's name, then
/// each thing they did there, with a rule down the left edge and no fill. It stands straight
/// under what he said, before the reply: the world answering first. The name turns World to the
/// page.
struct Landing<Lines: View>: View {
    /// The page's name, in his words.
    let name: String
    /// What the app says of it beside the name: "New page", and its kind.
    let note: String?
    /// Turns World to the page; nil when the page is gone.
    let open: (() -> Void)?
    @ViewBuilder let lines: () -> Lines

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {   // the heading and each line's Undo are touch targets tall: no more between them
            heading
            lines()
        }
        .padding(.leading, Spacing.row)
        .overlay(alignment: .leading) {
            Rectangle().fill(.ruleStrong).frame(width: Self.rule)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The rule's width: twice a hairline, so it reads as a mark and not as a border.
    private static var rule: CGFloat { 2 * Sizing.stroke }

    @ViewBuilder private var heading: some View {
        let label = HStack(alignment: .firstTextBaseline, spacing: Spacing.gap) {
            Text(name).role(.name).underline(open != nil, color: .rule)
            if let note { Text(note).role(.label) }
        }
        if let open {
            // A touch target tall, all of it the button's.
            Button(action: open) {
                label
                    .frame(minHeight: Sizing.minimumTarget, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.row)   // never set off by a swipe that began on it
            .accessibilityHint("Opens \(name)")
        } else {
            label
        }
    }
}

/// One thing his words did on a page: a fact as its name and value (a corrected one with the
/// value it had struck through), or his sentence as it now stands there.
struct LandingLine: View {
    /// The fact's name or the kind given: the app's label.
    var label: String?
    /// The value, or his sentence: his words.
    var words: String?
    /// The value a corrected fact had.
    var was: String?
    /// The app's remark on it ("renamed", "changed since").
    var remark: String?

    var body: some View {
        // One run of text, so a long sentence wraps under its label as a paragraph does.
        Text("\(part(label.map { words == nil ? $0 : $0 + ":" }, .label))\(part(words, .value))\(struck)\(part(remark, .label))")
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func part(_ text: String?, _ role: Role) -> Text {
        guard let text, !text.isEmpty else { return Text(verbatim: "") }
        return Text(verbatim: text + " ").font(Font(role.font)).foregroundStyle(Color(uiColor: role.color))
    }

    private var struck: Text {
        guard let was, !was.isEmpty else { return Text(verbatim: "") }
        return Text(verbatim: was).font(Font(Role.value.font)).foregroundStyle(.ink2).strikethrough(true, color: .ink2)
            + Text(verbatim: " ")
    }
}
