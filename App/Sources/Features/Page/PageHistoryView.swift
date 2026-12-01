import SwiftUI
import DesignTokens
import WriterCore

/// A page's history (docs/design.md, Pages and a page), from the page's History button: every
/// substantial edit to it, newest first, on a timeline, with who made it and what it changed
/// (Kevin, 2026-11-30: "a history of every substantial edit with the timeline and the author of
/// the edit"). His own, from when the history began; the companion's, all of them, as the
/// conversations' records have them from before.
struct PageHistoryView: View {
    @Environment(Library.self) private var library
    @Environment(Companion.self) private var companion
    @Environment(\.dismiss) private var dismiss
    let page: UUID
    @State private var kept = PageHistory(page: UUID())

    var body: some View {
        let edits = entries
        NavigationStack {
            List {
                ForEach(Array(edits.enumerated()), id: \.element.id) { i, edit in
                    TimelineRow(mark: .point, top: i > 0) {
                        Ago(date: edit.date)
                        Text(author(edit.author)).role(.label)
                        ForEach(Array(edit.changes.enumerated()), id: \.offset) { _, change in line(change) }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .listStyle(.plain)
            .environment(\.defaultMinListRowHeight, 0)
            .overlay {
                if edits.isEmpty {
                    ContentUnavailableView {
                        Label("No History Yet", systemImage: Symbols.changes)
                    } description: {
                        Text("Your edits to this page, and what the companion puts into it, show here.")
                    }
                }
            }
            .sheetScaffold(verbatim: "History")
            .navigationSubtitle(library.page(page)?.heading ?? "")
            .toolbar {
                SheetClose { dismiss() }
            }
        }
        .task {
            WorldWriter.shared.wait()   // what was just kept, on disk
            kept = (try? library.historyStore?.load(page)) ?? PageHistory(page: page)
        }
    }

    /// The kept edits and, for what the companion did before the history began, its records in
    /// the conversations; newest first.
    private var entries: [PageHistory.Edit] {
        var seen = kept.turns, edits = kept.edits
        var talks: [UUID: Conversation] = [:]
        for talk in [companion.conversation] + companion.others + companion.worldConversations where talks[talk.page] == nil {
            talks[talk.page] = talk
        }
        for talk in talks.values {
            for turn in talk.turns {
                guard let record = turn.filed, !seen.contains(turn.id) else { continue }
                let changes = library.describe(record).filter { $0.action.page == page }.compactMap(Self.change)
                guard !changes.isEmpty else { continue }
                seen.insert(turn.id)
                edits.append(.init(date: record.date ?? turn.answered ?? turn.asked,
                                   author: .companion(conversation: talk.page, turn: turn.id), changes: changes))
            }
        }
        return edits.sorted { $0.date > $1.date }
    }

    /// A line of what a filing did, as a change in the history.
    private static func change(_ line: FilingLine) -> PageHistory.Change? {
        switch line.action {
        case .placed, .described: line.words.map(PageHistory.Change.added)
        case .value, .replaced: .fact(line.label ?? "", from: line.was, to: line.words)
        case .renamed: .renamed(from: "", to: line.page)
        default: nil
        }
    }

    /// Who made an edit: him, or the companion, from which conversation.
    private func author(_ author: PageHistory.Author) -> String {
        switch author {
        case .you: return "You"
        case .companion(let conversation, _):
            if conversation == page { return "The companion, from this page\u{2019}s conversation" }
            let title = companion.worldConversations.first { $0.page == conversation }?.title
            return title.map { "The companion, from \u{201C}\(Typeset.printed($0))\u{201D}" } ?? "The companion"
        }
    }

    /// One thing an edit changed: his words in his face, the app's labels in its own, as the
    /// conversation shows what his words did (`LandingLine`; Kevin's screenshot, 2026-12-01, of a
    /// field's name set in his face here: "possible font inconsistency").
    @ViewBuilder private func line(_ change: PageHistory.Change) -> some View {
        switch change {
        case .renamed(let from, let to):
            Label { LandingLine(label: from.isEmpty ? "Named" : "Renamed", words: to, was: from.isEmpty ? nil : from) }
                icon: { Image(systemName: Symbols.rename) }
        case .fact(let name, let from, let to):
            Label { LandingLine(label: name, words: to, was: from) }
                icon: { Image(systemName: Symbols.fields) }
        case .added(let text):
            Label { Text(Typeset.printed(text)).role(.value).lineLimit(4) } icon: { Image(systemName: Symbols.add) }
        case .removed(let text):
            Label { Text(Typeset.printed(text)).role(.value).strikethrough().lineLimit(4) }
                icon: { Image(systemName: Symbols.removeField) }
        case .rewrote(_, let to):
            Label { Text(Typeset.printed(to)).role(.value).lineLimit(4) } icon: { Image(systemName: Symbols.edit) }
        }
    }
}
