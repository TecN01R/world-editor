import SwiftUI

/// A temporary experiment (2026-11-30), to find what keeps iOS's search button out of the bar's
/// other buttons while a message is typed: a scene launched with `-shell <names>` tries those
/// ways. Release builds try none. Goes once it's found.
enum ShellTrial {
    static func tries(_ way: String) -> Bool {
        #if DEBUG
        (UserDefaults.standard.string(forKey: "shell") ?? "").split(separator: ",").contains { $0 == way }
        #else
        false
        #endif
    }
}

extension View {
    /// A conversation's search, and what becomes of it while a message is typed.
    @ViewBuilder func trialFind(text: Binding<String>, composing: Bool) -> some View {
        if ShellTrial.tries("behind") {
            // The search declared from behind the screen, and not at all while he types.
            background {
                if !composing {
                    Color.clear.searchable(text: text, prompt: "Find in Conversation").searchToolbarBehavior(.minimize)
                }
            }
        } else {
            searchable(text: text, prompt: "Find in Conversation")
                .searchToolbarBehavior(.minimize)
                .toolbarVisibility(ShellTrial.tries("bar") && composing ? .hidden : .automatic, for: .bottomBar)
        }
    }
}
