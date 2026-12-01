import SwiftUI

/// A temporary experiment (2026-11-30), to find what takes the bar's buttons from the first
/// screen of what's open when the Duo is folded: a scene launched with `-shell <names>` leaves
/// those parts of the shell out. Release builds never leave anything out. Goes once it's found.
enum ShellTrial {
    static func without(_ part: String) -> Bool {
        #if DEBUG
        (UserDefaults.standard.string(forKey: "shell") ?? "").split(separator: ",").contains { $0 == part }
        #else
        false
        #endif
    }
}

extension View {
    /// iOS's search, unless the trial leaves `part` out.
    @ViewBuilder func trialSearchable(_ part: String, text: Binding<String>, prompt: String) -> some View {
        if ShellTrial.without(part) {
            self
        } else {
            searchable(text: text, prompt: Text(prompt)).searchToolbarBehavior(.minimize)
        }
    }
}
