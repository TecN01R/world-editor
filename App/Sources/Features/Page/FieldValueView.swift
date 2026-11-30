import SwiftUI
import DesignTokens
import WriterCore

/// A field's value: the standard control for its kind, without its label
/// (the name sits beside it), or with its name over it as part of the control
/// where the two are stacked (`FactBlock`). The same where the page is read as where it's
/// edited (`EntryView`): a tap on the value changes it.
struct FieldValueView: View {
    /// Where the value stands.
    enum Place {
        /// In a sample of the control (the Kind picker's), which keeps iOS's own look and size.
        case sample
        /// Beside its name in a fact's row on a page: each of its buttons and menus is a row
        /// tall to the touch.
        case row
        /// Under its name in a fact's block on a page (`FactBlock`): the block, name and all,
        /// is the control's label, so a tap anywhere on the fact changes it.
        case block
    }

    @Environment(Library.self) private var library
    @Environment(Router.self) private var router
    let field: FieldDefinition
    @Binding var value: FieldValue?
    let focused: FocusState<UUID?>.Binding
    var place = Place.sample
    /// The calendar is up, to change a date.
    @State private var pickingDate = false

    /// On a page a value reads as it does where the page is read until he taps it: a date in
    /// words, "Yes" or "No", a name with no arrows beside it. The page is then the same page
    /// with the keyboard up, not a form (review of the first render, 2026-11-28).
    private var onPage: Bool { place != .sample }

    var body: some View {
        switch field.kind {
        case .text:
            typed(TextField(field.name, text: text, prompt: Text("Add").font(.body)))
        case .longText:
            typed(TextField(field.name, text: text, prompt: Text("Add").font(.body), axis: .vertical))
        case .number:
            typed(TextField(field.name, value: number, format: .number, prompt: Text("Add").font(.body))
                .keyboardType(.decimalPad))
        case .date:
            if case .date(let date)? = value, onPage {
                // In words, as it reads; tapped, iOS's own calendar under it.
                Button { pickingDate = true } label: { target(Text(reads).role(.value)) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(field.name)
                    .accessibilityValue(reads)
                    .accessibilityHint("Changes the date")
                    .popover(isPresented: $pickingDate) {
                        DatePicker(field.name, selection: Binding { date } set: { value = .date($0) }, displayedComponents: .date)
                            .datePickerStyle(.graphical)
                            .labelsHidden()
                            .padding(Spacing.inset)
                            .presentationCompactAdaptation(.popover)
                    }
                    .sensoryFeedback(.selection, trigger: date)
            } else if case .date(let date)? = value {
                DatePicker(field.name, selection: Binding { date } set: { value = .date($0) }, displayedComponents: .date)
                    .labelsHidden()
                    .sensoryFeedback(.selection, trigger: date)
            } else {
                Button { value = .date(Date()) } label: { target(Text("Add Date")) }
            }
        case .choice:
            dropdown(text, current: text.wrappedValue.isEmpty ? nil : text.wrappedValue) {
                Text("None").tag("")
                ForEach(field.options, id: \.self) { Text($0).tag($0) }
            }
        case .toggle:
            let isOn = Binding { if case .toggle(true)? = value { true } else { false } } set: { value = .toggle($0) }
            if onPage {
                Toggle(field.name, isOn: isOn)
                    .toggleStyle(WordToggleStyle(stacked: place == .block))   // "Yes" or "No", as it reads; a tap changes it
                    .accessibilityLabel(field.name)
                    .sensoryFeedback(.selection, trigger: value)
            } else {
                Toggle(field.name, isOn: isOn)
                    .labelsHidden()
                    .stockSwitch()   // iOS's own colour when on: in white, as the other controls are, on looked like off
                    .sensoryFeedback(.selection, trigger: value)
            }
        case .page:
            HStack(spacing: Spacing.gap) {
                let name = page.wrappedValue.flatMap { id in library.pages.first { $0.id == id }?.heading }
                // The name tapped: its page first, then the names to change it to (Kevin,
                // 2026-11-29: "It's also not immediately evident how to edit these fields, at
                // least the ones with a link"). Read or edited, the same menu.
                dropdown(page, current: name) {
                    if let id = page.wrappedValue, let name {
                        Button("Open \(Typeset.printed(name))", systemImage: Symbols.open) { router.follow(to: id) }
                    }
                } options: {
                    Text("None").tag(UUID?.none)
                    ForEach(candidates) { Text($0.heading).tag(Optional($0.id)) }
                } more: {
                    Button("New \(library.schema.type(field.pageType)?.name ?? "Page")…", systemImage: "plus") {
                        library.fieldsRequest = .newPage(field: field.id)
                    }
                }
            }
        }
    }

    /// The value in words, as the page read shows it (`EntryView`).
    private var reads: String {
        Typeset.printed(value?.display { id in library.pages.first { $0.id == id }?.heading } ?? "")
    }

    /// A value that is typed: in his words' face, named for VoiceOver (which read the value
    /// alone), and given the keyboard when its fact is asked for. In a fact's block its name
    /// stands over it, and a tap on the name or beside the value puts the keyboard in it; a tap
    /// on the value itself is the text field's own, the caret where he tapped.
    @ViewBuilder private func typed(_ control: some View) -> some View {
        let control = control
            .role(.value)
            .accessibilityLabel(field.name)
            .focused(focused, equals: field.id)
        if place == .block {
            FactBlock { Text(field.name).accessibilityHidden(true) } value: { control }   // (the text field says its name)
                .background {
                    Color.clear
                        .contentShape(.rect)
                        .onTapGesture { focused.wrappedValue = field.id }
                }
        } else {
            control
        }
    }

    /// A button's or menu's label: in a fact's row, a row tall to the touch; in a fact's block,
    /// the whole block, the fact's name over the value.
    @ViewBuilder private func target(_ label: some View) -> some View {
        switch place {
        case .sample: label
        case .row: label.inFactRow()
        case .block: FactBlock { Text(field.name) } value: { label }
        }
    }

    /// A pull-down like a menu-style Picker (value in the tint, white here, per
    /// the HIG), but its value stays on one line (truncated), so a long page
    /// name never wraps the row. `current` is the user's value, nil for none.
    private func dropdown<First: View, More: View>(_ selection: Binding<some Hashable>, current: String?,
                                                  @ViewBuilder first: () -> First = { EmptyView() },
                                                  @ViewBuilder options: () -> some View,
                                                  @ViewBuilder more: () -> More = { EmptyView() }) -> some View {
        Menu {
            first()
            Picker(field.name, selection: selection, content: options).pickerStyle(.inline)
            more()
        } label: {
            target(HStack(spacing: Spacing.tight) {
                if let current {
                    // A page's name underlined, as the link it is where the page is read.
                    Text(Typeset.printed(current)).role(.value).lineLimit(1).underline(field.kind == .page && onPage)
                } else {
                    Text("Choose")
                }
                // The arrows only where there's nothing chosen yet, or in a sample of the control:
                // a value on a page reads as it does where the page is read.
                if current == nil || !onPage { Image(systemName: "chevron.up.chevron.down").imageScale(.small) }
            })
        }
        .sensoryFeedback(.selection, trigger: selection.wrappedValue)
        .accessibilityLabel(field.name)
        .accessibilityValue(current ?? "None")
        .accessibilityHint(field.kind == .page && current != nil ? "Opens it, or changes it" : "Changes it")
    }

    /// Pages this field may link to: of its type, if it names one.
    private var candidates: [WriterCore.Document] {
        library.pages.filter { page in
            page.id != library.document.id && !page.heading.isEmpty
                && (field.pageType == nil || page.type == field.pageType)
        }
    }

    private var text: Binding<String> {
        Binding { if case .text(let s)? = value { s } else { "" } } set: { value = $0.isEmpty ? nil : .text($0) }
    }

    private var number: Binding<Double?> {
        Binding { if case .number(let n)? = value { n } else { nil } } set: { value = $0.map(FieldValue.number) }
    }

    private var page: Binding<UUID?> {
        Binding { if case .page(let id)? = value { id } else { nil } } set: { value = $0.map(FieldValue.page) }
    }
}
