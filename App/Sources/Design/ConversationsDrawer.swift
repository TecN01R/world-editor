import SwiftUI
import DesignTokens
import WriterCore

/// The world's conversations (docs/design.md, The two leaves): the drawer from the right
/// (`SideDrawer`), the same as the pages' from the left (`PagesDrawer`) (Kevin, 2026-11-29: "I'd
/// actually make it like an overlay drawer"; and of the list: "the ability to start a new one or
/// manage the other ones"). New Conversation first, then his conversations, the one he was last
/// in first, the one in front marked. A row tapped opens that conversation; swiped or held, it
/// is renamed or deleted. A tap beside it, or a swipe back to the right, closes it.
/// Everything said in any of them files into the same pages: the world's memory is its pages.
struct ConversationsDrawer: View {
    @Environment(Library.self) private var library
    @Environment(Companion.self) private var companion
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How wide it is.
    let width: CGFloat
    /// How far a swipe on Talk has pulled it out so far, while it isn't open.
    let pull: CGFloat
    @State private var renaming: Conversation?
    @State private var newName = ""
    @State private var deleting: Conversation?

    var body: some View {
        SideDrawer(edge: .trailing, drawer: .conversations, width: width, pull: pull) {
            List {
                DrawerHead(title: "Conversations", makes: "New Conversation", symbol: Symbols.newConversation) {
                    withAnimation(motion) { router.open(conversation: UUID()) }
                }
                .contentsRow(above: 0, below: Spacing.row)
                ForEach(companion.worldConversations, id: \.page) { row($0) }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
        .alert("Rename Conversation", isPresented: Binding { renaming != nil } set: { if !$0 { renaming = nil } },
               presenting: renaming) { talk in
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Rename") { companion.renameWorldConversation(talk.page, to: newName, in: library) }
        }
        .confirmationDialog("Delete this conversation?", isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } },
                            titleVisibility: .visible, presenting: deleting) { talk in
            Button("Delete Conversation", role: .destructive) { delete(talk) }
        } message: { _ in
            Text("What it put into your pages stays in them.")
        }
    }

    /// One conversation: his name for it or his first words, and when it was last added to.
    private func row(_ talk: Conversation) -> some View {
        let current = talk.page == router.conversation
        return Button { withAnimation(motion) { router.open(conversation: talk.page) } } label: {
            EntityRow(name: Typeset.printed(talk.title ?? "New Conversation"),
                      line: talk.lastActive.map { $0.formatted(.relative(presentation: .named)) })
        }
        .buttonStyle(.plain)
        .contentsRow()
        .listRowBackground(current ? Color(.raised2) : Color.clear)   // the one in front
        .accessibilityAddTraits(current ? .isSelected : [])
        .swipeActions {
            Button("Delete", systemImage: Symbols.delete, role: .destructive) { deleting = talk }
                .swipeAction(deletes: true)
            Button("Rename", systemImage: Symbols.rename) { rename(talk) }
                .swipeAction()
        }
        .contextMenu {
            Button("Rename\u{2026}", systemImage: Symbols.rename) { rename(talk) }
            Button("Delete\u{2026}", systemImage: Symbols.delete, role: .destructive) { deleting = talk }
        }
    }

    private func rename(_ talk: Conversation) {
        newName = talk.name ?? ""
        renaming = talk
    }

    private func delete(_ talk: Conversation) {
        let wasOpen = talk.page == router.conversation
        companion.deleteWorldConversation(talk.page, in: library)
        // The one in front gone: the next one, or a new one.
        if wasOpen {
            let next = companion.worldConversations.first?.page ?? UUID()
            router.place.talk = [.conversation(next)]
        }
    }

    /// Slides, or with Reduce Motion fades.
    private var motion: Animation? { reduceMotion ? nil : .smooth(duration: Motion.standard) }
}
