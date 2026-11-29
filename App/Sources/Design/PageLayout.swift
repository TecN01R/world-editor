import SwiftUI
import DesignTokens

// Where a page's kind and facts sit under its title, the same read (`EntryView`) and edited
// (`PageFields`), so nothing moves when Edit turns typing on (docs/design.md, Reading). The
// numbers are `PageMetrics`'s. What is tapped where the page is edited is a touch target tall
// through the layout itself, with no touch areas reaching over one another.

extension PageMetrics {
    /// Above the writing where the kind's line is the last thing over it: `aboveWriting` from
    /// the line itself, less the room the line keeps under it (`pageKindLine`).
    static let kindLineToWriting = aboveWriting - kindToFacts
}

extension View {
    /// The page's kind in its place under the title: `titleToKind` above its line and
    /// `kindToFacts` under it. With them the line is a touch target tall, so where the kind is a
    /// menu (the page edited) all of that takes the touch and nothing moves to make room.
    func pageKindLine() -> some View {
        padding(.top, PageMetrics.titleToKind)
            .padding(.bottom, PageMetrics.kindToFacts)
            .frame(minHeight: Sizing.minimumTarget, alignment: .topLeading)
    }

    /// One side of a fact's row (its name or its value), or a control in one: at least a row
    /// tall (`PageMetrics.factRowMinHeight`, growing with the text size) and a touch target wide,
    /// the content centred on the row. All of it takes the touch where it's a control's label.
    func inFactRow() -> some View {
        modifier(FactRowSide())
    }
}

private struct FactRowSide: ViewModifier {
    /// A row's height at this text size.
    @ScaledMetric private var height = PageMetrics.factRowMinHeight

    func body(content: Content) -> some View {
        content
            // Smaller text never makes a row less than a touch target.
            .frame(minWidth: Sizing.minimumTarget, minHeight: max(height, PageMetrics.factRowMinHeight),
                   alignment: .leading)
            .contentShape(.rect)
    }
}

/// A fact whose name and value don't fit side by side (a long value, or large text), as one
/// block: its name's line and, close under it, its value (`PageMetrics.factNameToValue`), with
/// the room a row keeps around its name above and below (`factBlockInset`), so the blocks are
/// parted by their own height as rows are. The block as a whole is at least a touch target each
/// way, and all of it takes the touch: where the page is read a tap on it edits the fact, and
/// where it's edited the block is the label of the value's own control. So neither line needs
/// a row of its own to be touched. (Each had one: a stacked fact took 92 pt, 164 at an
/// accessibility text size, its name stood further from a value of one line than from a longer
/// one, and five facts put the writing a screen and a half down: both reviews, 2026-11-28.)
struct FactBlock<Name: View, Value: View>: View {
    private let name: Name
    private let value: Value
    /// Read so a new text size measures the value's line again.
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.displayScale) private var displayScale

    /// `name` is set as the app's label; `value` brings its own setting.
    init(@ViewBuilder name: () -> Name, @ViewBuilder value: () -> Value) {
        self.name = name()
        self.value = value()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PageMetrics.factNameToValue) {
            name.role(.label)
            // At least a line of his words tall, whatever shows them: a text field is as tall
            // as its font, a little under the line a value is read on, and the page would be
            // that much shorter edited than read.
            value.frame(minHeight: Role.value.lineHeight(displayScale: displayScale), alignment: .leading)
        }
        .padding(.vertical, PageMetrics.factBlockInset)
        .frame(minWidth: Sizing.minimumTarget, minHeight: Sizing.minimumTarget, alignment: .leading)
        .contentShape(.rect)
    }
}

/// A yes-or-no fact where a page is edited: the word it reads as, "Yes" or "No", and a tap
/// changes it (docs/design.md, World: "the same page with the keyboard up"). A switch stood
/// here, green when on, and with the pills and arrows beside it made the page a form the
/// moment he tapped a word of it (review of the first render, 2026-11-28). It is still iOS's
/// toggle underneath: VoiceOver has it as one, with its value.
struct WordToggleStyle: ToggleStyle {
    /// The fact's name stands over the word, the two one block (`FactBlock`), all of which
    /// changes it; otherwise the word is one side of a fact's row.
    var stacked = false

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            let word = Text(configuration.isOn ? "Yes" : "No").role(.value)
            if stacked {
                FactBlock { configuration.label } value: { word }
            } else {
                word.inFactRow()
            }
        }
        .buttonStyle(.plain)
        .accessibilityValue(configuration.isOn ? "Yes" : "No")
        .accessibilityAddTraits(.isToggle)
    }
}
