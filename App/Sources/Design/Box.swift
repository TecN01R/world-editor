import PhotosUI
import SwiftUI
import UIKit
import DesignTokens
import WriterCore

/// The box (docs/design.md, The box): the one row at the foot of the display, the same on
/// every leaf. It is how he talks, how he finds, and how he goes anywhere (Kevin, 2026-11-24:
/// "companion always at the bottom"; "I like search at the very bottom at all times"): **+**,
/// the field, and one last button that sends once there's something to send and otherwise, where
/// one leaf shows, turns to the other. As he types, the pages whose names begin with it stand
/// over the field.
struct Box: View {
    @Environment(Library.self) private var library
    @Environment(Companion.self) private var companion
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var textSize
    /// One leaf shows at a time, so the last button turns to the other.
    let oneLeaf: Bool

    @State private var message = ""
    /// Files chosen to go with the next message (`AttachedFile`), and why one couldn't be read.
    @State private var attached: [Conversation.Attached] = []
    @State private var attaching = false
    @State private var scanning = false
    /// Pictures for it to see (Kevin, 2026-11-26): from Photos, or the camera; and, until it
    /// can see them, the offer of what it needs.
    @State private var choosingPhotos = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var takingPhoto = false
    @State private var offeringEyes = false
    /// Files being read (a picture of a page takes a moment), by name.
    @State private var beingRead: [String] = []
    @State private var unreadable: String?
    /// One height for the whole row: the HIG's minimum touch size, growing with Dynamic Type.
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = Sizing.minimumTarget

    var body: some View {
        // Always there, on every leaf: while the model isn't on the phone yet it still finds
        // his pages and turns the leaf, and Send waits for the download the conversation shows.
        VStack(alignment: .leading, spacing: Spacing.gap) {
            found
            waitingFiles
            GlassEffectContainer {
                HStack(alignment: .bottom, spacing: Spacing.gap) {
                    plus
                    field
                    last
                }
                .animation(.smooth(duration: Motion.quick), value: hasSomething)   // Send grows in, rather than popping
            }
        }
        .alert("Couldn\u{2019}t Attach the File", isPresented: Binding { unreadable != nil } set: { if !$0 { unreadable = nil } }) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(unreadable ?? "")
        }
        .readingColumn()   // under the leaf's column
        .padding(.vertical, Spacing.inset)
    }

    /// The model is on the phone.
    private var ready: Bool { companion.download == nil && companion.state != .downloadPaused && !companion.needsDownload }

    /// How big the two round buttons are: the row's height, but no more than a quarter over a
    /// touch target. At the accessibility text sizes they stop there, as a bar's buttons do
    /// (the field's own text goes on growing), so the field keeps its room: at 80 pt each they
    /// left it "Say or a…" (review of the first render, 2026-11-28).
    private var round: CGFloat { min(height, Sizing.largestBarButton) }

    /// What the conversation is about: the world as a whole (a stand-in page, `Library.worldSubject`).
    private var subject: WriterCore.Document? { router.conversation.map(library.worldSubject) }

    // MARK: The field

    /// What he types is his (New York); the placeholder, the app's only instruction, is the app's.
    private var field: some View {
        // (At the accessibility sizes the instruction is the three words that fit the field.)
        TextField("Message", text: $message,
                  prompt: Text(textSize.isAccessibilitySize ? "Say anything" : "Say or ask anything").font(Font(Role.body.font)),
                  axis: .vertical)
            .font(Font(Role.writing.font))
            .foregroundStyle(.ink)
            .lineLimit(1...6)
            .padding(.horizontal, Spacing.inset)
            .padding(.vertical, Spacing.gap)
            .frame(minHeight: height)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: height / 2))
            .accessibilityLabel("Message")   // the placeholder alone gives VoiceOver no name for it
    }

    /// The last button: Send once there's something to send, as ChatGPT and Messages have it;
    /// otherwise, where one leaf shows, the other leaf. With something to send it is Send and
    /// stays Send, plain while a reply is still being written, so what the button does never
    /// changes under his thumb. Where both leaves show there is no leaf to turn to: it is Send
    /// throughout, plain until there's something to send, so the field keeps one width.
    @ViewBuilder private var last: some View {
        if hasSomething || !oneLeaf {
            // White with a dark arrow once it can send, as ChatGPT's Send; until then plain
            // glass with a faint arrow, as the other round button is. (Dimming the white one
            // didn't show: the glass was as bright at 40%; second render, 2026-11-28.)
            Button(action: send) {
                Image(systemName: "arrow.up")
                    .fontWeight(.semibold)
                    .foregroundStyle(canSend ? AnyShapeStyle(.surface) : AnyShapeStyle(.faint))
                    .frame(width: round, height: round)
            }
            .glassEffect(canSend ? .regular.tint(.emphasis).interactive() : .regular, in: .circle)
            .accessibilityLabel("Send")
            .accessibilityShowsLargeContentViewer { Label("Send", systemImage: "arrow.up") }
            .disabled(!canSend)
            .transition(.scale.combined(with: .opacity))
        } else {
            let toWorld = router.place.tab == .talk
            Button { router.turn(to: toWorld ? .world : .talk) } label: {
                Label(toWorld ? "World" : "Talk", systemImage: toWorld ? "book" : "bubble.left")
                    .labelStyle(.iconOnly)
                    .frame(width: round, height: round)
                    .contentShape(.circle)
            }
            .glassEffect(.regular.interactive(), in: .circle)
            .tint(.primary)
            .accessibilityHint(toWorld ? "Shows your world" : "Shows the conversation")
            .accessibilityShowsLargeContentViewer { Label(toWorld ? "World" : "Talk", systemImage: toWorld ? "book" : "bubble.left") }
        }
    }

    /// Its reply is waiting for an answer, or nothing has been said yet (the author may begin).
    private var canWrite: Bool {
        companion.conversation.waiting != nil || companion.conversation.turns.isEmpty
    }

    /// There's something to send: words, or a file.
    private var hasSomething: Bool {
        !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attached.isEmpty
    }

    private var canSend: Bool { ready && canWrite && subject != nil && hasSomething }

    /// Sends what he said; where one leaf shows, Talk comes in front, where it and what comes
    /// of it show.
    private func send() {
        guard canSend, let subject else { return }
        companion.answer(message, attached: attached, page: subject, in: library)
        message = ""
        attached = []
        router.turn(to: .talk)
        router.sent += 1
    }

    // MARK: Finding

    /// The pages whose names begin with what he's typing, or with its last word (`Finding`):
    /// a name tapped turns World to that page.
    @ViewBuilder private var found: some View {
        let pages = Finding.pages(for: message, in: library.pages)
        if !pages.isEmpty {
            // As many as fit across the box, best first: the row never runs past its end.
            ViewThatFits(in: .horizontal) {
                ForEach((1...pages.count).reversed(), id: \.self) { count in
                    HStack(spacing: Spacing.gap) {
                        ForEach(pages.prefix(count)) { page in name(of: page) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .transition(.opacity)
        }
    }

    /// A page the box found, by its name: tapped, World turns to it. A long name is cut short,
    /// so one name always fits.
    private func name(of page: WriterCore.Document) -> some View {
        Button {
            if Finding.isOnlySearch(message, for: page) { message = "" }
            router.show(page: page.id)
        } label: {
            Text(page.displayName)
                .role(.chip)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, Spacing.row)
                .frame(minHeight: height)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityHint("Opens this page")
    }

    // MARK: The + menu

    /// Something for it to see or read (pictures from Photos or the camera, pages scanned with
    /// iOS's own scanner, a file from iOS's picker); then everything about the conversation that
    /// isn't the conversation itself. What it's running heads that part, as a menu's own title.
    private var plus: some View {
        Menu {
            if companion.picturesDownloadSize != nil {
                Button("Photo Library", systemImage: "photo.on.rectangle") { pickPictures($choosingPhotos) }
                if CameraPicker.isAvailable {
                    Button("Take Photo", systemImage: "camera") { pickPictures($takingPhoto) }
                }
            }
            if DocumentScanner.isSupported {
                Button("Scan Documents", systemImage: "doc.viewfinder") { scanning = true }
            }
            Button("Choose File", systemImage: "folder") { attaching = true }
            Section([Companion.modelName, companion.modelVersion, Self.appVersion].compactMap { $0 }.joined(separator: " · ")) {
                Toggle(isOn: Binding { companion.looksUp } set: { companion.looksUp = $0 }) {
                    Label("Look Things Up", systemImage: "globe")
                    Text("On Wikipedia, for questions about the real world")
                }
                Button("Changes", systemImage: "clock.arrow.circlepath") { router.showing = .changes }
                    .disabled(!companion.conversation.turns.contains { !($0.filed?.isEmpty ?? true) })
                Button("Instructions…", systemImage: "text.document") { router.showing = .instructions }
                ShareLink("Share Conversation", item: transcript)
                    .disabled(companion.conversation.turns.isEmpty)
            }
        } label: {
            Label("Attach and Options", systemImage: "plus")
                .labelStyle(.iconOnly)
                .frame(width: round, height: round)
                .contentShape(.circle)
        }
        .glassEffect(.regular.interactive(), in: .circle)
        .tint(.primary)
        .accessibilityHint("Attach a picture or a file, and the conversation’s options")
        .fileImporter(isPresented: $attaching, allowedContentTypes: AttachedFile.types,
                      allowsMultipleSelection: true, onCompletion: attach)
        .fullScreenCover(isPresented: $scanning) {
            DocumentScanner { pages in
                scanning = false
                attachScan(pages)
            }
            .ignoresSafeArea()
        }
        .photosPicker(isPresented: $choosingPhotos, selection: $photos, maxSelectionCount: 5, matching: .images)
        .onChange(of: photos) { attachPhotos(photos) }
        .fullScreenCover(isPresented: $takingPhoto) {
            CameraPicker { image in
                takingPhoto = false
                if let image { read("Photo") { try keep(image, named: "Photo") } }
            }
            .ignoresSafeArea()
        }
        .alert("See Pictures?", isPresented: $offeringEyes) {
            Button("Download") { companion.downloadPictures() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("To see pictures, the companion needs a one-time download of "
                 + "\((companion.picturesDownloadSize ?? 0).formatted(.byteCount(style: .file))), over Wi\u{2011}Fi. "
                 + "Its model was trained on words, so how well it sees is for you to judge.")
        }
    }

    /// "World Editor 0.1.0 (1)".
    private static let appVersion: String? = {
        guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else { return nil }
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        return "World Editor \(version)" + (build.map { " (\($0))" } ?? "")
    }()

    /// The conversation as plain text, to paste anywhere: who said what, and which model replied.
    private var transcript: String {
        let header = "World Editor companion on “\(library.world.name)” (\(Companion.modelName))"
        let turns = companion.conversation.turns.flatMap { turn -> [String] in
            let files = (turn.attached ?? []).map { "[Attached: \($0.name)] " }.joined()
            return (turn.question.isEmpty ? [] : ["Companion: \(turn.question)"]) + (turn.answer.map { ["Me: " + files + $0] } ?? [])
        }
        return ([header] + turns).joined(separator: "\n\n")
    }

    // MARK: What goes with the next message

    /// The files waiting to go with the next message, each with a way to take it off.
    @ViewBuilder private var waitingFiles: some View {
        if let download = companion.picturesDownload {
            // What it needs to see pictures, coming beside the conversation.
            VStack(alignment: .leading, spacing: Spacing.tight) {
                Text("Downloading what the companion needs to see pictures")
                ProgressView(value: Double(download.done), total: Double(max(download.total, 1)))
                Text(download.detail).monospacedDigit()
            }
            .role(.note)
        } else if let note = companion.picturesNote {
            Text(note).role(.note)
        }
        if !attached.isEmpty || !beingRead.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: Spacing.gap) {
                    ForEach(Array(beingRead.enumerated()), id: \.offset) { _, name in
                        waiting {
                            ProgressView().controlSize(.mini)
                            Text("Reading \u{201C}\(name)\u{201D}\u{2026}").lineLimit(1)
                        }
                    }
                    ForEach(Array(attached.enumerated()), id: \.offset) { i, document in
                        waiting {
                            if let picture = document.picture {
                                PictureThumbnail(url: companion.pictures?.appendingPathComponent(picture), height: 28)
                            } else {
                                Label(document.name, systemImage: "doc.text").lineLimit(1)
                            }
                            Button("Remove \(document.name)", systemImage: "xmark.circle.fill") { remove(at: i) }
                                .labelStyle(.iconOnly)
                                .foregroundStyle(.faint)
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    /// One waiting file's capsule.
    private func waiting<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: Spacing.tight, content: content)
            .role(.note)
            .padding(.horizontal, Spacing.row)
            .padding(.vertical, Spacing.gap)
            .background(.raised, in: .capsule)
    }

    /// Takes a waiting file off; a picture's own file goes too, as nothing else has it.
    private func remove(at i: Int) {
        if let picture = attached[i].picture, let folder = companion.pictures {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(picture))
        }
        attached.remove(at: i)
    }

    /// Photos or the camera, once it can see pictures; until then, the offer of what it needs.
    private func pickPictures(_ show: Binding<Bool>) {
        if companion.seesPictures { show.wrappedValue = true } else { offeringEyes = true }
    }

    /// Pictures chosen in Photos, kept to go with the next message.
    private func attachPhotos(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        photos = []
        for item in items {
            read("Photo") {
                guard let data = try await item.loadTransferable(type: Data.self), let image = UIImage(data: data)
                else { throw AttachedFile.Unreadable(name: "Photo") }
                return try keep(image, named: "Photo")
            }
        }
    }

    /// `image` kept as a picture to go with the next message.
    private func keep(_ image: UIImage, named name: String) throws -> Conversation.Attached {
        guard let jpeg = AttachedPicture.jpeg(image), let picture = companion.keepPicture(jpeg, named: name)
        else { throw AttachedFile.Unreadable(name: name) }
        return picture
    }

    /// The files the picker returned, read into text; one that can't be read is said why.
    private func attach(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result else { return }
        for url in urls {
            read(url.lastPathComponent) { try await AttachedFile.read(url) }
        }
    }

    /// Pages from the scanner, read into text as one file.
    private func attachScan(_ pages: [CGImage]) {
        guard !pages.isEmpty else { return }
        let name = "Scanned Document"
        read(name) { try await AttachedFile.scanned(pages, name: name) }
    }

    /// Reads `name` with `load`, shown as being read meanwhile; then it waits to go, or is said why it can't.
    private func read(_ name: String, _ load: @escaping () async throws -> Conversation.Attached) {
        beingRead.append(name)
        Task {
            defer { if let i = beingRead.firstIndex(of: name) { beingRead.remove(at: i) } }
            do { attached.append(try await load()) } catch {
                unreadable = (error as? LocalizedError)?.errorDescription ?? "\u{201C}\(name)\u{201D} couldn\u{2019}t be read."
            }
        }
    }
}
