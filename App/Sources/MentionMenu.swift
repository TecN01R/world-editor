import UIKit

/// Pages to link while typing `@`, in a popover at the caret, as Apple Notes
/// shows for `>>`: this page first, then the rest, each with its kind where it
/// has one, and "Create page" when nothing matches by name. The keyboard stays
/// up and typing carries on; the text view keeps the caret. The page says where
/// the popover goes, how big it is and which way its arrow points (`PageEditor`),
/// so it stays in the page's own leaf and clear of the bar over the keyboard.
final class MentionMenu: UITableViewController, UIPopoverPresentationControllerDelegate {
    struct Item {
        let title: String
        /// The page's kind ("Character"), beside its name.
        var kind: String? = nil
        var creates = false
        /// For "Create page", the name typed after @, shown in New York.
        var creating: String? = nil
        let action: () -> Void
    }

    /// The current page, then the others.
    var sections: [[Item]] = [] {
        didSet { tableView.reloadData() }
    }

    /// How tall the list is with its rows showing, up to six of them, and the line between
    /// this page and the others.
    var fullHeight: CGFloat {
        let rows = sections.reduce(0) { $0 + $1.count }
        return CGFloat(min(rows, 6)) * rowHeight + CGFloat(max(sections.count - 1, 0))
    }

    /// The least of the list worth showing: two rows, or the one there is.
    var leastHeight: CGFloat { min(fullHeight, 2 * rowHeight) }

    /// How tall the list is where it has `room` points: all of `fullHeight` where that fits,
    /// else as many whole rows as do, so none is cut through; in less than a row, what there is.
    func height(within room: CGFloat) -> CGFloat {
        guard fullHeight > room else { return fullHeight }
        let rows = (room / rowHeight).rounded(.down)
        return rows >= 1 ? rows * rowHeight : room
    }

    /// The room a popover's arrow takes between the caret and the list, in points.
    static let arrow: CGFloat = 13

    /// A row as iOS's list sets it at the default text size (measured on the Duo's simulator,
    /// iOS 27.2: 52 pt), growing with the text size.
    private var rowHeight: CGFloat { UIFontMetrics.default.scaledValue(for: 52, compatibleWith: traitCollection) }

    init() {
        super.init(style: .plain)
        modalPresentationStyle = .popover
        popoverPresentationController?.delegate = self
        // Its arrow at the caret (Kevin, 2026-11-22). The page says which side of the caret's
        // line it lies on, and keeps it in its own leaf (`PageEditor`'s `placeMentionMenu`).
        popoverPresentationController?.permittedArrowDirections = [.up, .down]
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.backgroundColor = .clear   // the popover's own glass
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = rowHeight
        tableView.separatorStyle = .none   // one line only, under this page
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "page")
    }

    /// A popover on iPhone too, as in Notes, never a sheet.
    func adaptivePresentationStyle(for controller: UIPresentationController,
                                   traitCollection: UITraitCollection) -> UIModalPresentationStyle { .none }

    override func numberOfSections(in tableView: UITableView) -> Int { sections.count }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { sections[section].count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let item = sections[indexPath.section][indexPath.row]
        let cell = tableView.dequeueReusableCell(withIdentifier: "page", for: indexPath)
        var content = UIListContentConfiguration.valueCell()
        // A page's name is the user's (New York); "Create page" is the app's.
        content.textProperties.font = item.creates ? .preferredFont(forTextStyle: .body) : .authored(.body)
        if let name = item.creating {
            let text = NSMutableAttributedString(string: "Create page \u{201C}", attributes: [.font: UIFont.preferredFont(forTextStyle: .body)])
            text.append(NSAttributedString(string: name, attributes: [.font: UIFont.authored(.body)]))
            text.append(NSAttributedString(string: "\u{201D}", attributes: [.font: UIFont.preferredFont(forTextStyle: .body)]))
            content.attributedText = text
        } else {
            content.text = item.title
        }
        // The kind is the app's label, as on the page itself.
        content.secondaryText = item.kind
        content.secondaryTextProperties.font = Role.label.font
        content.secondaryTextProperties.color = Role.label.color
        content.image = item.creates ? UIImage(systemName: "plus.circle") : nil
        content.imageProperties.tintColor = .label
        cell.contentConfiguration = content
        cell.backgroundColor = .clear
        cell.accessibilityLabel = item.creates ? item.title : "Link to \(item.title)"
        return cell
    }

    override func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat {
        section < sections.count - 1 ? 1 : 0
    }

    override func tableView(_ tableView: UITableView, viewForFooterInSection section: Int) -> UIView? {
        guard section < sections.count - 1 else { return nil }
        let line = UIView()
        line.backgroundColor = .separator
        return line
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        sections[indexPath.section][indexPath.row].action()
    }
}
