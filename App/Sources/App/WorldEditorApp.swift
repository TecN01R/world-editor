import SwiftUI
import Guardrails
import WriterCore

@main
struct WorldEditorApp: App {
    @State private var library = Library()
    @State private var companion = Companion()
    @State private var navigator = Navigator()
    @Environment(\.scenePhase) private var phase

    private var root: some View {
        AppShell()
            #if DEBUG
            .sceneDirector()   // a scene's set-up after launch (Debug/Scenes/), inside the environment it reads
            #endif
            // A link to a page (`RichText.url`) in SwiftUI's text turns World to it. Within World
            // a name is followed instead, so Back retraces the way (`PageScreen`); the text views'
            // own links ask the navigator themselves.
            .environment(\.openURL, OpenURLAction { [navigator] url in
                guard let id = RichText.page(url) else { return .systemAction }
                navigator.show(page: id)
                return .handled
            })
            .environment(library)
            .environment(companion)
            .environment(navigator)
    }

    var body: some Scene {
        WindowGroup {
            root
        }
        .onChange(of: phase) { _, phase in
            if phase != .active { library.flushAll() }   // never lose the last edits
            else { library.removeExpired() }   // the app may stay open past a page's 30 days
        }
        // The main thread's stalls, logged while the app is in front (`StallWatch`).
        .onChange(of: phase, initial: true) { _, phase in
            if phase == .active { StallWatch.shared.start() } else { StallWatch.shared.stop() }
        }
    }
}
