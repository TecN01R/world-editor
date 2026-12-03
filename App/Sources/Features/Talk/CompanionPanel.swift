import SwiftUI
import UIKit
import DesignTokens
import WriterCore

/// A conversation (docs/design.md, Talk; one of the world's, or a page's own, `ConversationScreen`),
/// laid out as ChatGPT and Claude are: the author's messages on the right in a bubble (New York,
/// their words), what his words did straight under each (`Landing`), and the companion's replies
/// on the left across the reading column (San Francisco), newest at the bottom. What he says is
/// typed in the field at its foot (`Box`). iOS has no chat view: the conversation is stock text,
/// arranged by the app.
struct CompanionPanel: View {
    @Environment(Library.self) private var library
    @Environment(Companion.self) private var companion
    @Environment(Navigator.self) private var navigator
    @Environment(\.scenePhase) private var scenePhase
    /// Where the conversation is scrolled: the newest message, as in Messages.
    @State private var position = ScrollPosition(edge: .bottom)
    /// The arrows beside "2 of 3": the HIG's minimum touch size, growing with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var arrowSize: CGFloat = 44
    /// A reply's version being deleted, asked first.
    @State private var deletingVersion: String?
    /// Which conversation: one of the world's, or a page's own.
    let about: Talk

    /// What the conversation is about: the world as a whole (a stand-in page,
    /// `Library.worldSubject`), or the page.
    private var subject: WriterCore.Document { about.subject(in: library) }

    /// Nothing has been said in this conversation yet: what the companion is doing shows in the
    /// middle of the screen (`empty`) and not at the conversation's end (`status`).
    private var nothingSaid: Bool { companion.conversation.turns.isEmpty }

    /// Whether turn `i` of `turns` is the first of its day: the first of all, or one begun on a
    /// later day than the turn before it.
    private func beginsDay(_ i: Int, in turns: [Conversation.Turn]) -> Bool {
        guard i > 0 else { return true }
        return !Calendar.current.isDate(turns[i - 1].asked, inSameDayAs: turns[i].asked)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                // Until the model is here, only the download shows (over an empty panel).
                let waitsForModel = companion.needsDownload || companion.download != nil
                let turns = waitsForModel ? [] : companion.conversation.turns
                ForEach(Array(turns.enumerated()), id: \.element.id) { i, turn in
                    if beginsDay(i, in: turns) { DayLine(day: turn.asked) }
                    VStack(alignment: .leading, spacing: Spacing.margin) {   // as the turns are apart
                        if let thought = companion.thoughts[turn.question] { reasoning(thought, done: true) }
                        if !turn.question.isEmpty { reply(turn) }   // empty: the author began
                        if let answer = turn.answer {
                            mine(answer, attached: turn.attached ?? [])
                            // What his words did, straight under them and before the reply: the
                            // world answers first (docs/design.md, Talk).
                            filing(from: turn)
                        }
                    }
                    .id(turn.id)
                    .foundMark(navigator.revealingMessage == turn.id)   // the message the search found
                }
                Live { status }   // as the reply is written, only this redraws, not every message
            }
            .readingColumn()   // a reading line, not across the whole unfolded screen
            .padding(.vertical)
        }
        .scrollEdgeEffectStyle(.soft, for: [.top, .bottom])   // softened under the bar at the top and the field, as the page is
        .defaultScrollAnchor(.bottom)
        .defaultScrollAnchor(.top, for: .alignment)          // a short conversation starts at the top
        // Sending brings the conversation to the bottom (`navigator.sent`, below); the reply
        // then grows below without moving it, so you read at your own pace (Kevin).
        .defaultScrollAnchor(.top, for: .sizeChanges)
        .scrollPosition($position)
        .scrollDismissesKeyboard(.interactively)
        .overlay {
            Live {   // the download's progress and the first reply redraw only this
                if let download = companion.download {
                    downloading(download)
                } else if companion.needsDownload {
                    downloadOffer
                } else if nothingSaid, companion.state != .idle {
                    empty
                }
            }
        }
        // A conversation with nothing said in it yet: one line over the field, where he starts
        // (docs/design.md, Talk), at the margin as everything is.
        .overlay(alignment: .bottomLeading) {
            if nothingSaid, companion.state == .idle, companion.download == nil, !companion.needsDownload {
                Text(about.isWorld ? "Talk about your world. What you say becomes its pages."
                                   : "Talk about this page. What you say goes into it.")
                    .role(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .readingColumn()
                    .padding(.bottom, Spacing.gap)
            }
        }
        // Sent from the field (`Box`): the conversation comes to its end, and the reply grows below.
        .onChange(of: navigator.sent) { scrollToEnd() }
        // Opened from the search at a message: scrolled to it, its mark gone after a moment.
        .task(id: Reveal(message: navigator.revealingMessage, conversation: companion.conversation.page,
                         loaded: companion.conversation.turns.contains { $0.id == navigator.revealingMessage })) {
            guard let message = navigator.revealingMessage,
                  companion.conversation.turns.contains(where: { $0.id == message }) else { return }
            try? await Task.sleep(for: .milliseconds(100))   // laid out first
            withAnimation(.smooth(duration: Motion.standard)) { position.scrollTo(id: message, anchor: .center) }
            try? await Task.sleep(for: .seconds(2))
            withAnimation(.smooth(duration: Motion.standard)) { navigator.revealingMessage = nil }
        }
        // The keyboard coming up for the field takes the room the conversation's end was in: the
        // end comes up with it, as in Messages (first render, 2026-11-28: the field rose over the
        // middle of the conversation). Not for a page's own keyboard.
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            if navigator.editing == nil, !navigator.focus { scrollToEnd() }
        }
        .task { companion.readModelVersion() }
        // Back in the app: a download that dropped picks up where it stopped; otherwise the
        // companion readies itself as on opening, and files what was still waiting to be.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            if companion.state == .downloadPaused { resume() } else { companion.returned() }
        }
    }

    /// Content that reads what changes as a reply is written (each word, the reading bar)
    /// in a view of its own, so only it redraws then, not the whole conversation.
    private struct Live<Content: View>: View {
        @ViewBuilder let content: () -> Content
        var body: some View { content() }
    }

    /// The companion's words: plain text across the reading column, as ChatGPT and Claude show replies, at
    /// reading size and not dimmed, so a long one reads comfortably: the reply role (docs/design.md,
    /// `ui.reply`, 17 on 24 lines), which it never had until the rebuild (it took the body text's
    /// 22), in ink, brighter with Increase Contrast as a page's words are.
    private func words(_ text: String) -> some View {
        MarkdownText(linkingNames(Self.markdown(text)))
            .role(.reply)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// What it looked up in the real world for a reply, under it: the words that left the
    /// phone, exactly, and the articles it read (iOS's own menu of links, opened in Safari).
    @ViewBuilder private func lookedUp(_ lookup: LookedUp) -> some View {
        let label = note(Text("Searched Wikipedia for \u{201C}\(lookup.query)\u{201D}"), systemImage: Symbols.lookUp)
        if lookup.sources.isEmpty {
            label
        } else {
            Menu {
                ForEach(lookup.sources, id: \.url) { source in Link(source.title, destination: source.url) }
            } label: { label.frame(minHeight: Sizing.minimumTarget).contentShape(.rect) }   // a touch target tall
        }
    }

    /// A note in the conversation (docs/design.md, Type: `ui.note`), under a reply or, for a
    /// file's name, over his message: the app's small text beside its symbol, which is faint,
    /// as symbols are. Both are set on the note itself, so it reads the same where it is a
    /// button's or a menu's label, which would otherwise take the controls' tint.
    private func note(_ words: Text, systemImage: String) -> some View {
        Label { words } icon: { Image(systemName: systemImage).foregroundStyle(.faint) }
            .role(.note)
    }

    /// A reply. Its latest, unanswered one can be tried again (hold it), and
    /// each try is kept: "‹ 2 of 3 ›" under it goes between them. The
    /// one showing when the author answers is the one the conversation goes on
    /// from; after that it stays (Kevin, 2026-11-24).
    private func reply(_ turn: Conversation.Turn) -> some View {
        let waiting = turn.id == companion.conversation.waiting?.id && companion.state == .idle
        let versions = waiting ? turn.versions ?? [] : []
        let at = versions.firstIndex(of: turn.question) ?? 0
        func show(_ i: Int) {
            guard versions.indices.contains(i) else { return }
            withAnimation(.smooth(duration: 0.25)) { companion.choose(versions[i], in: turn.id) }
        }
        return VStack(alignment: .leading, spacing: 4) {
            words(turn.question)
                .id(turn.question)
                .transition(.opacity)
                .contextMenu {
                    copy(turn.question)
                    if waiting {
                        Button("Try Again", systemImage: Symbols.tryAgain, action: retry)
                    }
                    if versions.count > 1 {
                        Button("Delete This Version\u{2026}", systemImage: Symbols.delete, role: .destructive) {
                            deletingVersion = turn.question
                        }
                    }
                }
                // Asked first, out of the reply, as every delete is (Kevin, 2026-12-03: "I always
                // prefer a confirm").
                .confirmationDialog("Delete This Version?",
                                    isPresented: Binding { deletingVersion == turn.question } set: { if !$0 { deletingVersion = nil } },
                                    titleVisibility: .visible) {
                    Button("Delete", role: .destructive) { companion.delete(turn.question, in: turn.id) }
                } message: {
                    Text("The other versions of this reply stay.")
                }
            // What it looked up for this reply, under it, and the instructions it added (opening them).
            ForEach(Array((turn.lookups?[turn.question] ?? []).enumerated()), id: \.offset) { _, lookup in
                lookedUp(lookup)
            }
            ForEach(Array((turn.instructions?[turn.question] ?? []).enumerated()), id: \.offset) { _, instruction in
                Button { navigator.showing = .instructions } label: {
                    note(Text("Added to Instructions: \u{201C}\(instruction)\u{201D}"), systemImage: Symbols.addedInstruction)
                        .frame(minHeight: Sizing.minimumTarget)   // a touch target tall
                        .contentShape(.rect)
                }
                .accessibilityHint("Opens your instructions for the companion")
            }
            if versions.count > 1 {
                HStack(spacing: 0) {
                    versionButton("Previous Version", "chevron.left") { show(at - 1) }
                        .disabled(at == 0)
                    Text("\(at + 1) of \(versions.count)")
                        .monospacedDigit()
                    versionButton("Next Version", "chevron.right") { show(at + 1) }
                        .disabled(at == versions.count - 1)
                }
                .role(.note)
                // The first arrow's glyph on the column's edge, where the reply's words begin:
                // its touch area is a target wide, and stood the glyph a third of that in. No
                // further out than the margin has room for, however large the text.
                .padding(.leading, -min(arrowSize / 3, Spacing.margin - Spacing.tight))
                // One adjustable element for VoiceOver: swipe up or down to change version.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Version")
                .accessibilityValue("\(at + 1) of \(versions.count)")
                .accessibilityAdjustableAction { show($0 == .increment ? at + 1 : at - 1) }
            }
        }
    }

    /// The models write Markdown, all of it: lists, headings, quotes and code as well as bold,
    /// italics and links, laid out by `MarkdownText` (read inline only, a list showed its "*   "
    /// and a rule its "***": Kevin, 2026-12-03, "the formatting is wrongly rendered").
    /// Half-written Markdown while a reply streams shows as typed until it closes.
    static func markdown(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .full)))
            ?? AttributedString(text)
    }

    /// `text` with the names of his pages in it linked, each the first time, as a page he reads
    /// links them (`WikiEntry.pieces`); tapped, the page opens beside the conversation (Kevin,
    /// 2026-11-30: "why aren't all mentions of valid pages clickable?"). A link already there
    /// stays.
    private func linkingNames(_ text: AttributedString) -> AttributedString {
        var linked = text
        var at = linked.startIndex
        let except: UUID = if case .page(let id) = about { id } else { UUID() }   // a page's own name, in its own conversation, goes nowhere
        for piece in WikiEntry.pieces(of: String(text.characters), linking: library.pagesAtRest, except: except) {
            let end = linked.characters.index(at, offsetBy: piece.text.count)
            if let page = piece.page, linked[at..<end].link == nil { linked[at..<end].link = RichText.url(page) }
            at = end
        }
        return linked.marking(found: navigator.findingText)   // what Find in Conversation looks for
    }

    /// Hold a message to copy it, as in Messages.
    private func copy(_ text: String) -> some View {
        Button("Copy", systemImage: Symbols.copy) { UIPasteboard.general.string = text }
    }

    /// The author's words, under the files they attached to it (Kevin, 2026-11-25: "pdf or text
    /// analysis"): in New York, their words, in a bubble one step lighter than the background, as
    /// every chat app shows the author's side (a large column with no bubble was tried on
    /// 2026-11-27; no successful chat app sets one without a shape).
    private func mine(_ text: String, attached: [Conversation.Attached]) -> some View {
        VStack(alignment: .trailing, spacing: 6) {
            ForEach(Array(attached.enumerated()), id: \.offset) { _, document in
                if let picture = document.picture {
                    PictureThumbnail(url: companion.pictures?.appendingPathComponent(picture))
                } else {
                    note(Text(document.name), systemImage: Symbols.document)
                }
            }
            if !text.isEmpty {
                Text(linkingNames(AttributedString(text)))
                    .font(.authored(.body))
                    .foregroundStyle(.ink)   // brighter with Increase Contrast, as a page's words are
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color(Ink.raised), in: .rect(cornerRadius: 20))
                    .contextMenu { copy(text) }
            }
        }
        // On the right, as every chat app has the author's side (Kevin, 2026-11-27, of them on
        // the left: "A little odd seeing the side of the text reversed").
        .padding(.leading, Self.authorInset)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    /// How far in from the left the author's messages start, leaving the left to the companion.
    private static let authorInset: CGFloat = 48

    /// An arrow beside "2 of 3", with the HIG's minimum touch size: faint, as the notes'
    /// other symbols are, beside the note's words.
    private func versionButton(_ title: LocalizedStringKey, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .labelStyle(.iconOnly)
                .foregroundStyle(.faint)
                .frame(minWidth: arrowSize, minHeight: arrowSize)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
    }

    /// Undo goes newest first: what a later message changed waits until that's undone (Kevin, 2026-11-24).
    private func undo(_ line: FilingLine, from turn: UUID) -> some View {
        let waits = companion.conversation.changedLater(line.action, in: turn, elsewhere: companion.others)
        return UndoButton { companion.undoFiling(line.action, from: turn, in: library) }
            .disabled(waits)
            .accessibilityLabel(Text("Undo: \(spoken(line))"))
            .accessibilityHint(waits ? Text("Something filed since changed this. Undo that first.") : Text(""))
    }

    /// What became of what he said, straight under it and before the reply (docs/design.md,
    /// Talk): what his words did (`filed`), or, while they're on their way to being read or
    /// the model is reading them, one quiet line saying so.
    @ViewBuilder private func filing(from turn: Conversation.Turn) -> some View {
        switch companion.filingStatus(of: turn.id) {
        case .filed: if let record = turn.filed { filed(record, from: turn.id) }
        case .waiting, .reading:
            Text("Adding to your pages\u{2026}")
                .role(.note)
                .shimmering()   // under way, as Claude's "Running"
                .frame(maxWidth: .infinity, alignment: .leading)
        case .none, .nothing: EmptyView()
        }
    }

    /// What his words did, a page at a time (`Landing`): the page's name, then each fact
    /// filled or corrected and each sentence placed there, in his words, each with its own
    /// Undo. The name opens the page: what was just added, where it now lives.
    private func filed(_ record: FilingRecord, from turn: UUID) -> some View {
        let lines = library.describe(record)
        // In the order his words reached them.
        let pages = lines.reduce(into: [String]()) { names, line in if !names.contains(line.page) { names.append(line.page) } }
        return VStack(alignment: .leading, spacing: Spacing.row) {
            ForEach(pages, id: \.self) { name in
                let here = lines.filter { $0.page == name }
                let made = here.first(where: \.isNew)
                let id = here.lazy.compactMap(\.action.page).first(where: library.order.contains)
                // The sentences this message put there: marked on the page, and where it opens.
                let placed = Set(here.compactMap { line -> UUID? in
                    if case .placed(let placement) = line.action { placement.id } else { nil }
                })
                Landing(name: Typeset.printed(name), note: made.map { ["New page", $0.type].compactMap { $0 }.joined(separator: " · ") },
                        open: id.map { id in { open(id, at: placed) } }) {
                    ForEach(here, id: \.self) { line in
                        // Each thing his words did has its own Undo, a touch target, beside it.
                        HStack(alignment: .center, spacing: Spacing.gap) {
                            landingLine(line, from: turn)
                            undo(line, from: turn)
                        }
                    }
                }
            }
        }
    }

    /// Opens `page` beside the conversation at the sentences a message put there, which are the
    /// ones marked on it from then on (`Library.fresh`); at its top where the message put none.
    private func open(_ page: UUID, at placed: Set<UUID>) {
        if !placed.isEmpty { library.fresh = placed }
        // In a page's own conversation the page is the one beside it already.
        if about.isWorld { navigator.show(page: page, atWords: !placed.isEmpty) }
    }

    /// One thing his words did there: a fact as its name and value, his sentence as it stands,
    /// the kind given, a new name; "changed since" when a later message changed it.
    private func landingLine(_ line: FilingLine, from turn: UUID) -> LandingLine {
        let changed = companion.conversation.changedLater(line.action, in: turn, elsewhere: companion.others)
        // His words as print sets them, as the page they are on shows them (a straight
        // apostrophe here beside a curly one there read as two names; review, 2026-11-28).
        var shown = LandingLine(label: line.label, words: line.words.map(Typeset.printed), was: line.was.map(Typeset.printed))
        if case .renamed(_, let was, _) = line.action {
            shown = LandingLine(label: "Renamed, was", words: was.isEmpty ? WriterCore.Document.untitled : Typeset.printed(was))
        } else if line.isNew {
            shown = LandingLine(label: "Made from what you said")
        }
        if changed { shown.remark = "· changed since" }
        return shown
    }

    /// A filed line in words, for VoiceOver's Undo: "Old Tamsin · Age: 71".
    private func spoken(_ line: FilingLine) -> Text {
        Text([line.page, line.isNew ? "New page" : line.detail].compactMap { $0 }.joined(separator: " · "))
    }

    /// No conversation yet: what the companion is doing, centred like iOS's own
    /// waiting and empty states (the download's too).
    @ViewBuilder private var empty: some View {
        switch companion.state {
        case .idle:
            EmptyView()   // the one line over the field instead (`body`)
        case .downloadPaused:
            ContentUnavailableView {
                Label("Download Paused", systemImage: Symbols.download)
            } description: {
                Text("The connection dropped. It picks up where it left off.")
            } actions: { resumeDownload }
        case .failed:
            ContentUnavailableView {
                Label("The Companion Couldn’t Reply", systemImage: Symbols.replyFailed)
            } actions: { tryAgain }
        case .unavailable(let reason):
            ContentUnavailableView {
                Label("Companion Unavailable", systemImage: Symbols.talk)
            } description: {
                Text(reason)
            }
        case .thinking:
            if partialReply == nil, partialReasoning == nil {   // then its thoughts and words appear in the conversation
                ContentUnavailableView {
                    Label {
                        Text("Thinking").shimmering()
                    } icon: {
                        Image(systemName: Symbols.working).symbolEffect(.variableColor.iterative, options: .repeating)
                    }
                } actions: {
                    if let fraction = companion.reading { reading(fraction) }
                }
            }
        }
    }

    /// Once there's a conversation, what the companion is doing shows at its end.
    @ViewBuilder private var status: some View {
        switch companion.state {
        case _ where nothingSaid
            && (companion.state != .thinking || (partialReply == nil && partialReasoning == nil)):
            EmptyView()   // centred instead (`empty`)
        case .thinking:
            if let thought = partialReasoning { reasoning(thought, done: partialReply != nil) }
            if let writing = partialReply {
                // As it's written, with a pulsing dot while it isn't done yet (as the AI apps
                // show it). No fade per word: it faded the whole reply each time.
                VStack(alignment: .leading, spacing: 8) {
                    words(writing)
                    if companion.reading == nil {
                        Image(systemName: Symbols.writing)
                            .font(.footnote)
                            .foregroundStyle(.faint)
                            .symbolEffect(.pulse, options: .repeating)
                            .accessibilityLabel("Writing")
                    }
                }
            }
            if let fraction = companion.reading {
                reading(fraction)
            } else if partialReply == nil, partialReasoning == nil, companion.download == nil {
                thinking
            }
        case .unavailable(let reason):
            Text(reason).role(.body)
        case .failed:
            Text("The companion couldn’t reply.").role(.body)
            tryAgain
        case .downloadPaused:
            Text("The download’s connection dropped.").role(.body)
            resumeDownload
        case .idle:
            EmptyView()
        }
    }

    /// Its reasoning so far, while it thinks before replying.
    private var partialReasoning: String? {
        guard let reasoning = companion.reasoning, !reasoning.isEmpty else { return nil }
        return reasoning
    }

    /// What it thought before a reply: collapsed, like the AI apps' "Thinking", in iOS's own
    /// disclosure group; open it to read the reasoning.
    private func reasoning(_ text: String, done: Bool) -> some View {
        DisclosureGroup {
            Text(text)
                .role(.note)
                .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            note(Text(done ? "Thought" : "Thinking…"), systemImage: Symbols.thought)
                .symbolEffect(.pulse, options: .repeating, isActive: !done)
                .shimmering(!done)
        }
    }

    /// The reply so far, once it has any words.
    private var partialReply: String? {
        guard let writing = companion.writing, !writing.isEmpty else { return nil }
        return writing
    }

    /// While the model reads its prompt before writing (seconds, more on a long one): how
    /// far it has got, so it doesn't look stuck (Kevin, 2026-11-24). Having already written
    /// some, it's going on from there after the author left the app.
    private func reading(_ fraction: Double) -> some View {
        let label: LocalizedStringKey = if partialReply != nil || partialReasoning != nil {
            "Picking up where it left off…"
        } else {
            "Reading your world…"
        }
        return ProgressView(value: fraction) {
            Text(label).role(.note)
        }
        .frame(minWidth: 0, idealWidth: 240, maxWidth: 240, alignment: .leading)
    }

    private var thinking: some View {
        Image(systemName: Symbols.working)
            .font(.footnote)
            .foregroundStyle(.faint)
            .symbolEffect(.variableColor.iterative, options: .repeating)
            .accessibilityLabel("Thinking")
    }

    /// Before the model is on the phone: what it is, how big, and the choice to
    /// download it, never started unasked (it's gigabytes).
    private var downloadOffer: some View {
        ContentUnavailableView {
            Label("Download the Companion", systemImage: Symbols.download)
        } description: {
            // With why it couldn't go ahead last time, if it couldn't (too little free space).
            Text("The companion runs on your phone, so nothing you write leaves it. It needs a one-time download"
                 + (companion.downloadSize.map { " of \(Self.fileSize($0))" } ?? "") + "."
                 + (companion.downloadNote.map { "\n\n" + $0 } ?? ""))
                .role(.body)
        } actions: {
            // Its word in the screen's background colour, set when every control was white and a
            // prominent button's white shape had a white word on it (review of the first render,
            // 2026-11-28).
            Button { companion.startDownload(page: subject, in: library) } label: {
                Text("Download").foregroundStyle(.surface)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)   // a touch target tall
        }
    }

    /// A file's size as iOS words it ("3.11 GB"), its number held to its unit by a no-break
    /// space, so a line never ends between the two ("3.11", and "GB." alone under it; review,
    /// 2026-11-28).
    private static func fileSize(_ bytes: Int64) -> String {
        bytes.formatted(.byteCount(style: .file)).replacingOccurrences(of: " ", with: "\u{00A0}")
    }

    /// The model's one-time download, centred like any of iOS's waiting states.
    private func downloading(_ download: Download) -> some View {
        ContentUnavailableView {
            Label("Downloading the Companion", systemImage: Symbols.download)
        } description: {
            Text("A one-time download. It keeps going if you leave the app.")
        } actions: {
            // iOS's own bar, with Foundation's sizes and time left as its value.
            ProgressView(value: Double(download.done), total: Double(max(download.total, 1))) {
                EmptyView()
            } currentValueLabel: {
                Text(download.detail).monospacedDigit()
            }
            .frame(minWidth: 0, idealWidth: 280, maxWidth: 280)
        }
    }

    private var tryAgain: some View {
        Button("Try Again", systemImage: Symbols.tryAgain, action: retry)
            .buttonStyle(.bordered)
            .controlSize(.large)   // a touch target tall
    }

    private var resumeDownload: some View {
        Button("Resume Download", systemImage: Symbols.tryAgain, action: resume)
            .buttonStyle(.bordered)
    }

    private func retry() { companion.retry(page: subject, in: library) }
    private func resume() { companion.startDownload(page: subject, in: library) }

    /// What a jump to a message waits on: the message, and its conversation opened with it in.
    private struct Reveal: Equatable {
        var message: UUID?
        var conversation: UUID
        var loaded: Bool
    }

    private func scrollToEnd() {
        withAnimation { position.scrollTo(edge: .bottom) }
    }
}
