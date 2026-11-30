import SwiftUI
import DesignTokens
import WriterCore

/// A drawer over the leaves (docs/design.md, The two leaves): all his pages from the left, all
/// his conversations from the right, each the same (Kevin, 2026-11-29: "Swipe all the way left
/// it opens a drawer of all your different pages. Swipe all the way right it opens a drawer of
/// all your different conversations. Both can be managed the same way"). The whole height of
/// the display, over the box and everything else; its inner corners rounded as iOS's sheets
/// are, a shadow on what it lies over, which is dimmed. A tap on what it lies over, or a swipe
/// back toward its edge, puts it away. (The first drawer stopped short of the top and ran
/// under the box: "it has to LOOK GOOD. Not this half assed halfway under the chat input and
/// then cut off at the top".)
struct SideDrawer<Content: View>: View {
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The side it comes out from.
    let edge: HorizontalEdge
    let drawer: Router.Drawer
    let width: CGFloat
    /// How far a swipe has pulled it out so far, before it's open.
    let pull: CGFloat
    @ViewBuilder let content: () -> Content
    @State private var pushed: CGFloat = 0

    var body: some View {
        let open = router.drawer == drawer
        let shows = open ? max(0, width - pushed) : min(width, pull)
        let away = width - shows
        ZStack(alignment: edge == .leading ? .topLeading : .topTrailing) {
            Color.black.opacity(Self.dimming * shows / max(width, 1))
                .ignoresSafeArea()
                .contentShape(.rect)
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            content()
                .frame(width: width)
                .frame(maxHeight: .infinity, alignment: .top)
                .background {
                    UnevenRoundedRectangle(cornerRadii: corners, style: .continuous)
                        .fill(.raised)
                        .shadow(color: .black.opacity(Self.shadow), radius: Spacing.block)
                        .ignoresSafeArea(edges: .vertical)
                }
                .offset(x: edge == .leading ? -away : away)
                .simultaneousGesture(DragGesture(minimumDistance: Spacing.row).onChanged { drag in
                    let back = edge == .leading ? -drag.translation.width : drag.translation.width
                    if back > 0, back > 1.5 * abs(drag.translation.height) { pushed = back }
                }.onEnded { _ in
                    if pushed > width / 3 { close() } else { withAnimation(motion) { pushed = 0 } }
                })
        }
        // Put away, it lets go of touches at once, though it's still sliding out: its dimming
        // covers the display, and held a swipe on the leaves for as long as it took to go
        // (Kevin, 2026-11-29: "a perceptible delay between a drawer closing and being able to
        // swipe"). Being pulled out, the finger is the leaf's.
        .allowsHitTesting(open)
        .accessibilityAddTraits(.isModal)   // nothing under it is VoiceOver's while it's out
        .accessibilityAction(.escape, close)
    }

    /// Rounded on its inner side only: the outer side is the display's edge, or the column's.
    private var corners: RectangleCornerRadii {
        let r = Radius.sheet
        return edge == .leading ? .init(bottomTrailing: r, topTrailing: r) : .init(topLeading: r, bottomLeading: r)
    }

    private func close() {
        withAnimation(motion) {
            if router.drawer == drawer { router.drawer = nil }
            pushed = 0
        }
    }

    private var motion: Animation? { reduceMotion ? nil : .smooth(duration: Motion.standard) }

    /// How dark what it lies over is, fully out; how dark its shadow.
    private static var dimming: Double { 0.45 }
    private static var shadow: Double { 0.5 }
}

/// A drawer's row, with a circle before it while rows are being chosen (Select, in the column),
/// filled once it's chosen.
struct ChoosableRow<Content: View>: View {
    @Environment(Router.self) private var router
    let id: UUID
    @ViewBuilder let content: () -> Content

    var body: some View {
        let chosen = router.chosen.contains(id)
        HStack(spacing: Spacing.row) {
            if router.selecting {
                Image(systemName: chosen ? Symbols.chosen : Symbols.notChosen)
                    .role(.body)
                    .foregroundStyle(.ink)
                    .accessibilityHidden(true)
            }
            content()
        }
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// The head of the conversations' drawer: its title, and the one thing it makes, as a row under
/// it (`ConversationsDrawer`). The pages' drawer has the world's menu over the same rows (`make`,
/// `FrontPage`).
struct DrawerHead: View {
    let title: LocalizedStringKey
    let makes: LocalizedStringKey
    let symbol: String
    let make: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.row) {
            ScreenTitle(title)
            Self.make(makes, symbol: symbol, action: make)
        }
        .padding(.top, Spacing.section)
    }

    /// One of a drawer's own rows: what it makes, or one of the world's own screens.
    static func make(_ title: LocalizedStringKey, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { MakeRow(title: title, symbol: symbol) }
            .buttonStyle(.plain)
    }
}

/// The symbol and the words side by side, the words wrapping beside it, each symbol in a column
/// of one width so the words line up. (iOS's `Label` in a drawer's row measured its words at one
/// text size and drew them at another, cutting "New Page" to "New P" at the large size: renders,
/// 2026-11-29.)
private struct MakeRow: View {
    let title: LocalizedStringKey
    let symbol: String
    @ScaledMetric(relativeTo: .body) private var symbolColumn = Spacing.block + Spacing.tight

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.row) {
            Image(systemName: symbol)
                .frame(width: symbolColumn)
                .accessibilityHidden(true)
            Text(title)
                .fixedSize(horizontal: false, vertical: true)
        }
        .role(.body)
        .foregroundStyle(.ink)
        .frame(maxWidth: .infinity, minHeight: Sizing.minimumTarget, alignment: .leading)
        .contentShape(.rect)
    }
}

/// All his pages, the drawer from the left (`SideDrawer`, holding `FrontPage`): the world's name
/// (its menu of worlds), New Page, Connections, Recently Deleted, then his pages under their
/// kinds, as the conversations' drawer from the right has New Conversation and his
/// conversations. A page chosen opens in the page's leaf and the drawer goes; a tap beside it,
/// or a swipe back to the left, puts it away.
struct PagesDrawer: View {
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let width: CGFloat
    let pull: CGFloat

    var body: some View {
        SideDrawer(edge: .leading, drawer: .pages, width: width, pull: pull) {
            FrontPage { (route: Place.WorldRoute) in
                withAnimation(reduceMotion ? nil : .smooth(duration: Motion.standard)) {
                    switch route {
                    case .page(let id): router.show(page: id)
                    default: router.begin(at: route)
                    }
                }
            }
        }
    }
}
