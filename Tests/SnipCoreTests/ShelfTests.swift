import XCTest
@testable import SnipCore

@MainActor
final class ShelfTests: XCTestCase {
    var dir: URL!

    override func setUp() {
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("snip-shelf-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: dir)
    }

    private var storeURL: URL { dir.appendingPathComponent("shelf.json") }
    private func makeShelf() -> Shelf { Shelf(store: ShelfStore(fileURL: storeURL)) }
    private func url(_ name: String) -> URL { dir.appendingPathComponent(name) }

    private func touch(_ name: String) -> URL {
        let u = url(name)
        FileManager.default.createFile(atPath: u.path, contents: Data("x".utf8))
        return u
    }

    func testReplaceSwapsItems() {
        let shelf = makeShelf()
        shelf.replace(with: [url("a"), url("b")])
        shelf.replace(with: [url("c")])
        XCTAssertEqual(shelf.items.map(\.url), [url("c")])
    }

    func testReplaceDropsDuplicatesKeepingOrder() {
        let shelf = makeShelf()
        shelf.replace(with: [url("a"), url("a"), url("b")])
        XCTAssertEqual(shelf.items.map(\.url), [url("a"), url("b")])
    }

    func testPersistsAcrossInstances() {
        makeShelf().replace(with: [url("a"), url("b")])
        XCTAssertEqual(makeShelf().items.map(\.url.path), [url("a").path, url("b").path])
    }

    func testPruneDropsMissingFiles() {
        let a = touch("a")
        let shelf = makeShelf()
        shelf.replace(with: [a, url("b")])
        shelf.prune()
        XCTAssertEqual(shelf.items.map(\.url), [a])
    }

    func testCorruptStoreLoadsEmpty() throws {
        try Data("not json".utf8).write(to: storeURL)
        XCTAssertEqual(ShelfStore(fileURL: storeURL).load(), [])
        XCTAssertTrue(makeShelf().items.isEmpty)
    }

    func testPreviewCapsRows() {
        let shelf = makeShelf()
        shelf.replace(with: (0..<300).map { url("f\($0)") })
        let big = shelf.preview(limit: 5)
        XCTAssertEqual(big.shown.count, 5)
        XCTAssertEqual(big.hidden, 295)

        shelf.replace(with: [url("a"), url("b"), url("c")])
        let small = shelf.preview(limit: 5)
        XCTAssertEqual(small.shown.count, 3)
        XCTAssertEqual(small.hidden, 0)
    }

    func testClearEmptiesAndPersists() {
        let shelf = makeShelf()
        shelf.replace(with: [url("a")])
        shelf.clear()
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertTrue(makeShelf().items.isEmpty)
    }
}
