import SwiftUI
import UIKit
import DesignTokens
import WriterCore

/// Recently Deleted (docs/design.md, Pages and a page), opened from the sidebar: the pages he
/// deleted, newest first, each kept for 30 days. Tapping one offers to recover it or delete it
/// now, and so do holding it and swiping it.
struct RecentlyDeleted: View {
    @Environment(Library.self) private var library
    @Environment(Navigator.self) private var navigator

    var body: some View {
        Rows(pages: pages, recover: { library.recover($0) }, delete: { library.deleteForGood($0) })
            .ignoresSafeArea()
            .contentsList()
            .navigationTitle("Recently Deleted")
            // The last of them recovered or gone: nothing to stay for, so back the way he came.
            .onChange(of: library.recentlyDeleted.isEmpty, initial: true) { _, empty in
                if empty, navigator.path.last == .recentlyDeleted { navigator.back() }
            }
    }

    private var pages: [Rows.Page] {
        library.recentlyDeleted.map { .init(id: $0.id, name: Typeset.printed($0.displayTitle), days: $0.daysLeft() ?? 0) }
    }

    /// UIKit's list, as the sidebar's (`SidebarList`): a swiped row stays open while its Delete
    /// Now is asked, the question growing out of the red button, as Messages asks.
    private struct Rows: UIViewControllerRepresentable {
        struct Page: Hashable {
            var id: UUID
            var name: String
            var days: Int
        }

        var pages: [Page]
        var recover: (UUID) -> Void
        var delete: (UUID) -> Void

        func makeUIViewController(context: Context) -> Controller { Controller(rows: self) }

        func updateUIViewController(_ controller: Controller, context: Context) {
            controller.rows = self
            controller.show()
        }

        enum Item: Hashable {
            case page(UUID)
            case note
        }

        final class Controller: UIViewController, UICollectionViewDelegate {
            var rows: Rows
            private var collection: UICollectionView!
            private var source: UICollectionViewDiffableDataSource<Int, Item>!
            private var shown: [UUID: Page] = [:]

            init(rows: Rows) {
                self.rows = rows
                super.init(nibName: nil, bundle: nil)
            }

            required init?(coder: NSCoder) { fatalError("not from a storyboard") }

            override func viewDidLoad() {
                super.viewDidLoad()
                var configuration = UICollectionLayoutListConfiguration(appearance: .plain)
                configuration.showsSeparators = false
                configuration.backgroundColor = .clear
                configuration.trailingSwipeActionsConfigurationProvider = { [weak self] in self?.swipe(at: $0) }
                collection = UICollectionView(frame: view.bounds,
                                              collectionViewLayout: UICollectionViewCompositionalLayout.list(using: configuration))
                collection.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                collection.delegate = self
                view.addSubview(collection)

                let cell = UICollectionView.CellRegistration<UICollectionViewListCell, Item> { [weak self] cell, _, item in
                    guard let self else { return }
                    cell.backgroundConfiguration = .clear()
                    switch item {
                    case .page(let id):
                        let page = shown[id] ?? rows.pages.first { $0.id == id }
                        let days = page?.days ?? 0
                        cell.contentConfiguration = UIHostingConfiguration {
                            VStack(alignment: .leading, spacing: Spacing.tight) {
                                Text(page?.name ?? "").role(.name)
                                Text(days == 1 ? "1 day left" : "\(days) days left").role(.label)
                            }
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, minHeight: Sizing.minimumTarget, alignment: .leading)
                        }
                        .margins(.horizontal, Spacing.margin)
                        cell.accessibilityHint = String(localized: "Recover it, or delete it now")
                    case .note:
                        // A row as the pages are, not the list's footer: there are no rules here.
                        cell.contentConfiguration = UIHostingConfiguration {
                            Text("Pages are deleted for good after 30 days.").role(.body)
                        }
                        .margins(.horizontal, Spacing.margin)
                        .margins(.vertical, Spacing.inset)
                    }
                }
                source = UICollectionViewDiffableDataSource(collectionView: collection) { collection, path, item in
                    collection.dequeueConfiguredReusableCell(using: cell, for: path, item: item)
                }
                show()
            }

            func show() {
                guard let source else { return }
                var snapshot = NSDiffableDataSourceSnapshot<Int, Item>()
                snapshot.appendSections([0])
                snapshot.appendItems(rows.pages.map { .page($0.id) } + [.note])
                snapshot.reconfigureItems(rows.pages.filter { shown[$0.id] != nil && shown[$0.id] != $0 }.map { .page($0.id) })
                shown = Dictionary(rows.pages.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                source.apply(snapshot, animatingDifferences: view.window != nil)
            }

            private func page(at path: IndexPath) -> UUID? {
                if case .page(let id)? = source.itemIdentifier(for: path) { return id }
                return nil
            }

            func collectionView(_ collectionView: UICollectionView, shouldSelectItemAt path: IndexPath) -> Bool {
                page(at: path) != nil
            }

            /// Tapped: Recover or Delete Now, out of the row.
            func collectionView(_ collectionView: UICollectionView, didSelectItemAt path: IndexPath) {
                collectionView.deselectItem(at: path, animated: true)
                guard let id = page(at: path), let row = collectionView.cellForItem(at: path) else { return }
                ask(String(localized: "Deleting it now can\u{2019}t be undone."),
                    [recovering(id), deletingNow(id)], from: row)
            }

            /// Swiped: Delete Now, held open while it asks, and Recover at once.
            private func swipe(at path: IndexPath) -> UISwipeActionsConfiguration? {
                guard let id = page(at: path) else { return nil }
                let delete = UIContextualAction(style: .destructive, title: String(localized: "Delete Now")) { [weak self] _, button, done in
                    guard let self else { return done(false) }
                    ask(String(localized: "It can\u{2019}t be undone."), [deletingNow(id)], from: button, done: done)
                }
                delete.image = UIImage(systemName: Symbols.delete)
                let recover = UIContextualAction(style: .normal, title: String(localized: "Recover")) { [weak self] _, _, done in
                    done(true)
                    self?.rows.recover(id)
                }
                recover.image = UIImage(systemName: Symbols.recover)
                let actions = UISwipeActionsConfiguration(actions: [delete, recover])
                actions.performsFirstActionWithFullSwipe = false
                return actions
            }

            /// Held: the same two as swiped (Kevin, 2026-11-29: "there's no long press").
            func collectionView(_ collectionView: UICollectionView, contextMenuConfigurationForItemsAt paths: [IndexPath],
                                point: CGPoint) -> UIContextMenuConfiguration? {
                guard paths.count == 1, let id = page(at: paths[0]) else { return nil }
                return UIContextMenuConfiguration(actionProvider: { [weak self] _ in
                    UIMenu(children: [
                        UIAction(title: String(localized: "Recover"), image: UIImage(systemName: Symbols.recover)) { _ in
                            self?.rows.recover(id)
                        },
                        UIAction(title: String(localized: "Delete Now\u{2026}"), image: UIImage(systemName: Symbols.delete),
                                 attributes: .destructive) { _ in
                            guard let self, let path = self.source.indexPath(for: .page(id)),
                                  let row = self.collection.cellForItem(at: path) else { return }
                            self.ask(String(localized: "It can\u{2019}t be undone."), [self.deletingNow(id)], from: row)
                        },
                    ])
                })
            }

            private func recovering(_ id: UUID) -> Choice {
                Choice(title: String(localized: "Recover Page")) { [weak self] in self?.rows.recover(id) }
            }

            private func deletingNow(_ id: UUID) -> Choice {
                Choice(title: String(localized: "Delete Now"), destructive: true) { [weak self] in self?.rows.delete(id) }
            }
        }
    }
}
