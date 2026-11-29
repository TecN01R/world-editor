import SwiftUI
import DesignTokens

/// A page as a list of pages shows it (docs/design.md, World): its name, and under it one line
/// of his own writing; a dot while it has grown since he last opened it. No card, no rule under
/// it, no arrow. A touch target tall, whatever it holds.
struct EntityRow: View {
    @Environment(\.dynamicTypeSize) private var textSize
    /// The page's name: his words.
    let name: String
    /// The line under it, his words too: how the page begins, or the sentence a list has for it.
    var line: String?
    /// It has grown since he last opened it.
    var isNew = false
    /// The line is shown whole (a sentence quoted), not kept to one line.
    var wholeLine = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.tight) {
            HStack(spacing: Spacing.gap) {
                Text(name)
                    .role(.name)
                    .lineLimit(textSize.isAccessibilitySize ? nil : 2)
                if isNew {
                    Circle()
                        .fill(.emphasis)
                        .frame(width: Sizing.dot, height: Sizing.dot)
                        .accessibilityLabel("New")
                }
            }
            if let line, !line.isEmpty {
                Text(line)
                    .role(.line)
                    .lineLimit(wholeLine ? nil : textSize.isAccessibilitySize ? 2 : 1)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, minHeight: Sizing.minimumTarget, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
