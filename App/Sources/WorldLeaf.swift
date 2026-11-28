import SwiftUI
import WriterCore

/// World (docs/design.md, World): his world as it stands. It opens on the front page (for now
/// the pages list), and a name he follows turns to that page. What it shows is the end of
/// World's trail (`Router.place`).
struct WorldLeaf: View {
    @Environment(Library.self) private var library
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router
        Group {
            switch router.place.world.last {
            case nil:
                PageList {
                    library.newPage()
                    router.editing = library.selection   // a new page is for writing on
                }
            case .connections:
                WorldMapView { router.follow(to: $0) }
            case .recentlyDeleted:
                PageList {}
            case .page(let id):
                // The page on screen is the library's (`Leaves` keeps the two in step), so it is
                // never shown with another page's contents.
                if library.selection == id {
                    if router.editing == id {
                        EditorView(focusMode: $router.focus, focusControls: $router.focusControls, chromeHidden: false) {
                            router.editing = nil
                        }
                    } else {
                        EntryView(page: library.document) { router.editing = id }
                    }
                }
            }
        }
        // A name in World is followed, so Back retraces the way.
        .environment(\.openURL, OpenURLAction { [router] url in
            guard let id = RichText.page(url) else { return .systemAction }
            router.follow(to: id)
            return .handled
        })
    }
}
