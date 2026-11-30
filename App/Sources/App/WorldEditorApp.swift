import SwiftUI
import Guardrails
import WriterCore

@main
struct WorldEditorApp: App {
    @State private var library = Library()
    @State private var companion = Companion()
    @State private var navigator = Navigator()
    @Environment(\.scenePhase) private var phase

    /// The look (`Ink`) in what UIKit draws: the window behind everything (and, if iOS lets it,
    /// the Duo's side column), and the writing's caret and selection. What it doesn't colour (menus,
    /// alerts, iOS's own sheets) is in iOS's softer dark grey, its sheets' and popovers' own, rather
    /// than its black (Kevin, 2026-11-27: "maybe it's all the black it doesn't feel soothing or
    /// welcoming"): iOS's own colours, one level up.
    private static func applyLook() {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.traitOverrides.userInterfaceLevel = .elevated
            for window in scene.windows {
                window.backgroundColor = Ink.surface
                window.tintColor = Ink.emphasis
            }
        }
    }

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
            .tint(.primary)   // every control white (`Ink`)
            .onAppear(perform: Self.applyLook)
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
