import UIKit

/// A choice in a question asked with `ask(_:_:from:done:)`.
struct Choice {
    let title: String
    var destructive = false
    let act: () -> Void
}

extension UIViewController {
    /// iOS's action sheet, growing out of what asked it: a swiped row's button, held open until
    /// it's answered (`done`, a swipe action's: true once a choice is taken), or a row. As
    /// Messages asks of a conversation swiped away (docs/design.md, Questions).
    func ask(_ message: String?, _ choices: [Choice], from anchor: UIView, done: ((Bool) -> Void)? = nil) {
        let sheet = UIAlertController(title: nil, message: message, preferredStyle: .actionSheet)
        for choice in choices {
            sheet.addAction(UIAlertAction(title: choice.title, style: choice.destructive ? .destructive : .default) { _ in
                done?(true)
                choice.act()
            })
        }
        sheet.addAction(UIAlertAction(title: String(localized: "Cancel"), style: .cancel) { _ in done?(false) })
        sheet.popoverPresentationController?.sourceView = anchor
        sheet.popoverPresentationController?.sourceRect = anchor.bounds
        present(sheet, animated: true)
    }
}
