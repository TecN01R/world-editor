import SwiftUI
import UIKit
import DesignTokens
import WriterCore

/// The sidebar's list while nothing is searched for: Pages, Connections, Recently Deleted (while
/// something's in it), then his conversations. It's UIKit's list, as Messages' is, so a swiped
/// conversation stays open while its Delete is asked, the question growing out of the red button
/// (Kevin, 2026-12-03, with Messages beside it: "I want my dialog and list to behave like
/// iMessage"). SwiftUI's list closes a swipe the moment its button is tapped, and a question asked
/// from it went with the row or came late.
struct SidebarList: UIViewControllerRepresentable {
    /// A conversation's row: the name he gave it, or else his first words; when it was last added to.
    struct Row: Hashable {
        var id: UUID
        var title: String
        var lastActive: Date?
    }

    var conversations: [Row]
    var recentlyDeleted: Bool
    /// What's open, marked unfolded; folded, the list is a screen of its own and marks nothing.
    var chosen: Navigation.Space?
    var folded: Bool
    var choose: (Navigation.Space) -> Void
    var openRecentlyDeleted: () -> Void
    var rename: (UUID) -> Void
    var delete: (UUID) -> Void

    func makeUIViewController(context: Context) -> Controller { Controller(list: self) }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.list = self
        controller.show()
    }

    enum Section: Hashable { case places, conversations }
    enum Item: Hashable {
        case space(Navigation.Space)
        case recentlyDeleted
    }

    final class Controller: UIViewController, UICollectionViewDelegate {
        var list: SidebarList
        private var collection: UICollectionView!
        private var source: UICollectionViewDiffableDataSource<Section, Item>!
        /// The rows as last shown, to redraw only those that changed.
        private var shown: [UUID: Row] = [:]

        init(list: SidebarList) {
            self.list = list
            super.init(nibName: nil, bundle: nil)
        }

        required init?(coder: NSCoder) { fatalError("not from a storyboard") }

        override func viewDidLoad() {
            super.viewDidLoad()
            let layout = UICollectionViewCompositionalLayout { [weak self] section, environment in
                var configuration = UICollectionLayoutListConfiguration(appearance: .sidebar)
                // Nothing painted of its own: the column's shows through, Liquid Glass unfolded and
                // the screen's own background folded, as under SwiftUI's sidebar list. (UIKit's
                // sidebar list paints a flat grey: Kevin, 2026-12-03, "Doesn't look Liquid Glass
                // anymore".)
                configuration.backgroundColor = .clear
                configuration.headerMode = section == 1 ? .supplementary : .none
                configuration.trailingSwipeActionsConfigurationProvider = { self?.swipe(at: $0) }
                return .list(using: configuration, layoutEnvironment: environment)
            }
            collection = UICollectionView(frame: view.bounds, collectionViewLayout: layout)
            collection.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            collection.delegate = self
            // No frosted band at its foot under the search field over the keyboard, as Messages'
            // sidebar has none (Kevin's screenshots of both, 2026-12-01: "ours draws a strange
            // blur behind it in the drawer").
            collection.bottomEdgeEffect.isHidden = true
            view.addSubview(collection)

            let cell = UICollectionView.CellRegistration<UICollectionViewListCell, Item> { [weak self] cell, _, item in
                self?.configure(cell, for: item)
            }
            let header = UICollectionView.SupplementaryRegistration<UICollectionViewListCell>(
                elementKind: UICollectionView.elementKindSectionHeader) { header, _, _ in
                var content = UIListContentConfiguration.sidebarHeader()
                content.text = String(localized: "Conversations")
                header.contentConfiguration = content
            }
            source = UICollectionViewDiffableDataSource(collectionView: collection) { collection, path, item in
                collection.dequeueConfiguredReusableCell(using: cell, for: path, item: item)
            }
            source.supplementaryViewProvider = { collection, kind, path in
                collection.dequeueConfiguredReusableSupplementary(using: header, for: path)
            }
            show()
        }

        /// Puts the rows in step with `list`, and marks what's open.
        func show() {
            guard let source else { return }
            var snapshot = NSDiffableDataSourceSnapshot<Section, Item>()
            snapshot.appendSections([.places, .conversations])
            snapshot.appendItems([.space(.pages), .space(.connections)] + (list.recentlyDeleted ? [.recentlyDeleted] : []),
                                 toSection: .places)
            snapshot.appendItems(list.conversations.map { .space(.conversation($0.id)) }, toSection: .conversations)
            let changed = list.conversations.filter { shown[$0.id] != nil && shown[$0.id] != $0 }
            snapshot.reconfigureItems(changed.map { .space(.conversation($0.id)) })
            shown = Dictionary(list.conversations.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            source.apply(snapshot, animatingDifferences: view.window != nil)
            mark()
        }

        /// Unfolded, the row of what's open is chosen, and only that one.
        private func mark() {
            let open = list.folded ? nil : list.chosen.flatMap { source.indexPath(for: .space($0)) }
            for path in collection.indexPathsForSelectedItems ?? [] where path != open {
                collection.deselectItem(at: path, animated: false)
            }
            if let open, collection.indexPathsForSelectedItems?.contains(open) != true {
                collection.selectItem(at: open, animated: false, scrollPosition: [])
            }
        }

        private func configure(_ cell: UICollectionViewListCell, for item: Item) {
            var content = UIListContentConfiguration.sidebarCell()
            switch item {
            case .space(.pages):
                content.text = String(localized: "Pages")
                content.image = UIImage(systemName: Symbols.pages)
            case .space(.connections):
                content.text = String(localized: "Connections")
                content.image = UIImage(systemName: Symbols.connections)
            case .recentlyDeleted:
                content.text = String(localized: "Recently Deleted")
                content.image = UIImage(systemName: Symbols.delete)
            case .space(.conversation(let id)):
                let row = shown[id] ?? list.conversations.first { $0.id == id }
                content = UIListContentConfiguration.sidebarSubtitleCell()
                content.text = Typeset.printed(row?.title ?? String(localized: "New Conversation"))
                content.textProperties.numberOfLines = 1
                content.secondaryText = row?.lastActive?.formatted(.relative(presentation: .named))
            }
            cell.contentConfiguration = content
        }

        // MARK: Choosing

        func collectionView(_ collectionView: UICollectionView, didSelectItemAt path: IndexPath) {
            switch source.itemIdentifier(for: path) {
            case .space(let space)?: list.choose(space)
            case .recentlyDeleted?: list.openRecentlyDeleted()
            case nil: break
            }
            mark()
        }

        // MARK: Rename and Delete

        private func conversation(at path: IndexPath) -> UUID? {
            if case .space(.conversation(let id))? = source.itemIdentifier(for: path) { return id }
            return nil
        }

        /// Swiped: Delete, which holds the row open while it asks, as Messages' does.
        private func swipe(at path: IndexPath) -> UISwipeActionsConfiguration? {
            guard let id = conversation(at: path) else { return nil }
            let delete = UIContextualAction(style: .destructive, title: String(localized: "Delete")) { [weak self] _, button, done in
                self?.ask(deleting: id, from: button, done: done)
            }
            delete.image = UIImage(systemName: Symbols.delete)
            return UISwipeActionsConfiguration(actions: [delete])
        }

        func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemsAt paths: [IndexPath],
                            point: CGPoint) -> UIContextMenuConfiguration? {
            guard paths.count == 1, let id = conversation(at: paths[0]) else { return nil }
            return UIContextMenuConfiguration(actionProvider: { [weak self] _ in
                UIMenu(children: [
                    UIAction(title: String(localized: "Rename\u{2026}"), image: UIImage(systemName: Symbols.rename)) { _ in
                        self?.list.rename(id)
                    },
                    UIAction(title: String(localized: "Delete\u{2026}"), image: UIImage(systemName: Symbols.delete),
                             attributes: .destructive) { _ in
                        guard let self, let path = self.source.indexPath(for: .space(.conversation(id))),
                              let row = self.collection.cellForItem(at: path) else { return }
                        self.ask(deleting: id, from: row)
                    },
                ])
            })
        }

        /// Asked first: it can't be got back.
        private func ask(deleting id: UUID, from anchor: UIView, done: ((Bool) -> Void)? = nil) {
            ask(String(localized: "It can\u{2019}t be got back. What it put into your pages stays in them."),
                [Choice(title: String(localized: "Delete Conversation"), destructive: true) { [weak self] in self?.list.delete(id) }],
                from: anchor, done: done)
        }
    }
}
