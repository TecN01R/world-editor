#if DEBUG
import SwiftUI
import UIKit

/// Test screens for the iPhone Duo: each asks iOS one question about how it lays out tabs, the
/// side column's buttons, a pane beside the content, titles, a sheet or search there, before
/// install 2's screens are built on the answers (docs/design.md, Places and movement).
///
/// `-probe <name>` at launch, in a debug build in the simulator only. CI renders them like
/// scenes when a commit names them (ci/scenes.txt, tier `probe`), and each writes what it
/// measured to `scene-metrics.json` beside its picture (`ProbeReport`). They show nothing of
/// the app's or the author's, and go once their answers are in the specification.
enum Probe: String, Sendable {
    /// Two tabs, each with a stack and a pushed screen whose bar has Back, a pinned button,
    /// another button and the overflow menu.
    case tabs
    /// The same with the keyboard up, the screen asking for its buttons before the tabs.
    case tabsTyping = "tabs-typing"
    /// The same with the keyboard up and nothing asked.
    case tabsTypingAutomatic = "tabs-typing-automatic"
    /// The pushed screen asked to have no title at all (inline, and removed from the bar): what
    /// is left of the band the title sat in.
    case tabsNoTitle = "tabs-notitle"
    /// Typing with only Back, the pinned button and the overflow menu in the bar, and no title.
    case tabsTypingThree = "tabs-typing-three"
    /// A conversation with a page beside it (`ArrangementView`, split across).
    case pane
    /// The page arriving beside the conversation while it is being typed in.
    case paneTyping = "pane-typing"
    /// The same, the conversation given the whole width until the page arrives (its share of
    /// the split set to all of it).
    case paneTypingRatio = "pane-typing-ratio"
    /// The same, the split itself only there once the page arrives.
    case paneTypingConditional = "pane-typing-conditional"
    /// The page beside the conversation, the two meeting at the fold.
    case paneFoldLine = "pane-fold-line"
    /// What iOS gives a screen in each pose: size classes, safe areas, margins.
    case insets
    /// A list's title in a tab, large or inline, beside a pinned button: seen in the picture.
    case titlesLarge = "titles-large"
    case titlesInline = "titles-inline"
    /// Launched on a pushed screen, then Back: whether the list under it moves as it appears.
    case firstPop = "first-pop"
    /// The bars hidden while typing, as Focus mode would: whether the writing moves.
    case focus
    /// The same on a screen with no title.
    case focusNoTitle = "focus-notitle"
    /// A sheet at its medium height over a tab, with Edit and Close in its bar.
    case sheet
    /// Search in the list's own bar, or as a tab of its own.
    case search
    case searchTab = "search-tab"
    /// Both stacks two deep and the keyboard up, for CI to fold and unfold under.
    case fold

    /// The probe this launch shows, read once; nil on every launch but a probe's in a debug
    /// build in the simulator.
    static let current: Probe? = {
        #if targetEnvironment(simulator)
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "-probe"), arguments.indices.contains(flag + 1) else { return nil }
        SceneStage.clearMarker()   // before anything else: CI waits for the new one
        guard let probe = Probe(rawValue: arguments[flag + 1]) else {
            fatalError("No probe is named \u{201C}\(arguments[flag + 1])\u{201D} (App/Sources/Scenes/Probes.swift)")
        }
        return probe
        #else
        return nil
        #endif
    }()
}

/// What a probe measured, written where CI collects a scene's measurements, and the marker CI
/// waits for before it takes the picture.
@MainActor
enum ProbeReport {
    private static var values: [String: Any] = [:]
    private static var counts: [String: Int] = [:]

    static func note(_ key: String, _ value: Any) { values[key] = value }

    /// One more of `key`. Counted here, not in a view's state, so a view that iOS makes again
    /// (a fold might) goes on from the same count, and the count shows it was made again.
    static func count(_ key: String) {
        counts[key, default: 0] += 1
        values[key] = counts[key]
    }

    /// What `keys` hold now, kept under `name`: a place noted as it's laid out is overwritten
    /// when it moves, so where it was before has to be kept apart.
    static func keep(_ keys: [String], as name: String) {
        for key in keys { values["\(name).\(key)"] = values[key] ?? "not laid out" }
    }

    static func note(_ key: String, frame: CGRect) {
        values[key] = ["x": round1(frame.minX), "y": round1(frame.minY), "width": round1(frame.width), "height": round1(frame.height)]
    }

    static func note(_ key: String, insets: EdgeInsets) {
        values[key] = ["top": insets.top, "leading": insets.leading, "bottom": insets.bottom, "trailing": insets.trailing]
    }

    static func write() {
        guard let probe = Probe.current else { return }
        var all = values
        all["probe"] = probe.rawValue
        // The window as it is when written: its size, what iOS keeps clear, and its size classes.
        if let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first {
            let clear = window.safeAreaInsets, traits = window.traitCollection
            all["window"] = ["width": round1(window.bounds.width), "height": round1(window.bounds.height)]
            all["windowSafeArea"] = ["top": clear.top, "left": clear.left, "bottom": clear.bottom, "right": clear.right]
            all["sizeClasses"] = "\(name(traits.horizontalSizeClass)) across, \(name(traits.verticalSizeClass)) down"
            all["displayScale"] = traits.displayScale
        }
        guard let data = try? JSONSerialization.data(withJSONObject: all, options: [.prettyPrinted, .sortedKeys]) else { return }
        try? data.write(to: SceneMetrics.file)
    }

    /// The screen is as the probe means it to be: its measurements written and the marker
    /// made, once the last animation is over.
    static func ready(after pause: Duration = .milliseconds(800)) {
        Task {
            try? await Task.sleep(for: pause)
            write()
            SceneStage.makeMarker()
        }
    }

    static func round1(_ value: CGFloat) -> Double { (Double(value) * 10).rounded() / 10 }

    private static func name(_ sizeClass: UIUserInterfaceSizeClass) -> String {
        switch sizeClass {
        case .compact: "compact"
        case .regular: "regular"
        default: "unspecified"
        }
    }
}

extension View {
    /// Where the view is in the window, noted under `key` as it's laid out.
    fileprivate func probed(_ key: String) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { ProbeReport.note(key, frame: $0) }
    }
}

/// The probe's screen, in place of the app's.
struct ProbeRoot: View {
    let probe: Probe

    var body: some View {
        screen
            .onHingeChange { _, new in
                ProbeReport.count("hingeChanges")
                ProbeReport.note("hinge", Self.name(new.hinge?.status))
            }
            .onAppear { _ = KeyboardWatch.shared }   // watching from the start
    }

    private static func name(_ status: DeviceHinge.Status?) -> String {
        guard let status else { return "none" }
        if status == .closed { return "closed" }
        if status == .partiallyOpen { return "partly open" }
        if status == .fullyOpen { return "fully open" }
        return "\(status)"
    }

    @ViewBuilder private var screen: some View {
        switch probe {
        case .tabs: TabsProbe()
        case .tabsTyping: TabsProbe(typing: true, compression: .prefersToolbarItems)
        case .tabsTypingAutomatic: TabsProbe(typing: true)
        case .tabsNoTitle: TabsProbe(title: .none)
        case .tabsTypingThree: TabsProbe(typing: true, compression: .prefersToolbarItems, title: .none, showsPageButton: false)
        case .fold: TabsProbe(typing: true, compression: .prefersToolbarItems, depth: 2, keepsReporting: true)
        case .focus: TabsProbe(typing: true, compression: .prefersToolbarItems, hidesBars: true)
        case .focusNoTitle: TabsProbe(typing: true, compression: .prefersToolbarItems, hidesBars: true, title: .none)
        case .pane: PaneProbe(typing: false)
        case .paneTyping: PaneProbe(typing: true)
        case .paneTypingRatio: PaneProbe(typing: true, hides: .byShare)
        case .paneTypingConditional: PaneProbe(typing: true, hides: .byLeavingOut)
        case .paneFoldLine: PaneProbe(typing: false, meetsAtFold: true)
        case .insets: InsetsProbe()
        case .titlesLarge: TitlesProbe(mode: .large)
        case .titlesInline: TitlesProbe(mode: .inline)
        case .firstPop: FirstPopProbe()
        case .sheet: SheetProbe()
        case .search: SearchProbe(inTab: false)
        case .searchTab: SearchProbe(inTab: true)
        }
    }
}

// MARK: Shared parts

/// A list's rows; row 20's place is noted under `noting`, if it's given.
private struct ProbeRows: View {
    var count = 30
    var noting: String?
    var body: some View {
        ForEach(1...count, id: \.self) { row in
            let label = Text("Row \(row)").frame(maxWidth: .infinity, alignment: .leading)
            if let noting, row == 20 { label.probed(noting) } else { label }
        }
    }
}

/// A list with a message field under it, as the conversation has, opened at its row 20. Its
/// row 20 and its field note where they are as "<name>.row20" and "<name>.field", and its
/// field is the one that has the focus when the focus is `name`: each tab's stack can have
/// one of these at once.
private struct ProbeConversation: View {
    let name: String
    @Binding var text: String
    var focus: FocusState<String?>.Binding

    /// After a second, the keyboard raised in `name`'s message field and a line put in it;
    /// returns a second and a half later, for the keyboard to be up by then (`KeyboardWatch`
    /// says whether it is).
    static func type(into text: Binding<String>, focusing focus: FocusState<String?>.Binding, on name: String) async {
        try? await Task.sleep(for: .seconds(1))
        focus.wrappedValue = name
        text.wrappedValue = "the keeper's lamp went out the night"
        try? await Task.sleep(for: .milliseconds(1500))
    }

    var body: some View {
        ScrollViewReader { scroll in
            List { ProbeRows(noting: "\(name).row20") }
                .task {
                    // More than one start: iOS made the conversation again, and what shows of its
                    // place was put back by this, not kept.
                    ProbeReport.count("\(name).starts")
                    try? await Task.sleep(for: .milliseconds(300))   // once the list has its rows
                    scroll.scrollTo(20, anchor: .center)
                }
                .background {
                    // What iOS keeps clear around the list: a title's band is its top.
                    GeometryReader { area in
                        Color.clear.onChange(of: area.safeAreaInsets, initial: true) {
                            ProbeReport.note("\(name).safeArea", insets: area.safeAreaInsets)
                        }
                    }
                }
        }
        .safeAreaInset(edge: .bottom) {
            TextField("Message", text: $text, axis: .vertical)
                .focused(focus, equals: name)
                .padding(12)
                .background(.thinMaterial, in: .rect(cornerRadius: 20))
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .probed("\(name).field")
        }
    }
}

/// Whether the keyboard is up, and how often it has come and gone. Read when a probe notes its
/// state, not watched; and one for the launch (`shared`), not a view's own: a view that iOS made
/// again on a fold would start a new one that never saw the keyboard come up.
@MainActor
private final class KeyboardWatch {
    static let shared = KeyboardWatch()

    private var isUp = false
    private var shows = 0
    private var hides = 0

    init() {
        let center = NotificationCenter.default
        center.addObserver(forName: UIResponder.keyboardDidShowNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.isUp = true; self?.shows += 1 }
        }
        center.addObserver(forName: UIResponder.keyboardDidHideNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.isUp = false; self?.hides += 1 }
        }
    }

    var noted: [String: Any] { ["up": isUp, "shows": shows, "hides": hides] }
}

// MARK: Tabs, the side column and the keyboard

private struct TabsProbe: View {
    var typing = false
    var compression: ToolbarVerticalCompressionBehavior?
    var depth = 1
    /// Keeps the report current while CI folds and unfolds the device under it.
    var keepsReporting = false
    /// Hides the bars once the keyboard is up, and notes where the content was before and after.
    var hidesBars = false
    /// The pushed screen's title: large as iOS has it, or asked for none at all.
    var title = Title.large
    /// Whether the bar has its second button (Show Page) beside the pinned one and the overflow menu.
    var showsPageButton = true

    enum Title { case large, none }

    @State private var tab = "talk"
    @State private var talk: [Int] = []
    @State private var world: [Int] = []
    @State private var text = ""
    @State private var lookUp = true
    @State private var barsHidden = false
    @FocusState private var focus: String?

    /// Where the Talk tab's conversation is: what a fold, the keyboard or hidden bars may move.
    private static let places = ["talk.row20", "talk.field", "talk.safeArea"]

    var body: some View {
        TabView(selection: $tab) {
            Tab("Talk", systemImage: "bubble.left.and.text.bubble.right", value: "talk") { stack("Conversations", "talk", $talk) }
            Tab("World", systemImage: "books.vertical", value: "world") { stack("World", "world", $world) }
        }
        .task {
            // More than one start means iOS made the screen again and what it held was put back
            // by this, not kept.
            ProbeReport.count("starts")
            talk = Array(1...depth)
            world = Array(1...depth)
            guard typing else { return ProbeReport.ready() }
            await ProbeConversation.type(into: $text, focusing: $focus, on: "talk")
            if hidesBars {
                noteState("before")
                withAnimation { barsHidden = true }
                try? await Task.sleep(for: .milliseconds(1500))
                noteState("after")
            }
            noteState("state")
            ProbeReport.ready()
            while keepsReporting, !Task.isCancelled {   // CI reads the last one written
                try? await Task.sleep(for: .seconds(1))
                noteState("state")
                ProbeReport.write()
            }
        }
    }

    private func noteState(_ key: String) {
        ProbeReport.note(key, ["tab": tab, "talkDepth": talk.count, "worldDepth": world.count, "text": text,
                               "focus": focus ?? "none", "keyboard": KeyboardWatch.shared.noted, "barsHidden": barsHidden] as [String: Any])
        ProbeReport.keep(Self.places, as: key)
    }

    private func stack(_ title: String, _ name: String, _ path: Binding<[Int]>) -> some View {
        NavigationStack(path: path) {
            List { ProbeRows() }
                .navigationTitle(title)
                .toolbar {
                    ToolbarItem(placement: .topBarPinnedTrailing) { Button("New", systemImage: "square.and.pencil") {} }
                }
                .navigationDestination(for: Int.self) { level in pushed("\(title) \(level)", name) }
        }
    }

    @ViewBuilder private func pushed(_ heading: String, _ name: String) -> some View {
        // (Removing a large title from the bar leaves it where it was: the first round showed it.)
        let screen = ProbeConversation(name: name, text: $text, focus: $focus)
            .navigationTitle(heading)
            .navigationBarTitleDisplayMode(title == .none ? .inline : .automatic)
            .toolbar(removing: .title)
            .toolbar {
                ToolbarItem(placement: .topBarPinnedTrailing) { Button("New Conversation", systemImage: "square.and.pencil") {} }
                if showsPageButton {
                    ToolbarItem(placement: .topBarTrailing) { Button("Show Page", systemImage: "rectangle.righthalf.inset.filled") {} }
                }
                ToolbarOverflowMenu {
                    Button("Changes", systemImage: "clock.arrow.circlepath") {}
                    Toggle("Look Things Up", systemImage: "globe", isOn: $lookUp)
                    ShareLink(item: "Breakwater")
                }
            }
            .toolbarVisibility(barsHidden ? .hidden : .automatic, for: .tabBar, .navigationBar)
        if let compression {
            screen.toolbarVerticalCompressionBehavior(compression)
        } else {
            screen
        }
    }
}

// MARK: A page beside the conversation

private struct PaneProbe: View {
    let typing: Bool
    /// How the page is kept away until it arrives.
    var hides = Hiding.byEmptying
    /// The conversation's share of the split set so the two meet at the fold, the display's middle.
    var meetsAtFold = false

    enum Hiding {
        /// The split is always there, its second place empty. (The first round: the
        /// conversation then has half the width and the other half is blank.)
        case byEmptying
        /// The split is always there, the conversation's share all of it until the page arrives.
        case byShare
        /// The split is only there once the page arrives.
        case byLeavingOut
    }

    @State private var showsPage = false
    @State private var text = ""
    @State private var share: CGFloat?
    @FocusState private var focus: String?

    var body: some View {
        NavigationStack {
            content
                .probed("arrangement")
                .navigationTitle("Conversation")
                .toolbar(removing: .title)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Show Page", systemImage: "rectangle.righthalf.inset.filled") { showsPage.toggle() }
                    }
                }
        }
        .task {
            ProbeReport.count("starts")
            if meetsAtFold, let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first {
                // The fold is the window's middle; the split spans the width inside the safe area.
                let clear = window.safeAreaInsets
                let fold = (window.bounds.width / 2 - clear.left) / (window.bounds.width - clear.left - clear.right)
                share = fold
                ProbeReport.note("share", Double(fold))
            }
            guard typing else {
                showsPage = true
                return ProbeReport.ready()
            }
            await ProbeConversation.type(into: $text, focusing: $focus, on: "pane")
            noteState("before")
            withAnimation { showsPage = true }
            try? await Task.sleep(for: .milliseconds(1500))
            noteState("after")
            ProbeReport.ready()
        }
    }

    @ViewBuilder private var content: some View {
        if hides == .byLeavingOut, !showsPage {
            conversation
        } else {
            ArrangementView {
                conversation.splitArrangementLayoutRatio(hides == .byShare && !showsPage ? 1 : share)
            } secondary: {
                if showsPage { page }
            }
            .arrangementViewStyle(.split.axes(.horizontal))
        }
    }

    private var conversation: some View {
        ProbeConversation(name: "pane", text: $text, focus: $focus)
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Old Tamsin").font(.title.bold())
                ForEach(1...12, id: \.self) { line in
                    Text("Line \(line) of the page beside the conversation, long enough to wrap in a narrow column.")
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .probed("secondary")
    }

    private func noteState(_ key: String) {
        ProbeReport.note(key, ["text": text, "focus": focus ?? "none", "keyboard": KeyboardWatch.shared.noted] as [String: Any])
        ProbeReport.keep(["pane.row20", "pane.field", "arrangement"], as: key)
    }
}

// MARK: Insets and margins

private struct InsetsProbe: View {
    var body: some View {
        TabView {
            Tab("Talk", systemImage: "bubble.left.and.text.bubble.right") {
                NavigationStack {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            Text("Plain, in a scroll view").probed("scrollText")
                            Text("With scene padding").scenePadding(.horizontal).probed("scenePadded")
                            Text("With the default padding").padding(.horizontal).probed("defaultPadded")
                            MarginsReader().frame(height: 1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .probed("scrollContent")
                    }
                    .background {
                        // The scroll view's own place and what iOS keeps clear around it, as they settle.
                        GeometryReader { area in
                            Color.clear
                                .onChange(of: area.safeAreaInsets, initial: true) { ProbeReport.note("stackSafeArea", insets: area.safeAreaInsets) }
                                .onChange(of: area.frame(in: .global), initial: true) { ProbeReport.note("stackFrame", frame: area.frame(in: .global)) }
                        }
                    }
                    .navigationTitle("Insets")
                }
            }
            Tab("World", systemImage: "books.vertical") {
                NavigationStack { List { Text("In a list").probed("listText") }.navigationTitle("List") }
            }
        }
        .task { ProbeReport.ready(after: .milliseconds(1200)) }
    }
}

/// UIKit's own margins where the view sits: the layout margins, the system's minimum and the
/// readable content guide, of the stack's screen it is on and of the stack itself.
private struct MarginsReader: UIViewRepresentable {
    final class Reader: UIView {
        override func layoutSubviews() {
            super.layoutSubviews()
            // The nearest controller up from here is on the selected tab's stack.
            var responder = next
            while let current = responder, !(current is UIViewController) { responder = current.next }
            guard let nearest = responder as? UIViewController else { return }
            note("screen", nearest.navigationController?.topViewController ?? nearest)
            if let stack = nearest.navigationController { note("stack", stack) }
        }

        private func note(_ name: String, _ controller: UIViewController) {
            let view: UIView = controller.view
            ProbeReport.note("\(name).controller", "\(type(of: controller))")
            ProbeReport.note("\(name).frame", frame: view.convert(view.bounds, to: nil))
            ProbeReport.note("\(name).layoutMargins", insets: EdgeInsets(view.directionalLayoutMargins))
            ProbeReport.note("\(name).systemMinimumMargins", insets: EdgeInsets(controller.systemMinimumLayoutMargins))
            ProbeReport.note("\(name).readableGuide", frame: view.convert(view.readableContentGuide.layoutFrame, to: nil))
        }
    }
    func makeUIView(context: Context) -> Reader { Reader() }
    func updateUIView(_ view: Reader, context: Context) { view.setNeedsLayout() }
}

// MARK: Titles

private struct TitlesProbe: View {
    let mode: NavigationBarItem.TitleDisplayMode
    var body: some View {
        TabView {
            Tab("Talk", systemImage: "bubble.left.and.text.bubble.right") {
                NavigationStack {
                    List { ProbeRows() }
                        .navigationTitle("Breakwater")
                        .navigationBarTitleDisplayMode(mode)
                        .toolbar {
                            ToolbarItem(placement: .topBarPinnedTrailing) { Button("New Page", systemImage: "square.and.pencil") {} }
                        }
                }
            }
            Tab("World", systemImage: "books.vertical") { Text("World") }
        }
        .task { ProbeReport.ready() }
    }
}

// MARK: The first Back

private struct FirstPopProbe: View {
    @State private var path = [1]
    /// Each row's top and height in the window, a new pair each time either changes.
    @State private var places: [Int: [[Double]]] = [:]

    var body: some View {
        NavigationStack(path: $path) {
            List {
                ForEach(1...12, id: \.self) { row in
                    VStack(alignment: .leading) {
                        Text("Page \(row)").font(.headline)
                        Text("One line of what the page says, as the list shows under its name.").lineLimit(1)
                    }
                    .onGeometryChange(for: [Double].self) {
                        [ProbeReport.round1($0.frame(in: .global).minY), ProbeReport.round1($0.size.height)]
                    } action: { place in
                        if places[row]?.last != place { places[row, default: []].append(place) }
                    }
                }
            }
            .navigationTitle("Pages")
            .navigationDestination(for: Int.self) { _ in Text("A page").navigationTitle("Page").toolbar(removing: .title) }
        }
        .task {
            try? await Task.sleep(for: .seconds(1))
            // Where each row already was under the pushed screen is where it starts from: a row
            // that jumps once as the list comes back has two places from here on.
            let before = places.mapValues { $0.count }
            path = []
            try? await Task.sleep(for: .milliseconds(1500))
            // From the place each had when Back was pressed (its first, if it had none yet).
            var since: [Int: [[Double]]] = [:]
            for (row, all) in places {
                since[row] = Array(all.dropFirst(max(0, (before[row] ?? 1) - 1)))
            }
            ProbeReport.note("rowsLaidOutBeforeBack", before.count)
            ProbeReport.note("rowPlacesSinceBack", Dictionary(uniqueKeysWithValues: since.map { ("\($0.key)", $0.value) }))
            ProbeReport.note("rowsThatMoved", since.values.filter { $0.count > 1 }.count)
            ProbeReport.ready()
        }
    }
}

// MARK: A sheet

private struct SheetProbe: View {
    @State private var shows = false
    var body: some View {
        TabView {
            Tab("Talk", systemImage: "bubble.left.and.text.bubble.right") {
                NavigationStack { List { ProbeRows() }.navigationTitle("Conversation") }
            }
            Tab("World", systemImage: "books.vertical") { Text("World") }
        }
        .sheet(isPresented: $shows) {
            NavigationStack {
                List { ProbeRows(count: 12) }
                    .navigationTitle("Old Tamsin")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Edit") {} }
                        ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { shows = false } }
                    }
                    .toolbarVerticalBehavior(.disabled)
                    .probed("sheetContent")
            }
            .presentationDetents([.medium, .large])
        }
        .task {
            try? await Task.sleep(for: .seconds(1))
            shows = true
            ProbeReport.ready(after: .milliseconds(1500))
        }
    }
}

// MARK: Search

private struct SearchProbe: View {
    let inTab: Bool
    @State private var query = ""
    var body: some View {
        TabView {
            Tab("Talk", systemImage: "bubble.left.and.text.bubble.right") {
                NavigationStack {
                    if inTab {
                        List { ProbeRows() }.navigationTitle("Conversations")
                    } else {
                        List { ProbeRows() }.navigationTitle("Conversations").searchable(text: $query, prompt: "Search")
                    }
                }
            }
            Tab("World", systemImage: "books.vertical") { Text("World") }
            if inTab {
                Tab(role: .search) {
                    NavigationStack { List { ProbeRows() }.navigationTitle("Search").searchable(text: $query, prompt: "Search") }
                }
            }
        }
        .task { ProbeReport.ready() }
    }
}
#endif
