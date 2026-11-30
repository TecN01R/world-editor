import SwiftUI
import DesignTokens
import WriterCore

/// A menu revealed by the content sliding aside (`RevealsMenus`), lying on the ground under it:
/// all his pages at the left, all his conversations at the right, each the same (Kevin,
/// 2026-11-29: "Both can be managed the same way"; "the content sort of shrinks down and the
/// menus reveal themselves"). Only its column of rows: the sliding, the ground, and putting it
/// away by a tap on the content or a swipe back are `RevealsMenus`'. While it's out, it is all
/// VoiceOver reads, and VoiceOver's gesture for going back puts it away.
struct SideDrawer<Content: View>: View {
    @Environment(Router.self) private var router
    let width: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .frame(width: width)
            .frame(maxHeight: .infinity, alignment: .top)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape) { router.drawer = nil }
    }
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
            .buttonStyle(.row)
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

/// All his pages, the menu at the left (`SideDrawer`, holding `FrontPage`): the world's name
/// (its menu of worlds), New Page, Connections, Recently Deleted, then his pages under their
/// kinds, as the conversations' drawer from the right has New Conversation and his
/// conversations. A page chosen opens in the page's leaf and the content comes back.
struct PagesDrawer: View {
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let width: CGFloat

    var body: some View {
        SideDrawer(width: width) {
            FrontPage { (route: Place.WorldRoute) in
                router.fromDrawer({
                    switch route {
                    case .page(let id): router.show(page: id)
                    default: router.begin(at: route)
                    }
                }, animation: reduceMotion ? nil : .spring(Settle.spring))
            }
        }
    }
}

/// A row that opens something, in a drawer (a page, a conversation, New Page…) or in a leaf (a
/// page his words went to, Mentioned In, a note): pressed as a plain button is, but never set off
/// by a swipe that began on it. The swipes run beside the rows, and a row under the finger fired
/// as the swipe put the drawer away (Kevin, 2026-11-30: "when I'm closing the drawer it almost
/// always switches conversations or opens new pages which should never happen"): a tap ending a
/// sideways swipe does nothing (`Swipe.holdsTaps`).
struct RowButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Row(configuration: configuration) }

    private struct Row: View {
        @Environment(Swipe.self) private var swipe: Swipe?
        let configuration: Configuration

        var body: some View {
            Button(role: configuration.role) {
                if swipe?.holdsTaps != true { configuration.trigger() }
            } label: {
                configuration.label
            }
            .buttonStyle(.plain)
        }
    }
}

extension PrimitiveButtonStyle where Self == RowButtonStyle {
    /// A row that opens something (`RowButtonStyle`).
    static var row: RowButtonStyle { RowButtonStyle() }
}
