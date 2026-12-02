import SwiftUI
import UIKit
import DesignTokens
import WriterCore

/// A page (docs/design.md, Pages and a page): read, or edited where he tapped it. Edit means the
/// keyboard is up on the same page, nothing moved; the keyboard leaving ends it (`PageEditor`).
/// Pushed over a space, with iOS's own Back; or beside a conversation, as Claude opens an
/// artifact beside its chat, only read, with Close and Edit.
struct PageScreen: View {
    @Environment(Library.self) private var library
    @Environment(Navigator.self) private var navigator
    let page: UUID
    /// Beside a conversation (the inspector), not pushed over a space.
    var beside = false
    /// How far down the page he is, the same read and edited.
    @State private var scroll = PageScroll()
    /// Where the keyboard starts: what he tapped. Nil until he has (a scene opens a page in
    /// Edit mode, and its keyboard waits for a tap).
    @State private var start: EditStart?
    /// The page's history is showing.
    @State private var showingHistory = false
    /// Delete Page is asking first.
    @State private var deleting = false

    var body: some View {
        ZStack {
            // The page being edited is the library's open page, which its editor writes to
            // (`AppShell` keeps the navigator's page and the library's in step).
            if navigator.editing == page, library.selection == page {
                // In Focus mode the writing is over everything (`FocusScreen`). Stepping into it
                // and out of it fades, so the keyboard is handed straight from the one editor to
                // the other and never goes down between them.
                if !navigator.focus {
                    EditorView(start: start, scroll: scroll, onFocus: enterFocus)
                        .transition(.opacity)
                }
            } else if let document = library.page(page)?.document {
                // By its id, so a page under another is never shown with that one's contents.
                // Beside a conversation it's only read: Edit opens the page itself.
                EntryView(page: document, scroll: scroll, readOnly: beside) { tapped in
                    guard !beside else { return }
                    start = tapped
                    navigator.editing = page
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // Its name, for iOS's list of the screens behind when Back is held (it was a blank line:
        // Kevin's screenshot, 2026-12-01). Beside a conversation nothing is behind it: no name.
        .nameForBack(beside ? "" : library.page(page)?.document.displayName ?? "")
        .toolbar { bar }
        .sheet(isPresented: $showingHistory) { PageHistoryView(page: page) }
        // Back from Focus mode the keyboard is in the writing, wherever Edit began.
        .onChange(of: navigator.focus, initial: true) { _, focus in
            if focus { start = .writing }
        }
        // Opened by Edit in the page beside: on writing at its end, as VoiceOver's Edit on a page
        // does. Its change too, not only its appearing: the page may be behind already, Back to it.
        .onChange(of: navigator.editsAsItOpens, initial: true) { _, opens in
            guard !beside, opens == page, let document = library.page(page)?.document else { return }
            navigator.editsAsItOpens = nil
            library.cursor = document.end
            start = .writing
            navigator.editing = page
        }
        // A name in a page is followed, in the same place, so Back retraces the way he came.
        .environment(\.openURL, OpenURLAction { [navigator] url in
            guard let id = RichText.page(url) else { return .systemAction }
            navigator.follow(to: id)
            return .handled
        })
    }

    @ToolbarContentBuilder private var bar: some ToolbarContent {
        if beside { besideBar } else { ownBar }
    }

    /// Beside a conversation the page is only read, as Claude's artifact: Close, Edit, which
    /// opens the page itself with the keyboard at the end of its writing (its history and its
    /// conversation are there too), and Find at the foot (Kevin, 2026-12-01: "No history. Just
    /// expand which actually brings you to the page to edit, and search (for now)"; then "Lets
    /// replace that maximize button with an edit button"): folded the page already fills the
    /// display, so what opening it adds is writing in it.
    @ToolbarContentBuilder private var besideBar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Close", systemImage: Symbols.close) { navigator.closeBeside() }
        }
        ToolbarItem(placement: .primaryAction) {
            Button("Edit", systemImage: Symbols.edit) {
                withAnimation(.smooth(duration: Motion.standard)) { navigator.editBeside() }
            }
        }
        findAtFoot
    }

    @ToolbarContentBuilder private var ownBar: some ToolbarContent {
        if navigator.editing == page { editBar } else { readBar }
    }

    /// In Edit, only what typing needs, as Notes shows Done while a note is typed in: Focus
    /// (while the writing has the keyboard) and Done; the bar over the keyboard has the
    /// formatting (Kevin, 2026-12-01, asked how he'd reorganize them: "Yes"). The page's other
    /// buttons are back once he's done: with them too, the Duo's column above the keyboard had
    /// room for none, and iOS folded them all, Done with them, into one menu (Kevin's
    /// screenshot, 2026-12-01: "I mean there's A LOT in here").
    @ToolbarContentBuilder private var editBar: some ToolbarContent {
        if navigator.writing {
            ToolbarItem(placement: .primaryAction) {
                Button("Focus Mode", systemImage: Symbols.focus, action: enterFocus)
            }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Done", systemImage: Symbols.done, action: doneEditing)
        }
    }

    /// Its own buttons in iOS's bar, no More menu (Kevin, 2026-11-30: "Unnecessary number of
    /// buttons collapsed into the ... menu"): its conversation, an island of its own under Back,
    /// then History and Delete Page together in one (Kevin, 2026-12-01, of Delete alone in a More
    /// menu: "Delete is still a menu item? Why?"; of them apart: "The history and the trash
    /// should be part of the same island"). Delete asks first, which is what keeps it from being
    /// "dangerous to keep it here as a main option" (2026-11-30). Find is at the foot. No Edit: a
    /// tap on the page edits it where he tapped, as Notes does, and VoiceOver has Edit as the
    /// page's action.
    @ToolbarContentBuilder private var readBar: some ToolbarContent {
        if navigator.navigation.talkingAbout != page {
            ToolbarItem(placement: .primaryAction) {
                Button("Talk About This Page", systemImage: Symbols.talk) { navigator.talk(about: page) }
            }
            ToolbarSpacer(.fixed, placement: .primaryAction)
        }
        ToolbarItem(placement: .primaryAction) {
            Button("History", systemImage: Symbols.changes) { showingHistory = true }
        }
        ToolbarItem(placement: .primaryAction) {
            Button("Delete Page", systemImage: Symbols.delete, role: .destructive) { deleting = true }
                // Asked first (Kevin, 2026-11-30: "Deleting a page should require a confirmation I
                // just accidentally deleted wren"), in iOS's dialog grown from the button, as every
                // question asked from a button is (2026-12-01: "Yes obviously we want consistency
                // everywhere").
                .confirmationDialog("Delete \u{201C}\(library.page(page)?.document.displayName ?? "")\u{201D}?",
                                    isPresented: $deleting, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) { library.delete(page) }
                } message: {
                    Text("It stays in Recently Deleted for 30 days.")
                }
        }
        // Not while its conversation is beside it: that one's Find is in the corner then, as a
        // page's is beside a conversation.
        if navigator.navigation.talkBeside != page { findAtFoot }
    }

    /// Find in Page in the foot's trailing corner, where a list's search is (Kevin, 2026-12-01:
    /// "Can we put search back in the bottom corner"). iOS's find bar, not a search field: it
    /// finds within the one page (`PageFind`).
    @ToolbarContentBuilder private var findAtFoot: some ToolbarContent {
        ToolbarSpacer(.flexible, placement: .bottomBar)
        ToolbarItem(placement: .bottomBar) {
            Button("Find in Page", systemImage: Symbols.find) { PageFind.open(in: page) }
        }
    }

    /// Focus mode, the keyboard handed from this page's writing to it.
    private func enterFocus() {
        withAnimation(.smooth(duration: Motion.standard)) { navigator.focus = true }
    }

    /// Done: the keyboard goes (the iPhone keyboard has no key for it), and the page is read again.
    private func doneEditing() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        navigator.editing = nil
    }
}

/// What's beside, unfolded, in iOS's inspector: the page a conversation opened, or a page's own
/// conversation, the page it's about staying in front (Kevin, 2026-12-02: "The primary content
/// should always be on the left ... on the page the page is primary and the conversation is the
/// sheet"). The last shown is kept while it goes, so the inspector closes showing it, not empty.
struct Beside: View {
    @Environment(Navigator.self) private var navigator
    private enum Shown: Equatable { case page(UUID), talk(UUID) }
    @State private var last: Shown?

    private var now: Shown? {
        if let page = navigator.navigation.talkBeside { return .talk(page) }
        return navigator.navigation.pageBeside.map(Shown.page)
    }

    var body: some View {
        Group {
            switch now ?? last {
            case .talk(let page)?: ConversationScreen(about: .page(page), beside: true).id(page)
            case .page(let page)?: PageScreen(page: page, beside: true).id(page)
            case nil: EmptyView()
            }
        }
        .onChange(of: now, initial: true) { _, now in
            if let now { last = now }
        }
    }
}

/// The page beside a conversation: one page, as Claude's artifact panel shows one, a name
/// followed there taking its place. Unfolded it's in the split view's inspector, folded in a
/// full-screen cover, each in a plain stack of its own for its bar (`AppShell`). Never a stack
/// with a path of its own: one of page ids, in the split view's column, crashed SwiftUI whenever
/// a page or its conversation opened (`AnyNavigationPath.Error.comparisonTypeMismatch`, the
/// phone's log, 2026-11-30 20:06).
struct PageBeside: View {
    @Environment(Navigator.self) private var navigator
    /// The page last shown, kept while it goes: closed, it leaves showing the page, not empty
    /// (Kevin's screenshot, 2026-11-30: a blank sheet as he pulled it down).
    @State private var last: UUID?

    var body: some View {
        // The page beside itself, read straight from where he is: kept only in `last`, a view
        // with nothing in it never ran its onChange, and the cover opened black, with no Close
        // (Kevin's screenshot, 2026-11-30 20:44).
        let page = navigator.navigation.pageBeside ?? last
        Group {
            if let page { PageScreen(page: page, beside: true).id(page) }
        }
        .onChange(of: navigator.navigation.pageBeside, initial: true) { _, page in
            if let page { last = page }
        }
    }
}
