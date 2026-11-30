/// The app's symbols, one to a meaning (docs/design.md, Type): SF Symbols, outline, one colour.
/// A screen names what it means; only here is that a symbol's name.
enum Symbols {
    /// Into Focus mode.
    static let focus = "arrow.up.left.and.arrow.down.right"
    /// Out of Focus mode.
    static let exitFocus = "arrow.down.right.and.arrow.up.left"
    /// Done: the keyboard away, and the page read again; a sheet's changes kept.
    static let done = "checkmark"
    /// Close or Cancel: a sheet put away.
    static let close = "xmark"
    /// A name's own page, opened from it.
    static let open = "arrow.up.right"
    /// Something new added: a field, a choice, a kind, a world, a page from a field, what goes with
    /// a message.
    static let add = "plus"
    /// A new page, made from the `@` menu.
    static let createPage = "plus.circle"
    /// A field or a kind edited.
    static let edit = "pencil"
    /// A field taken off a kind.
    static let removeField = "minus.circle"
    /// A choice to be made from a list.
    static let chooses = "chevron.up.chevron.down"
    /// Undo: what was just done taken back.
    static let undo = "arrow.uturn.backward"
    /// Send a message.
    static let send = "arrow.up"
    /// Pictures from the photo library.
    static let photoLibrary = "photo.on.rectangle"
    /// A photo taken now.
    static let takePhoto = "camera"
    /// Paper scanned with the camera.
    static let scan = "doc.viewfinder"
    /// A file chosen from Files.
    static let chooseFile = "folder"
    /// A document he attached.
    static let document = "doc.text"
    /// A picture he attached.
    static let picture = "photo"
    /// Something waiting to go with a message, taken off it.
    static let removeAttached = "xmark.circle.fill"
    /// Try again: a reply that failed, a download that stopped.
    static let tryAgain = "arrow.clockwise"
    /// The words copied.
    static let copy = "doc.on.doc"
    /// The companion's model, to download.
    static let download = "arrow.down.circle"
    /// The companion couldn't reply.
    static let replyFailed = "exclamationmark.bubble"
    /// The companion at work: thinking, or before its first words.
    static let working = "ellipsis"
    /// A reply still being written.
    static let writing = "circle.fill"
    /// What it thought before replying.
    static let thought = "lightbulb"
    /// An instruction it added to the writer's.
    static let addedInstruction = "text.badge.plus"
    /// Delete, with iOS's delete role.
    static let delete = "trash"
    /// A kind's fields.
    static let fields = "list.bullet.rectangle"
    /// A new name for something.
    static let rename = "pencil"
    /// A page's own conversation, opened from the page.
    static let talk = "bubble.left"
    /// The sidebar shown, folded, where it's a screen of its own: iOS's own sidebar symbol, as
    /// unfolded and in Claude's app (Kevin, 2026-11-30: "a more indicative sidebar button rather
    /// than a back button").
    static let sidebar = "sidebar.left"
    /// Pages, the gallery of his pages (a row in the sidebar).
    static let pages = "books.vertical"
    /// A page beside the conversation opened in the conversation's place.
    static let expand = "arrow.up.backward.and.arrow.down.forward"
    /// A new conversation.
    static let newConversation = "square.and.pencil"
    /// A new page.
    static let newPage = "doc.badge.plus"
    /// Connections, the web of his world.
    static let connections = "point.3.connected.trianglepath.dotted"
    /// Looking things up on Wikipedia.
    static let lookUp = "globe"
    /// Changes, what his words did, over time.
    static let changes = "clock.arrow.circlepath"
    /// His instructions for the companion.
    static let instructions = "text.document"
    /// The page in view, going with his message; and left out of it.
    static let withMessage = "eye"
    static let leftOut = "eye.slash"
    /// Taking a deleted page back.
    static let recover = "arrow.uturn.backward"
    /// A kind for a page that has none.
    static let kind = "square.text.square"
}
