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

/// The title of one of World's own screens, Connections and Recently Deleted (docs/design.md,
/// World): what the screen is, in the app's words, so San Francisco (`ui.title`), where a page
/// has its title: under the line at the screen's head, on the column's left edge. The screen
/// puts it there (a list's first row, or over a canvas), `PageMetrics.aboveTitle` under the head.
struct ScreenTitle: View {
    private let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        Text(title)
            .role(.screenTitle)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

extension View {
    /// This screen under a running head (`RunningHead`), which stays at the top while the
    /// screen scrolls: what scrolls up to it fades out (`fadingUnderHead`). VoiceOver's own
    /// gesture for going back does what the head does.
    func underRunningHead(_ name: RunningHead.Name, back: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            RunningHead(name: name, back: back)
            fadingUnderHead()
        }
        .accessibilityAction(.escape, back)
    }

    /// What scrolls up under something that stays above it (the line at a screen's head, the
    /// title over Connections) fades out over its last points, so a line is never cut through
    /// its letters.
    func fadingUnderHead() -> some View {
        overlay(alignment: .top) { HeadFade() }
    }
}

/// The fade at the top of what scrolls under a head: the leaf's own background, solid at the
/// top and clear `reach` points down. It thins as the square of the way left to go, not in a
/// straight line: most of it is in its first few points, where a line leaves, and little is left
/// where a title rests (`PageMetrics.aboveTitle` under the head, the tops of its capitals some
/// 16 pt down, where under a twentieth of it remains).
private struct HeadFade: View {
    /// How far down the fade reaches, in points.
    private static let reach = Spacing.margin

    /// The background's strength down the fade, at each eighth of the way.
    private static var stops: [Gradient.Stop] {
        (0...8).map { step in
            let way = Double(step) / 8
            return Gradient.Stop(color: .surface.opacity((1 - way) * (1 - way)), location: way)
        }
    }

    var body: some View {
        LinearGradient(stops: Self.stops, startPoint: .top, endPoint: .bottom)
            .frame(height: Self.reach)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
