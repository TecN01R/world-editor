import SwiftUI
import DesignTokens

/// Markdown laid out as Claude and ChatGPT show a reply: paragraphs apart, lists with their
/// bullets or numbers and indented as deep as they go, headings in bold, quotes indented, code
/// in the code face. Apple's parser reads it (`AttributedString(markdown:)`, `.full`); SwiftUI's
/// `Text` draws only a paragraph's inline styles and runs the blocks together, so each block is
/// a `Text` of its own here (Kevin, 2026-12-03, of replies with lists and bold headings:
/// "the formatting is wrongly rendered"). The type is the role the caller gives.
struct MarkdownText: View {
    private let blocks: [Block]

    /// `text`: parsed with `.full` syntax (so it carries each run's block), styled as the caller
    /// wants (links, marks) before it's laid out.
    init(_ text: AttributedString) {
        blocks = Self.blocks(of: text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(blocks.indices, id: \.self) { i in
                let block = blocks[i]
                HStack(alignment: .firstTextBaseline, spacing: Spacing.gap) {
                    if let marker = block.marker {
                        // A list item's second paragraph lines up under its first.
                        Text(marker).monospacedDigit().opacity(block.continues ? 0 : 1)
                            .accessibilityHidden(block.continues)
                    }
                    Text(block.text).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.leading, CGFloat(block.depth) * Spacing.margin)
                .padding(.top, space(above: i))
            }
        }
    }

    /// None above the first block, a little above another item of the same list, a paragraph's
    /// space above the rest.
    private func space(above i: Int) -> CGFloat {
        if i == 0 { return 0 }
        return blocks[i].closeToPrevious ? Spacing.tight : Spacing.row
    }

    struct Block {
        var text: AttributedString
        /// "•" or "3." for a list item.
        var marker: String?
        /// The rest of a list item already marked.
        var continues = false
        /// How far it's indented: one step for each list or quote it's in, beyond the first list.
        var depth = 0
        /// Another item of the list before it, close under it.
        var closeToPrevious = false

        /// A heading's bold or a code block's code face, over the whole block, each run keeping
        /// its own as well (an italic word in a heading stays italic).
        mutating func add(_ style: InlinePresentationIntent) {
            for run in text.runs {
                text[run.range].inlinePresentationIntent = (run.inlinePresentationIntent ?? []).union(style)
            }
        }
    }

    /// The blocks of `text`, in order: each run of one paragraph, heading, list item's paragraph,
    /// quote or code block.
    static func blocks(of text: AttributedString) -> [Block] {
        var blocks: [Block] = []
        var lastItem: Int?   // the list item the block before was in
        for (intent, range) in text.runs[\.presentationIntent] {
            var block = Block(text: AttributedString(text[range]))
            guard let intent else {
                blocks.append(block)
                lastItem = nil
                continue
            }
            let lists = intent.components.filter {
                switch $0.kind {
                case .orderedList, .unorderedList: true
                default: false
                }
            }
            let quotes = intent.components.filter { $0.kind == .blockQuote }.count
            block.depth = max(0, lists.count - 1) + quotes
            for component in intent.components {
                switch component.kind {
                case .header:
                    block.add(.stronglyEmphasized)
                case .codeBlock:
                    block.add(.code)
                case .listItem(let ordinal) where block.marker == nil:   // the innermost: components run inside out
                    let ordered = lists.first?.kind == .orderedList
                    block.marker = ordered ? "\(ordinal)." : "\u{2022}"
                    block.continues = lastItem == component.identity
                    block.closeToPrevious = lastItem != nil && !block.continues
                    lastItem = component.identity
                default:
                    break
                }
            }
            if block.marker == nil { lastItem = nil }
            blocks.append(block)
        }
        return blocks
    }
}
