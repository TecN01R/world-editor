import PhotosUI
import SwiftUI
import UIKit
import DesignTokens
import WriterCore

/// The field at the foot of a conversation (docs/design.md, The field): **+** (something for
/// it to see or read), the field, and Send.
struct Box: View {
    /// Which conversation it sends to.
    let about: Talk
    @Environment(Library.self) private var library
    @Environment(Companion.self) private var companion
    @Environment(Navigator.self) private var navigator
    @Environment(\.dynamicTypeSize) private var textSize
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
    /// How wide + and Send are, and how tall the field's one line: a touch target less the
    /// capsule's rim, so the whole capsule is a touch target tall, iOS's height for a bar like
    /// it (Kevin, 2026-11-30: "Any stock way to shorten this input height?"); each circle still
    /// takes taps a touch target across. It grows with the text size only as far as a bar's
    /// buttons do, so the field keeps its room at the largest sizes (render, 2026-11-30).
    @ScaledMetric(relativeTo: .body) private var scaled: CGFloat = Sizing.minimumTarget - 2 * Spacing.tight
    private var height: CGFloat { min(scaled, Sizing.largestBarButton - 2 * Spacing.tight) }

    var body: some View {
        // As Claude's is (Kevin's picture of it, 2026-11-30: "they all just look better"): one
        // glass capsule, + a grey circle at its start, what he's typing, Send a filled circle at
        // its end, dimmed until there's something to send. More lines grow it to a rounded box.
        // While the model isn't on the phone yet he can type, and Send waits for the download.
        VStack(alignment: .leading, spacing: Spacing.gap) {
            waitingFiles
            HStack(alignment: .bottom, spacing: Spacing.gap) {
                plus
                field
                last
            }
            .padding(Spacing.tight)
            // The glass behind the row, not around it: around it, + opening its menu took the
            // whole capsule into the menu, as iOS grows a menu out of its button's glass, and the
            // field vanished (Kevin, 2026-11-30: "Is it normal that the input should disappear
            // upon hitting +?").
            .background {
                Color.clear.glassEffect(.regular, in: .rect(cornerRadius: height / 2 + Spacing.tight, style: .continuous))
            }
            .animation(.smooth(duration: Motion.quick), value: canSend)
        }
        .alert("Couldn\u{2019}t Attach the File", isPresented: Binding { unreadable != nil } set: { if !$0 { unreadable = nil } }) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(unreadable ?? "")
        }
        .readingColumn()   // under the conversation's column
        // Room above it from the conversation; below, on the line of the bottom bar's buttons,
        // as Messages' field sits with its own (Kevin, 2026-12-01: "What's with all the space
        // below the input?").
        .padding(.top, Spacing.inset)
        .onBottomBarLine(height: height + 2 * Spacing.tight)
    }

    /// The model is on the phone.
    private var ready: Bool { companion.download == nil && companion.state != .downloadPaused && !companion.needsDownload }

    // MARK: The field

    /// What he types is his (New York), his pages' names turning blue as he types them
    /// (`MessageField`); the placeholder, the app's only instruction, is the app's.
    private var field: some View {
        // (At the accessibility sizes the instruction is the three words that fit the field.)
        MessageField(text: $message,
                     placeholder: textSize.isAccessibilitySize ? "Say anything" : "Say or ask anything",
                     pages: library.pagesAtRest,
                     except: pageItself)
            .frame(minHeight: height)
    }

    /// The page whose own conversation this is, whose name isn't looked for; in a world
    /// conversation, none (every page's name is found).
    private var pageItself: UUID { if case .page(let id) = about { id } else { Self.noPage } }
    private static let noPage = UUID()

    /// Send, at the field's end: a circle in the accent once there's something to send, dimmed
    /// until then.
    private var last: some View {
        Button(action: send) {
            Image(systemName: Symbols.send)
                .fontWeight(.semibold)
                .foregroundStyle(canSend ? AnyShapeStyle(.white) : AnyShapeStyle(.faint))
                .frame(width: height, height: height)
                .background(canSend ? AnyShapeStyle(.tint) : AnyShapeStyle(.fill.secondary), in: .circle)
                .contentShape(Circle().inset(by: -Spacing.tight))   // a touch target across
        }
        .buttonStyle(.plain)
        .disabled(!canSend)
        .accessibilityLabel("Send")
    }

    /// Its reply is waiting for an answer, or nothing has been said yet (the author may begin).
    private var canWrite: Bool {
        companion.conversation.waiting != nil || companion.conversation.turns.isEmpty
    }

    /// There's something to send: words, or a file.
    private var hasSomething: Bool {
        !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attached.isEmpty
    }

    private var canSend: Bool { ready && canWrite && hasSomething }

    /// Sends what he said, and brings the conversation to its end (`Navigator.sent`).
    private func send() {
        guard canSend else { return }
        let words = NameLinking.capitalised(message, pages: library.pagesAtRest, except: pageItself)   // its names as the pages write them
        companion.answer(words, attached: attached, page: about.subject(in: library), in: library)
        message = ""
        attached = []
        navigator.sent += 1
    }

    // MARK: The + menu

    /// Something for it to see or read: pictures from Photos or the camera, pages scanned with
    /// iOS's own scanner, a file from iOS's picker.
    private var plus: some View {
        Menu {
            if companion.picturesDownloadSize != nil {
                Button("Photo Library", systemImage: Symbols.photoLibrary) { pickPictures($choosingPhotos) }
                if CameraPicker.isAvailable {
                    Button("Take Photo", systemImage: Symbols.takePhoto) { pickPictures($takingPhoto) }
                }
            }
            if DocumentScanner.isSupported {
                Button("Scan Documents", systemImage: Symbols.scan) { scanning = true }
            }
            Button("Choose File", systemImage: Symbols.chooseFile) { attaching = true }
        } label: {
            Label("Attach", systemImage: Symbols.add)
                .labelStyle(.iconOnly)
                .foregroundStyle(.ink)
                .frame(width: height, height: height)
                .background(.fill.secondary, in: .circle)   // a grey circle in the field's glass
                .contentShape(Circle().inset(by: -Spacing.tight))   // a touch target across
        }
        .accessibilityHint("A picture or a file, for the companion to see or read")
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
        // iOS's action sheet: a choice about something he chose to do, not news he didn't expect
        // (Kevin, 2026-12-02: "Ok please do the preferred design everywhere").
        .confirmationDialog("See Pictures?", isPresented: $offeringEyes, titleVisibility: .visible) {
            Button("Download") { companion.downloadPictures() }
        } message: {
            Text("To see pictures, the companion needs a one-time download of "
                 + "\((companion.picturesDownloadSize ?? 0).formatted(.byteCount(style: .file))), over Wi\u{2011}Fi. "
                 + "Its model was trained on words, so how well it sees is for you to judge.")
        }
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
        let inView = companion.inView.flatMap { library.page($0)?.document }
        if inView != nil || !attached.isEmpty || !beingRead.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: Spacing.gap) {
                    if let inView { withMessage(inView) }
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
                                Label(document.name, systemImage: Symbols.document).lineLimit(1)
                            }
                            Button("Remove \(document.name)", systemImage: Symbols.removeAttached) { remove(at: i) }
                                .labelStyle(.iconOnly)
                                .foregroundStyle(.faint)
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    /// The page in view, which goes with what he says (`Companion.withMessage`), shown as the
    /// files going with it are, as VS Code shows the file a question is about: its name, and an
    /// eye. Tapped, it's left out of what he says next, the eye struck through, until another
    /// page is in view (Kevin, 2026-11-29: "Like you know in VS Code it shows the context you
    /// could do that for the page you're on").
    private func withMessage(_ page: WriterCore.Document) -> some View {
        let leftOut = companion.leavesOutInView
        return Button { companion.leavesOutInView.toggle() } label: {
            Label {
                Text(Typeset.printed(page.displayName))
                    .role(.chip)
                    .strikethrough(leftOut, color: .ink2)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: Self.longestChip, alignment: .leading)   // a long title cut short
            } icon: {
                Image(systemName: leftOut ? Symbols.leftOut : Symbols.withMessage)
            }
        }
        .buttonStyle(.glass)   // iOS's own, as the field is glass
        .accessibilityLabel("Goes with your message: \(page.displayName)")
        .accessibilityValue(leftOut ? "Left out" : "Included")
        .accessibilityHint(leftOut ? "Sends it with your next message" : "Leaves it out of your next message")
    }

    /// How wide the page's name over the field may run before it's cut short: the folded
    /// column's width less the eye and the capsule's ends.
    private static let longestChip: CGFloat = 260

    /// One waiting file's capsule.
    private func waiting<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: Spacing.tight, content: content)
            .role(.note)
            .padding(.horizontal, Spacing.row)
            .padding(.vertical, Spacing.gap)
            .glassEffect(.regular, in: .capsule)   // glass, as the field is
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
