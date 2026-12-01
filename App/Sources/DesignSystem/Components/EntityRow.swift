import SwiftUI
import DesignTokens

/// A page as a list of pages shows it (docs/design.md, Pages and a page): its name, and under it
/// one line of his own writing; a dot after its name while it has grown since he last opened
/// it. No card, no rule under it, no arrow. A touch target tall, whatever it holds.
struct EntityRow: View {
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.displayScale) private var displayScale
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
            nameLine
            if let line, !line.isEmpty {
                Text(line)
                    .role(.line)
                    .lineLimit(wholeLine ? nil : textSize.isAccessibilitySize ? 2 : 1)
                    // A line shown whole is as tall as it needs: on a page shorter than the
                    // screen, a quoted sentence was cut to one line a few letters short.
                    .fixedSize(horizontal: false, vertical: wholeLine)
            } else {
                // A page with nothing written yet keeps the line's place, empty: its name stands
                // as high in its row as every other, and the rows keep one rhythm. (The name
                // alone was centred on the row, 10 pt lower than the names around it.)
                Color.clear
                    .frame(height: Role.line.lineHeight(displayScale: displayScale))
                    .accessibilityHidden(true)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, minHeight: Sizing.minimumTarget, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    /// The page's name and, while the page has grown, the dot after it.
    @ViewBuilder private var nameLine: some View {
        let text = Text(name)
            .role(.name)
            .lineLimit(textSize.isAccessibilitySize ? nil : 2)
        if isNew {
            text
                // Room for the dot after the longest line the name can have.
                .padding(.trailing, Spacing.gap + Sizing.dot)
                .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
                    GeometryReader { proxy in
                        Circle()
                            .fill(.emphasis)
                            .frame(width: Sizing.dot, height: Sizing.dot)
                            .accessibilityLabel("New")
                            .position(Self.dotCentre(after: layouts.first, in: proxy))
                    }
                }
        } else {
            text
        }
    }

    /// Where the dot's centre goes, in the name's own space: after the name's last word,
    /// wherever that wraps to (it stood beside the middle of the whole name, between the two
    /// lines of one that wrapped and far from its last word). Before the name is laid out, at
    /// its trailing edge.
    private static func dotCentre(after name: Text.LayoutKey.AnchoredLayout?, in proxy: GeometryProxy) -> CGPoint {
        guard let name, let lastLine = name.layout.last else {
            return CGPoint(x: proxy.size.width - Sizing.dot / 2, y: proxy.size.height / 2)
        }
        let origin = proxy[name.origin], line = lastLine.typographicBounds.rect
        return CGPoint(x: origin.x + line.maxX + Spacing.gap + Sizing.dot / 2, y: origin.y + line.midY)
    }
}
