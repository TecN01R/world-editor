import XCTest
@testable import DesignTokens

final class PageMetricsTests: XCTestCase {
    /// The gaps down and across a page.
    private let gaps = [
        PageMetrics.aboveTitle, PageMetrics.titleToKind, PageMetrics.kindToFacts,
        PageMetrics.factColumnSpacing, PageMetrics.aboveWriting, PageMetrics.beforeHeading,
        PageMetrics.afterHeading, PageMetrics.bottom, PageMetrics.factNameToValue, PageMetrics.factBlockInset,
    ]

    func testThePageIsTheSpecificationsNumbers() {
        XCTAssertEqual(gaps, [8, 8, 16, 16, 24, 32, 12, 32, 4, 12])
    }

    func testEveryGapIsAStepOfSpace() {
        for gap in gaps { XCTAssertTrue(ScaleTests.spacing.contains(gap), "\(gap)") }
    }

    func testARowOfFactsIsATouchTargetTall() {
        // Edited, its name and its value are each tapped. The rows' height parts them, so
        // nothing goes between.
        XCTAssertEqual(PageMetrics.factRowMinHeight, Sizing.minimumTarget)
        XCTAssertEqual(PageMetrics.factRowSpacing, 0)
    }

    func testAStackedFactIsOneBlock() throws {
        // Where its name and value don't fit side by side, the name stands over the value.
        let name = try XCTUnwrap(TextRole.ui.label.lineHeight)
        let value = try XCTUnwrap(TextRole.words.value.lineHeight)
        // The block, not each of its two lines, is the touch target: each line had a row of
        // its own, and a fact took 92 pt (164 at an accessibility text size).
        let block = 2 * PageMetrics.factBlockInset + name + PageMetrics.factNameToValue + value
        XCTAssertGreaterThanOrEqual(block, Sizing.minimumTarget)
        XCTAssertLessThan(block, 2 * PageMetrics.factRowMinHeight)
        // A name stands nearer its own value than the value of the fact above it.
        XCTAssertLessThan(PageMetrics.factNameToValue, 2 * PageMetrics.factBlockInset + PageMetrics.factRowSpacing)
        // It keeps the room a row keeps around its name's line, so a page of blocks starts and
        // ends where a page of rows does.
        XCTAssertEqual(PageMetrics.factBlockInset, (PageMetrics.factRowMinHeight - name) / 2)
    }

    func testTheKindsLineIsATouchTargetWithTheGapsAroundIt() throws {
        // Edited, the kind is a menu, touched from the title down to the facts: nothing moves
        // to make room for a finger.
        let line = try XCTUnwrap(TextRole.ui.label.lineHeight)
        XCTAssertGreaterThanOrEqual(PageMetrics.titleToKind + line + PageMetrics.kindToFacts, Sizing.minimumTarget)
    }

    func testAHeadingSitsCloserToItsOwnSection() {
        XCTAssertLessThan(PageMetrics.afterHeading, PageMetrics.beforeHeading)
    }
}
