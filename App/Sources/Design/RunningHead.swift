import SwiftUI
import DesignTokens

/// The line at the head of a World screen (docs/design.md, World): small, a backward arrow and
/// the name of where it leads, back the way he came. A page's or the world's name is his, and
/// set as his words are; Connections and Recently Deleted are the app's. One line and nothing
/// else: no bar, no rule, no background.
struct RunningHead: View {
    /// Where back leads, by name.
    enum Name: Equatable {
        /// A page's name or the world's: his words.
        case his(String)
        /// One of World's own screens: the app's words.
        case own(String)

        var text: String {
            switch self {
            case .his(let name), .own(let name): name
            }
        }

        fileprivate var role: Role {
            switch self {
            case .his: .chip
            case .own: .label
            }
        }
    }

    @Environment(\.dynamicTypeSize) private var textSize
    let name: Name
    let back: () -> Void

    var body: some View {
        Button(action: back) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.tight) {
                Image(systemName: Symbols.back)
                    .font(Font(Role.label.font))
                    .foregroundStyle(.faint)
                    .accessibilityHidden(true)
                Text(name.text)
                    .role(name.role)
                    .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
                    .multilineTextAlignment(.leading)
            }
            .frame(minWidth: Sizing.minimumTarget, minHeight: Sizing.minimumTarget, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Back to \(name.text)")
        .frame(maxWidth: .infinity, alignment: .leading)
        .readingColumn()
    }
}

extension View {
    /// This screen under a running head (`RunningHead`), which stays at the top while the
    /// screen scrolls: what scrolls up to it fades over the last few points, so a line is never
    /// cut off in mid-letter. VoiceOver's own gesture for going back does what the head does.
    func underRunningHead(_ name: RunningHead.Name, back: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            RunningHead(name: name, back: back)
            overlay(alignment: .top) {
                LinearGradient(colors: [.surface, .surface.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: Spacing.gap)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityAction(.escape, back)
    }
}
