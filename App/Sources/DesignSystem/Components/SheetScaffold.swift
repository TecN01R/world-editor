import SwiftUI

extension View {
    /// A sheet's title and bar (docs/design.md, Sheets): the title inline, in a bar across the
    /// sheet's top, never in the folded Duo's side column, where iOS would put a vertical bar.
    /// Its buttons are the sheet's own: Close where changes apply at once (`SheetClose`), Cancel
    /// and Done where there's something to save (`SheetCancel`, `SheetDone`).
    func sheetScaffold(_ title: LocalizedStringKey) -> some View {
        navigationTitle(title).sheetBar()
    }

    /// The same, for a title that is his words or the world's, as they are.
    func sheetScaffold(verbatim title: String) -> some View {
        navigationTitle(title).sheetBar()
    }

    /// A title that is a menu (`toolbarTitleMenu`): iOS shows the menu, and its arrow, only on a
    /// title in the bar, not a large one (Kevin, 2026-11-30, of the world's name: "I can no
    /// longer change worlds at the top?").
    func menuTitle() -> some View {
        navigationBarTitleDisplayMode(.inline)
    }

    /// What's beside, folded: the inspector's sheet, at full height (docs/design.md, The shell).
    func besideSheet() -> some View {
        presentationDetents([.large])
            .presentationDragIndicator(.visible)   // iOS's grab handle, to pull it down (Kevin, 2026-11-30: "missing some chrome like drag and close")
    }

    /// How wide the page beside a conversation is, unfolded: half the display, as Claude's
    /// artifact beside its chat (Kevin, 2026-11-30: "This side page isn't big enough"; iOS's
    /// own inspector width was a third). iOS's own setting for the inspector's width.
    func besideWidth() -> some View {
        inspectorColumnWidth(min: Layout.besideNarrowest, ideal: Layout.besideIdeal, max: Layout.besideWidest)
    }

    /// The bar of what's beside: folded, where it's a sheet, across the sheet's top, as a sheet's
    /// is (in the Duo's column, the sheet covered it: render of 2026-11-30); unfolded, in the
    /// column beside it, as every bar is.
    @ViewBuilder func besideBar(folded: Bool) -> some View {
        if folded {
            sheetBar()   // a sheet's own bar, across its top, with Close and Expand
        } else {
            self
        }
    }

    private func sheetBar() -> some View {
        navigationBarTitleDisplayMode(.inline)
            .toolbarVerticalBehavior(.disabled)
    }
}

/// Close, for a sheet whose changes apply at once.
struct SheetClose: ToolbarContent {
    let action: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: Symbols.close, action: action) }
    }
}

/// Cancel, for a sheet with something to save: it goes without saving.
struct SheetCancel: ToolbarContent {
    let action: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: Symbols.close, action: action) }
    }
}

/// Done, for a sheet with something to save: it saves, when there is something it can save.
struct SheetDone: ToolbarContent {
    var canSave = true
    let action: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button("Done", systemImage: Symbols.done, action: action).disabled(!canSave)
        }
    }
}
