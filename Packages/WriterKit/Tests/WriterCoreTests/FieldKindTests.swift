import XCTest
@testable import WriterCore

/// A fact is changed where it stands, read or edited: a typed one takes the keyboard, any other
/// its own control (Kevin, 2026-11-29: "It's also not immediately evident how to edit these
/// fields, at least the ones with a link").
final class FieldKindTests: XCTestCase {
    func testOnlyWordsAndNumbersAreTyped() {
        let typed = FieldDefinition.Kind.allCases.filter(\.isTyped)
        XCTAssertEqual(typed, [.text, .longText, .number])
    }

    func testAPageADateAChoiceAndAYesOrNoHaveControlsOfTheirOwn() {
        for kind in [FieldDefinition.Kind.page, .date, .choice, .toggle] {
            XCTAssertFalse(kind.isTyped, "\(kind)")
        }
    }
}
