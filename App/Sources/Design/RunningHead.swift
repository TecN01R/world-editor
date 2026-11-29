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
    /// screen scrolls: what scrolls up to it fades out (`HeadFade`), by how far `scroll` says
    /// the screen has gone under it. VoiceOver's own gesture for going back does what the
    /// head does.
    func underRunningHead(_ name: RunningHead.Name, scroll: PageScroll, back: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            RunningHead(name: name, back: back)
            overlay(alignment: .top) { HeadFade(scroll: scroll) }
        }
        .accessibilityAction(.escape, back)
    }

    /// What pans up under something that stays above it, and at rest lies clear of it (the web
    /// under Connections' title), fades out over its last points (`RestingFade`).
    func fadingUnderHead() -> some View {
        overlay(alignment: .top) { RestingFade() }
    }
}

/// The fade at the top of a screen that scrolls under the line at its head: the leaf's own
/// background, solid at the top and clear a line of writing further down, so a line going
/// under the head dissolves over its whole height and is never seen cut through its letters.
/// (A fade 20 pt deep that thinned as a square did most of its work in its first 8 pt: a line
/// half under it kept its lower half sharp, and read as cut. Both reviews of the second
/// render, 2026-11-28.) It is there only once the screen has scrolled (`PageScroll.underHead`),
/// as iOS's own is under a bar: at rest nothing is under the head, and the title just below it
/// is left as it is set.
private struct HeadFade: View {
    let scroll: PageScroll
    /// How far down the fade reaches: a line of the page's writing and a little, at the text
    /// size in use.
    @ScaledMetric(relativeTo: .body) private var reach: CGFloat = Spacing.section

    /// Eased at both ends.
    private static var stops: [Gradient.Stop] { fadeStops { way in 1 - way * way * (3 - 2 * way) } }

    var body: some View {
        LinearGradient(stops: Self.stops, startPoint: .top, endPoint: .bottom)
            .frame(height: reach)
            .opacity(scroll.underHead)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The fade over what rests just under a head and pans up to it: the leaf's own background,
/// solid at the top and clear `reach` points down. It is always there, so it thins as the square
/// of the way left to go, not in a straight line: most of it is in its first few points, where
/// what pans leaves, and little is left where things rest.
private struct RestingFade: View {
    /// How far down the fade reaches, in points.
    private static let reach = Spacing.margin

    private static var stops: [Gradient.Stop] { fadeStops { way in (1 - way) * (1 - way) } }

    var body: some View {
        LinearGradient(stops: Self.stops, startPoint: .top, endPoint: .bottom)
            .frame(height: Self.reach)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The leaf's own background down a fade under a head, at each eighth of the way (0 at the top,
/// 1 at the foot), as strong as `strength` says there.
private func fadeStops(_ strength: (Double) -> Double) -> [Gradient.Stop] {
    (0...8).map { step in
        let way = Double(step) / 8
        return Gradient.Stop(color: .surface.opacity(strength(way)), location: way)
    }
}
