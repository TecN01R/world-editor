import SwiftUI
import DesignTokens

/// Back, at the head of a World screen (docs/design.md, World): a glass button, as iOS's own
/// Back is, with a backward arrow and the name of where it leads, back the way he came. A
/// page's or the world's name is his, and set as his words are; Connections and Recently
/// Deleted are the app's.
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
                    .accessibilityHidden(true)
                Text(name.text)
                    .role(name.role)
                    .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
                    .multilineTextAlignment(.leading)
            }
            .foregroundStyle(.ink)
        }
        .buttonStyle(.glass)
        .controlSize(.large)   // a touch target tall
        .accessibilityLabel("Back to \(name.text)")
        .frame(maxWidth: .infinity, alignment: .leading)
        .readingColumn()
        .padding(.top, Spacing.gap)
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
    /// This screen under its Back (`RunningHead`), which floats over it in glass as iOS's own
    /// bar buttons do: what scrolls up under it is softened by iOS's own edge effect, as under
    /// any bar (Kevin, 2026-11-29: "just stick with Liquid Glass"; the fade painted here before
    /// hid what the glass is there to show). VoiceOver's own gesture for going back does what
    /// it does.
    ///
    /// With no `name`, the first screen of a trail, there is nothing to go back to: no Back,
    /// only its room, as iOS keeps an empty bar over a first screen, so the screen stands where
    /// it does under one and a page followed from it doesn't move down (Kevin, 2026-11-30, of a
    /// Back on the first page that only brought out all his pages: "You can eliminate the back
    /// button going back to the menu if nothing else has been opened it's a little weird").
    /// The same view either way, so a screen is never made again for gaining or losing its Back.
    func underRunningHead(_ name: RunningHead.Name?, back: @escaping () -> Void) -> some View {
        safeAreaBar(edge: .top) {
            RunningHead(name: name ?? .own("Back"), back: back)
                .opacity(name == nil ? 0 : 1)
                .allowsHitTesting(name != nil)
                .accessibilityHidden(name == nil)
        }
        .accessibilityAction(.escape) { if name != nil { back() } }
    }
}
