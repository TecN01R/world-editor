import SwiftUI
import DesignTokens

extension View {
    /// What the search found, marked a moment as it comes into view (a message opened from the
    /// sidebar's search: Kevin, 2026-11-30, "Jump to message?"): a wash of the accent behind it.
    func foundMark(_ shown: Bool) -> some View {
        background {
            if shown {
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .fill(.tint.opacity(0.18))
                    .padding(-Spacing.gap)
                    .transition(.opacity)
            }
        }
    }
}

extension AttributedString {
    /// The words found, marked wherever they are in it, as iOS's find marks them in a page: its
    /// yellow behind them, dark on it (Kevin, 2026-11-30, of a whole message washed: "You can't
    /// highlight exact text?"). Case and accents aside, as the find counts them.
    func marking(found query: String) -> AttributedString {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return self }
        var marked = self
        var from = marked.startIndex
        while from < marked.endIndex,
              let range = marked[from...].range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) {
            marked[range].backgroundColor = Color(uiColor: .systemYellow)
            marked[range].foregroundColor = Color(uiColor: .black)
            from = range.upperBound
        }
        return marked
    }
}
