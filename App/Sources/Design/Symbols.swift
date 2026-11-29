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
    /// Done: the keyboard away, and the page read again.
    static let done = "checkmark"
    /// A name's own page, opened from it.
    static let open = "arrow.up.right"
    /// Delete, with iOS's delete role.
    static let delete = "trash"
    /// A kind's fields.
    static let fields = "list.bullet.rectangle"
    /// A new name for something.
    static let rename = "pencil"
    /// A kind for a page that has none.
    static let kind = "square.text.square"
    /// A note that opens to show more (the companion's thought), and the same one open.
    static let opens = "chevron.forward"
    static let opened = "chevron.down"
}
