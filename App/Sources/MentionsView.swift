import SwiftUI
import WriterCore

/// The pages that `@`-link to the open page. A sheet, as content to browse
/// rather than commands: half height to glance, full to read; tapping one opens it.
struct MentionsView: View {
    @Environment(Library.self) private var library
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let mentions = library.mentions(of: library.document.id)
        NavigationStack {
            List(mentions) { page in
                Button {
                    dismiss()
                    router.follow(to: page.id)
                } label: {
                    PageRow(page: page)
                }
                .tint(.primary)
                .calmRow()
            }
            .listStyle(.plain)   // as the pages list: plain, no lines between rows
            .overlay {
                if mentions.isEmpty {
                    ContentUnavailableView("No Mentions", systemImage: "at",
                                           description: Text("Pages that link here with @ or in a field show up here."))
                }
            }
            .lookBackground()
            .navigationTitle("Mentions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            // A stock sheet: its bar across the top, not in the folded Duo's side column.
            .toolbarVerticalBehavior(.disabled)
        }
        .presentationDetents([.medium, .large])
    }
}
