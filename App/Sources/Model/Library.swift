import SwiftUI
import Guardrails
import WriterCore

/// The open world: its pages, the one that's open, and saving shortly after
/// each edit; and the other worlds, to switch to.
@MainActor @Observable
final class Library {
    /// Every world, by name, and the open one. A world's pages, types and
    /// fields are its own; search, @ links and fields stay within it.
    private(set) var worlds: [World] = []
    private(set) var world = World(name: World.defaultName)

    /// The open world's pages, each observed on its own (`PageModel`), and the order they go
    /// in, most recently edited first: `order` changes when a page is added, removed or moved to
    /// the top, never as one is typed in.
    private(set) var order: [UUID] = []
    @ObservationIgnored private var models: [UUID: PageModel] = [:]

    /// Every page, most recently edited first. It reads every page, so what reads it is redrawn
    /// when any of them changes: a view that shows one page reads `page(_:)`.
    var pages: [WriterCore.Document] { order.compactMap { models[$0]?.document } }

    /// Page `id`, observed on its own; nil when the world has no such page (as `order` says).
    func page(_ id: UUID) -> PageModel? {
        guard order.contains(id) else { return nil }
        return models[id]
    }

    /// The pages as they were when editing last paused (`restsAfter`): what shows many pages at
    /// once reads these (Pages, Connections, the sidebar's search), so
    /// typing in a page doesn't draw them again at every key.
    private(set) var pagesAtRest: [WriterCore.Document] = []
    @ObservationIgnored private var resting: Task<Void, Never>?

    /// The pages have changed: they're at rest again a moment after the last change.
    private func restSoon() {
        resting?.cancel()
        resting = Task { [weak self] in
            try? await Task.sleep(for: Self.restsAfter)
            guard !Task.isCancelled, let self else { return }
            let pages = self.pages
            if pages != self.pagesAtRest { self.pagesAtRest = pages }
        }
    }

    /// The pages are at rest now: after something done to them from a list that shows them (a
    /// rename, a delete), which the list should show at once, not a moment later.
    private func restNow() {
        resting?.cancel()
        let pages = pages
        if pages != pagesAtRest { pagesAtRest = pages }
    }

    private static let restsAfter = Duration.milliseconds(300)
    /// Deleted pages, newest first, kept for 30 days so a delete can be undone.
    /// Apart from `pages`, so nothing else (search, @ links, fields) sees them.
    private(set) var recentlyDeleted: [WriterCore.Document] = []
    /// What of the open world this version couldn't read ("your types and fields", "2
    /// pages"), to tell the author once: it's kept as it is, never saved over (`UnreadableFile`).
    var unreadable: [String] = []

    /// The open page. Leaving a page that was never written in discards it.
    var selection: UUID? {
        didSet {
            guard oldValue != selection else { return }
            cursor = (0, 0)
            if let old = oldValue { flush(old); discardIfEmpty(old) }
            if let selection { unseen.remove(selection) }
        }
    }

    /// Pages the companion made or added to that the author hasn't opened since: marked on the
    /// Pages, in Connections and under Mentioned In until they do, so each arrives as a new
    /// part of the world (Kevin, 2026-11-27, of watching the world grow as the pull to come
    /// back: "Yes, that"). Kept per world.
    var unseen: Set<UUID> = [] {
        didSet {
            guard unseen != oldValue else { return }
            UserDefaults.standard.set(unseen.map(\.uuidString), forKey: perWorld("unseen"))
        }
    }

    /// Where each page's card is in the world's Connections (`WorldMap`), kept so they grow
    /// outward rather than rearranging themselves each time. Kept per world.
    var mapPlaces: [UUID: WorldMap.Place] = [:] {
        didSet {
            guard mapPlaces != oldValue, let data = try? JSONEncoder().encode(mapPlaces) else { return }
            UserDefaults.standard.set(data, forKey: perWorld("mapPlaces"))
        }
    }

    /// The key a setting is saved under for the open world alone ("unseen.<world's id>").
    private func perWorld(_ setting: String) -> String { setting + "." + world.id.uuidString }

    /// Caret position shared by both editors so switching modes keeps your place.
    var cursor = (paragraph: 0, offset: 0)

    /// A sheet or alert the page's fields asked for, shown by the editor.
    enum FieldsRequest: Identifiable, Hashable {
        case newType, addField(type: UUID), editField(UUID), newPage(field: UUID)
        /// A type's fields, to remove, reorder or edit ("Edit Character Fields…").
        case editFields(type: UUID)
        var id: Self { self }
    }
    var fieldsRequest: FieldsRequest?

    /// The author's shared fields and the types (Character, Place…) built from them.
    private(set) var schema = Schema()
    func type(of page: WriterCore.Document) -> PageType? { schema.type(page.type) }
    func fields(of page: WriterCore.Document) -> [FieldDefinition] { schema.fields(of: type(of: page)) }

    /// Creates a type with no fields yet and gives it to the open page.
    func addType(named name: String) {
        let type = PageType(name: name)
        schema.types.append(type)
        saveSchema()
        update { $0.type = type.id }
    }

    func renameType(_ id: UUID, to name: String) {
        schema.renameType(id, to: name)
        saveSchema()
    }

    /// Deletes a type. Its pages have no type after; their field values stay
    /// saved, so giving them a type with those fields brings them back.
    func deleteType(_ id: UUID) {
        for model in models.values where model.document.type == id {
            model.document.type = nil
            scheduleSave(model.document)
        }
        // Deleted pages too, so one recovered later doesn't name a missing type.
        for i in recentlyDeleted.indices where recentlyDeleted[i].type == id {
            recentlyDeleted[i].type = nil
            write(recentlyDeleted[i])
        }
        schema.removeType(id)
        saveSchema()
        restNow()
    }

    func pageCount(ofType id: UUID) -> Int { pages.count { $0.type == id } }

    /// Adds `field` to the shared list if it's new, and to the end of `type`.
    func add(_ field: FieldDefinition, to type: UUID) {
        if !schema.fields.contains(where: { $0.id == field.id }) { schema.fields.append(field) }
        guard let i = schema.types.firstIndex(where: { $0.id == type }), !schema.types[i].fields.contains(field.id) else { return }
        schema.types[i].fields.append(field.id)
        saveSchema()
    }

    /// Changes a shared field (its name or choices) for every type that uses it.
    func updateField(_ field: FieldDefinition) {
        guard let i = schema.fields.firstIndex(where: { $0.id == field.id }) else { return }
        schema.fields[i] = field
        saveSchema()
    }

    /// Reorders a type's fields, for every page of it.
    func moveFields(in type: UUID, from offsets: IndexSet, to destination: Int) {
        guard let i = schema.types.firstIndex(where: { $0.id == type }) else { return }
        schema.types[i].fields.move(fromOffsets: offsets, toOffset: destination)
        saveSchema()
    }

    /// Takes a field off a type, for every page of it. The field stays in the
    /// shared list, and values stay saved on the pages, so nothing is lost.
    func remove(_ field: UUID, from type: UUID) {
        guard let i = schema.types.firstIndex(where: { $0.id == type }) else { return }
        schema.types[i].fields.removeAll { $0 == field }
        saveSchema()
    }

    // MARK: Filing from the companion's conversation (docs/companion.md, Filing)

    /// What the model is asked, to read types, fields and pages out of the
    /// author's `message` in `page`'s conversation, answering `asked`;
    /// `aboutWorld`: in a conversation about the whole world, with no page open, where
    /// `focus` is who they were last talking about (`Filer.focus`) and `saidBefore` their
    /// message just before (`Filer.said`).
    func filingPrompt(for page: WriterCore.Document, aboutWorld: Bool, asked: String?, message: String,
                      focus: [UUID] = [], saidBefore: String? = nil) -> FilingPrompt {
        aboutWorld ? FilingPrompt(world: pages, schema: schema, asked: asked, message: message, focus: focus, saidBefore: saidBefore)
                   : FilingPrompt(open: page, pages: [page], schema: schema, asked: asked, message: message)   // that page alone
    }

    /// The words of his to show on the pages they went to (their placements): those his last
    /// message put there, or those of the message whose page he turned to from the
    /// conversation. They are marked where a page is read, so what has just landed shows, and
    /// the rest of the page reads as print. Until the next message that places anything, or the
    /// next such message he turns to; not kept across launches.
    var fresh: Set<UUID> = []

    /// Files what the model read out of `message` (`Filer` keeps only the
    /// author's own words, and replaces nothing) and saves it. The pages it changed are on
    /// disk when it returns, before the caller saves the message's record: if the app closes
    /// between the two, the message is read again at the next launch (which files nothing
    /// twice), rather than keeping a record of changes the pages never got.
    /// - Parameter again: the record of an earlier reading that found nothing (Try Again
    ///   reads the message again): only values still as it saw them may be corrected.
    /// - Parameter sent: the open page's fields and title when the author sent the
    ///   message: only what's still as it was then on that page is changed.
    /// - Parameter late: something was filed from a later message already (`Filer.isLate`):
    ///   this one only adds.
    /// - Parameter focus: in a conversation about the whole world, who they were last
    ///   talking about, as the model was told (`filingPrompt`).
    /// - Parameter alone: from a page's own conversation, which files into that page alone and
    ///   makes no other (docs/design.md, The shell).
    /// - Parameter source: the conversation and message it came from, for the pages' histories.
    func file(_ filings: Filings, message: String, on page: UUID, again: FilingRecord? = nil,
              sent: (values: [UUID: FieldValue], title: String)? = nil, late: Bool = false, focus: [UUID] = [],
              alone: Bool = false, source: (conversation: UUID, turn: UUID)? = nil) -> FilingRecord {
        let all = pages
        var pages = alone ? all.filter { $0.id == page } : all, schema = schema
        let open = pages.first { $0.id == page }
        let seen = again?.seen ?? sent?.values ?? open?.values ?? [:]
        let seenTitle = again.map { $0.seenTitle } ?? sent?.title ?? open?.title
        var record = Filer.file(filings, message: message, open: page, pages: &pages, schema: &schema,
                                replaceable: { p, field, was in p == page ? seen[field] == was : again == nil },
                                renames: seenTitle != nil && seenTitle == open?.title, late: late, focus: focus,
                                makes: !alone)
        if alone, let changed = pages.first { pages = all.map { $0.id == changed.id ? changed : $0 } }
        record.seen = seen
        record.seenTitle = seenTitle
        record.date = Date()
        if !record.isEmpty {
            commit(pages, schema)
            if let source {
                // Each page it changed has the change in its history, the companion's.
                let author = PageHistory.Author.companion(conversation: source.conversation, turn: source.turn)
                for after in pages {
                    let before = all.first { $0.id == after.id } ?? WriterCore.Document(id: after.id)
                    if before != after { self.record(before, after, by: author) }
                }
            }
            savePending()   // in the writer's queue now, ahead of the record the caller saves next
            unseen.formUnion(record.actions.compactMap(\.page).filter { $0 != selection })   // the open page is seen
            let placed = Set(record.actions.compactMap { action -> UUID? in
                if case .placed(let placement) = action { placement.id } else { nil }
            })
            if !placed.isEmpty { fresh = placed }
        }
        return record
    }

    /// Takes back one thing filing did (`FilingRecord.undo`). A page it made
    /// goes, or, if the author wrote on it since, goes to Recently Deleted.
    /// - Parameters:
    ///   - kept: pages the author has talked about in their own conversation, kept (in
    ///     Recently Deleted) rather than deleted if this made them.
    ///   - others: every other filing record in the world, whose types and fields go too
    ///     once nothing uses them (`FilingRecord.tidy`).
    func undo(_ action: FilingRecord.Entry, of record: inout FilingRecord, kept: (UUID) -> Bool = { _ in false },
              others: [FilingRecord] = []) {
        var pages = pages, schema = schema
        let made = record.undo(action, pages: &pages, schema: &schema, kept: kept, deleted: recentlyDeleted)
        FilingRecord.tidy(others.flatMap(\.entries), pages: pages + recentlyDeleted, schema: &schema)
        if let made, !made.edited {
            if selection == made.page { selection = nil }
            pendingSaves.removeValue(forKey: made.page)?.cancel()
            erase(made.page)
            if store != nil { PageIndex.remove(made.page) }
        }
        commit(pages, schema)
        if let made, made.edited { delete(made.page) }
    }

    /// Takes on changed pages and schema, saving what changed.
    private func commit(_ new: [WriterCore.Document], _ newSchema: Schema) {
        let old = Dictionary(pages.map { ($0.id, $0) }) { first, _ in first }
        setPages(new)
        if newSchema != schema {
            schema = newSchema
            saveSchema()
        }
        for page in new where old[page.id] != page { scheduleSave(page) }
        // Renamed (by filing, or its Undo): links to it everywhere show the new name, as in `update`.
        for page in new where old[page.id].map({ $0.heading != page.heading }) ?? false {
            retitleLinks(to: page)
        }
    }

    // MARK: The pages, kept

    /// Takes on `new` as the world's pages, in its order: a page that's the same keeps its model
    /// and redraws nothing; only what changed is set.
    private func setPages(_ new: [WriterCore.Document]) {
        var kept: [UUID: PageModel] = [:]
        for page in new {
            if let model = models[page.id] {
                if model.document != page { model.document = page }
                kept[page.id] = model
            } else {
                kept[page.id] = PageModel(page)
            }
        }
        models = kept
        let ids = new.map(\.id)
        if ids != order { order = ids }
        restSoon()
    }

    /// Puts `page` among the pages at `index` (at most their end).
    private func insert(_ page: WriterCore.Document, at index: Int) {
        models[page.id] = PageModel(page)
        order.insert(page.id, at: min(index, order.count))
        restSoon()
    }

    /// Takes page `id` out of the pages; what it was, if it was one.
    @discardableResult
    private func takeOut(_ id: UUID) -> WriterCore.Document? {
        guard let i = order.firstIndex(of: id) else { return nil }
        order.remove(at: i)
        restSoon()
        return models.removeValue(forKey: id)?.document
    }

    /// Links to `page` on every other page show its name as it is now, as in Apple Notes.
    private func retitleLinks(to page: WriterCore.Document) {
        for model in models.values where model.id != page.id {
            var other = model.document
            guard other.retitleLinks(to: page.id, as: page.heading) else { continue }
            model.document = other
            scheduleSave(other)
        }
    }

    /// What a filing did, as the conversation shows it: pages by their names now. Every
    /// action gets a line, even one whose page, type or field has since been deleted
    /// (named as deleted): Undo goes newest first, so a hidden line could block an older one.
    func describe(_ record: FilingRecord) -> [FilingLine] {
        record.actions.compactMap { action -> FilingLine? in
            let page = action.page.map(filedName) ?? Self.deletedPage
            switch action {
            case .created(let id, _):
                let type = self.page(id)?.type ?? recentlyDeleted.first { $0.id == id }?.type
                return FilingLine(action: action, page: page, type: schema.type(type)?.name)
            case .typed(_, let type):
                return FilingLine(action: action, page: page, label: schema.type(type)?.name ?? "Deleted type")
            case .described(_, let text):
                return FilingLine(action: action, page: page, words: "\u{201C}\(text)\u{201D}")
            case .placed(let placement):
                return FilingLine(action: action, page: page, words: "\u{201C}\(placement.texts.joined(separator: " "))\u{201D}")
            case .renamed:
                return FilingLine(action: action, page: page)
            case .value(_, let fieldID, let value), .replaced(_, let fieldID, _, let value):
                let field = schema.fields.first { $0.id == fieldID }?.name ?? "Deleted field"
                return FilingLine(action: action, page: page, label: field, words: filedValue(value),
                                  was: action.was.map(filedValue))
            case .newType, .newField, .fieldAdded:
                return nil
            }
        }
    }

    static let deletedPage = "Deleted page"

    /// A page's name as filing lines show it: in Recently Deleted too, else as deleted.
    func filedName(_ id: UUID) -> String {
        page(id)?.heading ?? recentlyDeleted.first { $0.id == id }?.heading ?? Self.deletedPage
    }

    /// A filed value as filing lines show it (a link by its page's name).
    func filedValue(_ value: FieldValue) -> String {
        value.display { self.filedName($0) } ?? ""
    }

    /// "Name: value" lines for a page's fields, for search.
    func fieldText(_ page: WriterCore.Document) -> String {
        page.fieldText(fields(of: page)) { id in pages.first { $0.id == id }?.heading }
    }

    // MARK: History

    /// Each page's history, beside its pages (`PageHistory`).
    var historyStore: HistoryStore? {
        guard let worldStore else { return nil }
        return try? HistoryStore(directory: worldStore.history(world.id))
    }

    /// Keeps what changed from `before` to `after` in the page's history: an edit of his only when
    /// it's more than a typo put right (`PageHistory.isSubstantial`).
    func record(_ before: WriterCore.Document, _ after: WriterCore.Document, by author: PageHistory.Author) {
        let changes = PageHistory.changes(from: before, to: after,
                                          fieldName: { id in self.schema.fields.first { $0.id == id }?.name },
                                          valueText: filedValue)
        guard author != .you || PageHistory.isSubstantial(changes), let store = historyStore else { return }
        let edit = PageHistory.Edit(date: Date(), author: author, changes: changes)
        writer.write { try store.append(edit, to: after.id) }
    }

    private func saveSchema() {
        if let schemaStore { let schema = schema; writer.write { try schemaStore.save(schema) } }
        for page in pages where page.type != nil { PageIndex.update(page, fields: fieldText(page)) }
    }

    private let worldStore: WorldStore?
    private var store: DocumentStore?
    private var schemaStore: SchemaStore?
    /// Pending debounced saves, one per page, so editing one page never drops another's.
    private var pendingSaves: [UUID: Task<Void, Never>] = [:]

    /// A conversation about the whole world stands for no page: it goes by its own id
    /// (Kevin, 2026-11-24).
    func worldSubject(_ conversation: UUID) -> WriterCore.Document {
        WriterCore.Document(id: conversation, title: world.name)
    }

    /// The world conversation last open, to open again (nil: none yet).
    var lastWorldConversation: UUID? {
        get { UserDefaults.standard.string(forKey: perWorld("worldConversation")).flatMap(UUID.init) }
        set { UserDefaults.standard.set(newValue?.uuidString, forKey: perWorld("worldConversation")) }
    }

    /// The open page (an empty one if none is open).
    var document: WriterCore.Document {
        selection.flatMap { page($0)?.document } ?? WriterCore.Document()
    }

    /// Where the open world keeps the companion's conversations; nil if the worlds' folder couldn't be made.
    var conversationsDirectory: URL? { worldStore?.conversations(world.id) }

    /// The open world's conversations, as files (`conversationsDirectory`).
    var conversationStore: ConversationStore? {
        conversationsDirectory.flatMap { try? ConversationStore(directory: $0) }
    }

    /// The author's worlds, in Application Support; a scene's own (Debug/Scenes/), in a debug build in
    /// the simulator.
    convenience init() {
        #if DEBUG
        if let scene = LaunchScene.current {
            self.init(root: scene.writeWorld())
            scene.open(in: self)
            return
        }
        #endif
        let support = URL.applicationSupportDirectory
        self.init(root: support.appendingPathComponent("Worlds", isDirectory: true), legacy: support)
    }

    /// The worlds kept in `root`, with the one open last loaded.
    /// - Parameter legacy: where pages were saved before worlds existed, to become the first world.
    init(root: URL, legacy: URL? = nil) {
        worldStore = try? WorldStore(root: root)
        if let legacy {
            _ = try? worldStore?.adoptLegacy(documents: legacy.appendingPathComponent("Documents", isDirectory: true),
                                             schema: legacy.appendingPathComponent("Schema.json"))
        }
        worlds = worldStore?.all() ?? []
        if worlds.isEmpty {
            try? worldStore?.save(world)
            worlds = [world]
        }
        let last = UserDefaults.standard.string(forKey: Self.openWorldKey).flatMap(UUID.init)
        load(worlds.first { $0.id == last } ?? worlds[0])
        worldStore?.removeExpired(except: world.id)   // the open world's are removed as it loads
    }

    private static let openWorldKey = "openWorld"

    /// "1 page", "2 pages".
    private static func count(_ n: Int, _ thing: String) -> String { "\(n) \(thing)\(n == 1 ? "" : "s")" }

    /// Reads a world from disk. No page opens: its conversation is in front (`AppShell`).
    private func load(_ world: World) {
        self.world = world
        unseen = Set((UserDefaults.standard.stringArray(forKey: perWorld("unseen")) ?? []).compactMap(UUID.init))
        mapPlaces = UserDefaults.standard.data(forKey: perWorld("mapPlaces"))
            .flatMap { try? JSONDecoder().decode([UUID: WorldMap.Place].self, from: $0) } ?? [:]
        UserDefaults.standard.set(world.id.uuidString, forKey: Self.openWorldKey)
        store = worldStore.flatMap { try? DocumentStore(directory: $0.documents(world.id)) }
        schemaStore = worldStore.map { SchemaStore(url: $0.schema(world.id)) }
        let saved = store?.scan() ?? (pages: [], unreadable: [])
        setPages(saved.pages.filter { $0.deleted == nil })
        pagesAtRest = pages   // at rest as it opens, not a moment after
        recentlyDeleted = saved.pages.filter { $0.deleted != nil }.sorted { $0.deleted! > $1.deleted! }
        removeExpired()
        var unread: [String] = []
        do {
            schema = try schemaStore?.load() ?? Schema()
        } catch {
            schema = Schema()
            unread.append("your types and fields")
        }
        if !saved.unreadable.isEmpty { unread.append(Self.count(saved.unreadable.count, "page")) }
        let talk = conversationStore?.scan().unreadable ?? []
        if !talk.isEmpty { unread.append(Self.count(talk.count, "conversation")) }
        unreadable = unread
        PageIndex.start(with: pages.map { ($0, fieldText($0)) })
    }

    /// Switches to another world, saving and leaving the open page first.
    func open(world id: UUID) {
        guard id != world.id, let next = worlds.first(where: { $0.id == id }) else { return }
        selection = nil   // leaves the page (an empty one is discarded) in this world
        flushAll()
        load(next)
    }

    /// Opens a page from any world (the system's Spotlight search).
    func open(page id: UUID) {
        if !pages.contains(where: { $0.id == id }), let other = worldStore?.world(containing: id) { open(world: other) }
        if pages.contains(where: { $0.id == id }) { selection = id }
    }

    /// Makes a world and opens it, with nothing asked (docs/design.md, Principles 5): it is
    /// called "My World", or the next such name no world has, and renamed when he likes.
    func newWorld() throws {
        let new = World(name: World.newName(among: worlds))
        try worldStore?.save(new)
        worlds = worldStore?.all() ?? worlds + [new]
        open(world: new.id)
    }

    func renameWorld(_ id: UUID, to name: String) throws {
        guard var renamed = worlds.first(where: { $0.id == id }) else { return }
        renamed.name = name
        try worldStore?.save(renamed)
        worlds = worldStore?.all() ?? worlds
        if world.id == id { world = renamed }
    }

    /// Deletes a world and all its pages, for good; never the last one.
    func deleteWorld(_ id: UUID) {
        guard worlds.count > 1, let store = worldStore else { return }
        if world.id == id, let other = worlds.first(where: { $0.id != id }) { open(world: other.id) }
        for page in (try? DocumentStore(directory: store.documents(id)))?.all() ?? [] { PageIndex.remove(page.id) }
        try? store.delete(id)
        worlds = store.all()
    }

    /// How many pages a world holds, Recently Deleted included.
    func pageCount(inWorld id: UUID) -> Int {
        id == world.id ? pages.count { !$0.isEmpty } + recentlyDeleted.count : worldStore?.pageCount(id) ?? 0
    }

    func newPage() {
        let page = WriterCore.Document()
        insert(page, at: 0)
        selection = page.id
    }

    /// A titled page for an `@` mention, saved but not opened.
    func addPage(titled title: String, type: UUID? = nil) -> UUID {
        var page = WriterCore.Document(title: title)
        page.type = type
        insert(page, at: 1)   // just behind the open page
        scheduleSave(page)
        return page.id
    }

    /// Moves a page to Recently Deleted (an empty one just goes).
    func delete(_ id: UUID) {
        // First: leaving the open page discards it if it's empty, which
        // changes `pages` under us.
        if selection == id { selection = nil }
        pendingSaves.removeValue(forKey: id)?.cancel()
        guard var page = takeOut(id) else { return }
        restNow()
        if store != nil { PageIndex.remove(id) }
        guard !page.isEmpty else { erase(id); return }
        page.deleted = .now
        recentlyDeleted.insert(page, at: 0)
        write(page)
    }

    /// Back from Recently Deleted, to its place by date among the pages.
    func recover(_ id: UUID) {
        guard let i = recentlyDeleted.firstIndex(where: { $0.id == id }) else { return }
        var page = recentlyDeleted.remove(at: i)
        page.deleted = nil
        insert(page, at: pages.firstIndex { $0.modified < page.modified } ?? order.count)
        write(page)
        restNow()
        if store != nil { PageIndex.update(page, fields: fieldText(page)) }
    }

    func deleteForGood(_ id: UUID) {
        recentlyDeleted.removeAll { $0.id == id }
        erase(id)
        if let talk = conversationStore { writer.write { talk.delete(id) } }   // its talk goes with it
        if let history = historyStore { writer.write { history.delete(id) } }   // and its history
    }

    /// Deletes for good the pages whose 30 days are up.
    func removeExpired() {
        for page in recentlyDeleted where page.goesForGood! <= .now { deleteForGood(page.id) }
    }

    /// Applies a user edit to the open page, which goes to the top of the list (once: moving
    /// it on every keystroke redrew everything showing the list).
    func update(_ change: (inout WriterCore.Document) -> Void) {
        guard let id = selection, let model = models[id], let i = order.firstIndex(of: id) else { return }
        if i != 0 { order.move(fromOffsets: [i], toOffset: 0) }
        let heading = model.document.heading
        change(&model.document)
        let page = model.document
        scheduleSave(page)
        // Renamed: links to it everywhere show the new name, as in Apple Notes.
        if page.heading != heading { retitleLinks(to: page) }
    }

    /// Gives page `id` a new title, from Pages (his words; links to it follow).
    func rename(page id: UUID, to title: String) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, let model = models[id], model.document.title != title else { return }
        model.document.title = title
        let page = model.document
        scheduleSave(page)
        retitleLinks(to: page)
        restNow()
    }

    private func discardIfEmpty(_ id: UUID) {
        guard let page = pages.first(where: { $0.id == id }), page.isEmpty else { return }
        // A blank page you've talked through with the companion is kept; its
        // unanswered question goes with it otherwise.
        writer.wait()   // its conversation as last saved
        let talk = conversationStore
        if let talk, talk.hasTalk(id) { return }
        if let talk { writer.write { talk.delete(id) } }
        pendingSaves.removeValue(forKey: id)?.cancel()
        takeOut(id)
        erase(id)
    }

    private func scheduleSave(_ page: WriterCore.Document) {
        restSoon()   // every change to a page is saved, so it rests too
        pendingSaves[page.id]?.cancel()
        let fields = fieldText(page)
        pendingSaves[page.id] = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, store != nil else { return }
            write(page)
            PageIndex.update(page, fields: fields)
        }
    }

    /// Every file is written through the one writer, in order, off the main thread.
    private let writer = WorldWriter.shared

    private func write(_ page: WriterCore.Document) {
        guard let store else { return }
        writer.write { try store.save(page) }
    }

    private func erase(_ id: UUID) {
        guard let store else { return }
        writer.write { try store.delete(id) }
    }

    /// Saves a page now if it has an edit waiting (leaving it, or the app going away).
    func flush(_ id: UUID) {
        guard let task = pendingSaves.removeValue(forKey: id) else { return }
        task.cancel()
        if store != nil, let page = pages.first(where: { $0.id == id }), !page.isEmpty {
            write(page)
            PageIndex.update(page, fields: fieldText(page))
        }
    }

    /// Hands every edit waiting to the writer now, without waiting for it.
    private func savePending() {
        for id in Array(pendingSaves.keys) { flush(id) }
    }

    /// Saves every edit waiting, and waits for it all to be on disk (the app going away).
    func flushAll() {
        savePending()
        writer.wait()
    }
}
