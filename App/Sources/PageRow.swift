import SwiftUI
import WriterCore

/// A page as every list of pages shows it (Pages, Mentions, a page's "Mentioned In"): its name,
/// then how it begins, or the line the list has for it in its place (a search's match, a quote);
/// what's on it, not its bookkeeping. A white dot while the companion has made or added to it
/// and the author hasn't opened it (`Library.unseen`).
struct PageRow: View {
    @Environment(Library.self) private var library
    let page: WriterCore.Document
    /// The line under the name in place of how the page begins.
    var line: String?
    /// Words to show in bold in the name and that line: a search's terms.
    var marking: [String] = []
    /// How many lines the line under the name may take; nil for as many as it needs.
    var lineLimit: Int? = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                Text(marked(page.displayName))
                    .font(.authored(.headline))
                    .lineLimit(1)
                if library.unseen.contains(page.id) {
                    Circle()
                        .fill(Color(Look.emphasis))
                        .frame(width: 8, height: 8)
                        .accessibilityLabel("New")
                }
            }
            if let line = line.map(marked) ?? (page.preview.isEmpty ? nil : AttributedString(page.preview)) {
                Text(line)
                    .font(.authored(.subheadline))
                    .foregroundStyle(.secondary)
                    .lineLimit(lineLimit)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    /// `text` with every word of `marking` in bold.
    private func marked(_ text: String) -> AttributedString {
        var s = AttributedString(text)
        for term in marking {
            var from = s.startIndex
            while let r = s[from...].range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) {
                s[r].inlinePresentationIntent = .stronglyEmphasized
                s[r].foregroundColor = .primary
                from = r.upperBound
            }
        }
        return s
    }
}
