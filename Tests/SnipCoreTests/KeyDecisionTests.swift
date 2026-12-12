import XCTest
@testable import SnipCore

final class KeyDecisionTests: XCTestCase {
    private func ctx(finder: Bool = true, editing: Bool = false, empty: Bool = false) -> KeyContext {
        KeyContext(frontmostIsFinder: finder, isEditingText: editing, shelfIsEmpty: empty)
    }

    func testNothingHappensOutsideFinder() {
        for shortcut in [Shortcut.cut, .copy, .paste] {
            XCTAssertEqual(decide(shortcut, ctx(finder: false)), .passThrough)
            XCTAssertEqual(decide(shortcut, ctx(finder: false, empty: true)), .passThrough)
        }
    }

    func testCut() {
        XCTAssertEqual(decide(.cut, ctx(empty: true)), .swallowAndCut)
        XCTAssertEqual(decide(.cut, ctx(empty: false)), .swallowAndCut)
        XCTAssertEqual(decide(.cut, ctx(editing: true)), .passThrough)
    }

    func testPaste() {
        XCTAssertEqual(decide(.paste, ctx(empty: true)), .passThrough)
        XCTAssertEqual(decide(.paste, ctx(editing: true, empty: false)), .passThrough)
        XCTAssertEqual(decide(.paste, ctx(empty: false)), .swallowAndPaste)
    }

    func testCopy() {
        XCTAssertEqual(decide(.copy, ctx(empty: false)), .clearShelfAndPassThrough)
        XCTAssertEqual(decide(.copy, ctx(empty: true)), .passThrough)
        XCTAssertEqual(decide(.copy, ctx(editing: true, empty: false)), .passThrough)
    }

    func testOtherAppPasteCancelsCutOnlyWhenEnabledAndShelfHasFiles() {
        func other(cancel: Bool, empty: Bool) -> KeyContext {
            KeyContext(frontmostIsFinder: false, isEditingText: false, shelfIsEmpty: empty, otherAppsCancelCut: cancel)
        }
        XCTAssertEqual(decide(.paste, other(cancel: true, empty: false)), .clearShelfKeepClipboard)
        XCTAssertEqual(decide(.paste, other(cancel: true, empty: true)), .passThrough)
        XCTAssertEqual(decide(.paste, other(cancel: false, empty: false)), .passThrough)
        XCTAssertEqual(decide(.cut, other(cancel: true, empty: false)), .passThrough)
        XCTAssertEqual(decide(.copy, other(cancel: true, empty: false)), .passThrough)
    }
}
