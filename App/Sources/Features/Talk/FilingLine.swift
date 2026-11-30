import SwiftUI
import Guardrails
import WriterCore

/// One thing filing did, as a line in the conversation: a page made, a type
/// given, or a field filled; each undone on its own.
struct FilingLine: Hashable {
    var action: FilingRecord.Entry
    var page: String
    /// The type given, or the field filled: the app's labels, in San Francisco.
    var label: String? = nil
    /// The value filed, or the page text filed (quoted): the author's words, in New York.
    var words: String? = nil
    /// The value a corrected field had.
    var was: String? = nil
    /// A new page's type.
    var type: String? = nil
    var isNew: Bool { if case .created = action { true } else { false } }

    /// "Field: value (was old)", the type given, or the page text filed; nil for a new page or a rename.
    var detail: String? {
        let words = words.map { $0 + (was.map { " (was \($0))" } ?? "") }
        return switch (label, words) {
        case let (label?, words?): "\(label): \(words)"
        case (let label?, nil): label
        case (nil, let words?): words
        case (nil, nil): nil
        }
    }
}
