import SwiftUI
import UIKit
import WriterCore
import FocusLayout

/// Focus mode: one paragraph per page, set as large as the page allows and
/// centred on it. The page ends at `keyboardLayoutGuide`, the system's exact
/// keyboard position, so there is nothing to estimate and nothing scrolls.
///
/// Everything but the writing hides (the paragraph dots dim) while you write:
/// tapping anywhere brings the controls back (`showsControls`); typing, or a
/// few seconds, hides them again.
struct FocusEditor: UIViewControllerRepresentable {
    @Environment(Library.self) private var library
    @Binding var showsControls: Bool
    /// How much of the page lies outside the display's safe area at each edge: the page takes
    /// the whole display, and what's drawn over it (`FocusScreen`'s controls) keeps clear.
    @Binding var outside: EdgeInsets

    func makeUIViewController(context: Context) -> FocusViewController {
        let vc = FocusViewController(library: library)
        // Animated here so only the controls fade, not the whole page's layout.
        vc.onControlsChange = { shown in withAnimation(.easeInOut(duration: 0.25)) { showsControls = shown } }
        vc.onOutsideChange = { outside = $0 }
        return vc
    }
    func updateUIViewController(_ vc: FocusViewController, context: Context) {
        vc.setControls(visible: showsControls)
        vc.showChanges()
    }
}

/// Text view that reports Backspace at the very start (to merge paragraphs),
/// and cuts the caret off at the bottom of the page (`caretBottom`).
final class FocusTextView: PlainPasteTextView {
    var onBackspaceAtStart: (() -> Void)?
    var caretBottom = CGFloat.greatestFiniteMagnitude

    override func deleteBackward() {
        if selectedRange == NSRange(location: 0, length: 0) { onBackspaceAtStart?(); return }
        super.deleteBackward()
    }

    override func caretRect(for position: UITextPosition) -> CGRect {
        var r = super.caretRect(for: position)
        r.size.height = max(0, min(r.maxY, caretBottom) - r.minY)
        return r
    }
}
