/// The app's symbols, one to a meaning (docs/design.md, Type): SF Symbols, outline, one colour.
/// A screen names what it means; only here is that a symbol's name.
enum Symbols {
    /// Back, at a screen's head.
    static let back = "chevron.backward"
    /// A name that opens a menu.
    static let menu = "chevron.down"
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
    /// Delete, with iOS's delete role.
    static let delete = "trash"
    /// A kind's fields.
    static let fields = "list.bullet.rectangle"
    /// A new name for something.
    static let rename = "pencil"
    /// The two leaves (`ColumnBar`).
    static let talk = "bubble.left"
    static let world = "book"
    /// All his pages (the drawer from the left).
    static let pages = "books.vertical"
    /// The world's conversations, and a new one.
    static let conversations = "bubble.left.and.bubble.right"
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
    /// Choosing several rows of a drawer, to delete them together; a row chosen, and not.
    static let select = "checkmark.circle"
    static let chosen = "checkmark.circle.fill"
    static let notChosen = "circle"
    /// Taking a deleted page back.
    static let recover = "arrow.uturn.backward"
    /// A kind for a page that has none.
    static let kind = "square.text.square"
    /// A note that opens to show more (the companion's thought), and the same one open.
    static let opens = "chevron.forward"
    static let opened = "chevron.down"
}
