import XCTest
@testable import SnipCore

final class FileMoverTests: XCTestCase {
    var root: URL!
    var src: URL!
    var dst: URL!
    let fm = FileManager.default
    let mover = FileMover()

    override func setUpWithError() throws {
        root = fm.temporaryDirectory.appendingPathComponent("snip-mover-\(UUID().uuidString)")
        src = root.appendingPathComponent("src")
        dst = root.appendingPathComponent("dst")
        try fm.createDirectory(at: src, withIntermediateDirectories: true)
        try fm.createDirectory(at: dst, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dst.path)
        try? fm.removeItem(at: root)
    }

    @discardableResult
    private func touch(_ name: String, in dir: URL, content: String = "x") -> URL {
        let u = dir.appendingPathComponent(name)
        fm.createFile(atPath: u.path, contents: Data(content.utf8))
        return u
    }

    private func exists(_ u: URL) -> Bool { fm.fileExists(atPath: u.path) }

    /// Records how often the resolver was asked.
    private final class Asked { var names: [String] = [] }

    private func resolver(_ choice: ClashChoice, _ asked: Asked = Asked()) -> ClashResolver {
        return { name in
            asked.names.append(name)
            return choice
        }
    }

    func testMovesFileAndRemovesSource() async {
        let file = touch("photo.png", in: src)
        let asked = Asked()
        let out = await mover.move([file], into: dst, resolve: resolver(.keepBoth, asked))
        XCTAssertEqual(out.moved.count, 1)
        XCTAssertFalse(exists(file))
        XCTAssertTrue(exists(dst.appendingPathComponent("photo.png")))
        XCTAssertTrue(asked.names.isEmpty)
    }

    func testUniqueURLAddsNumberBeforeExtension() {
        touch("photo.png", in: dst)
        XCTAssertEqual(mover.uniqueURL(for: "photo.png", in: dst).lastPathComponent, "photo 2.png")

        touch("photo 2.png", in: dst)
        XCTAssertEqual(mover.uniqueURL(for: "photo.png", in: dst).lastPathComponent, "photo 3.png")

        touch("notes", in: dst)
        XCTAssertEqual(mover.uniqueURL(for: "notes", in: dst).lastPathComponent, "notes 2")

        touch(".env", in: dst)
        XCTAssertEqual(mover.uniqueURL(for: ".env", in: dst).lastPathComponent, ".env 2")
    }

    func testKeepBothRenames() async {
        let file = touch("photo.png", in: src, content: "new")
        touch("photo.png", in: dst, content: "old")
        let out = await mover.move([file], into: dst, resolve: resolver(.keepBoth))
        XCTAssertEqual(out.moved[0].to.lastPathComponent, "photo 2.png")
        XCTAssertEqual(try? String(contentsOf: dst.appendingPathComponent("photo.png"), encoding: .utf8), "old")
        XCTAssertEqual(try? String(contentsOf: dst.appendingPathComponent("photo 2.png"), encoding: .utf8), "new")
    }

    func testReplaceTrashesExisting() async {
        let file = touch("photo.png", in: src, content: "new")
        touch("photo.png", in: dst, content: "old")
        let out = await mover.move([file], into: dst, resolve: resolver(.replace))
        XCTAssertEqual(try? String(contentsOf: dst.appendingPathComponent("photo.png"), encoding: .utf8), "new")
        let trashed = out.moved[0].trashedExisting
        XCTAssertNotNil(trashed)
        if let trashed {
            XCTAssertTrue(exists(trashed))
            try? fm.removeItem(at: trashed)   // don't leave test files in the user's Trash
        }
    }

    func testSkipLeavesSource() async {
        let file = touch("photo.png", in: src)
        touch("photo.png", in: dst)
        let out = await mover.move([file], into: dst, resolve: resolver(.skip))
        XCTAssertEqual(out.skipped, [file])
        XCTAssertTrue(exists(file))
        XCTAssertTrue(out.moved.isEmpty)
    }

    func testSameNameInOneBatch() async throws {
        let a = root.appendingPathComponent("a")
        let b = root.appendingPathComponent("b")
        try fm.createDirectory(at: a, withIntermediateDirectories: true)
        try fm.createDirectory(at: b, withIntermediateDirectories: true)
        let first = touch("x.txt", in: a)
        let second = touch("x.txt", in: b)
        let out = await mover.move([first, second], into: dst, resolve: resolver(.keepBoth))
        XCTAssertEqual(out.moved.count, 2)
        XCTAssertTrue(exists(dst.appendingPathComponent("x.txt")))
        XCTAssertTrue(exists(dst.appendingPathComponent("x 2.txt")))
    }

    func testPasteIntoSameFolderIsNoOp() async {
        let file = touch("photo.png", in: dst)
        let asked = Asked()
        let out = await mover.move([file], into: dst, resolve: resolver(.keepBoth, asked))
        XCTAssertEqual(out.skipped, [file])
        XCTAssertTrue(asked.names.isEmpty)
        XCTAssertFalse(exists(dst.appendingPathComponent("photo 2.png")))
        XCTAssertTrue(exists(file))
    }

    func testMissingSourceIsSkipped() async {
        let gone = src.appendingPathComponent("gone.txt")
        let out = await mover.move([gone], into: dst, resolve: resolver(.keepBoth))
        XCTAssertEqual(out.skipped, [gone])
        XCTAssertTrue(out.moved.isEmpty)
        XCTAssertTrue(out.failed.isEmpty)
    }

    func testFolderIntoItselfFails() async throws {
        let folder = src.appendingPathComponent("D")
        let inner = folder.appendingPathComponent("sub")
        try fm.createDirectory(at: inner, withIntermediateDirectories: true)
        let out = await mover.move([folder], into: inner, resolve: resolver(.keepBoth))
        XCTAssertEqual(out.failed.first?.url, folder)
        XCTAssertTrue(exists(folder))
        XCTAssertTrue(exists(inner))
    }

    func testReadOnlyDestinationFails() async throws {
        let file = touch("photo.png", in: src)
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dst.path)
        let out = await mover.move([file], into: dst, resolve: resolver(.keepBoth))
        XCTAssertEqual(out.failed.first?.url, file)
        XCTAssertTrue(exists(file))
    }

    func testUndoMovesBack() async {
        let file = touch("photo.png", in: src)
        let out = await mover.move([file], into: dst, resolve: resolver(.keepBoth))
        let failed = mover.undo(out.moved)
        XCTAssertTrue(failed.isEmpty)
        XCTAssertTrue(exists(file))
        XCTAssertFalse(exists(dst.appendingPathComponent("photo.png")))
    }

    func testUndoAfterReplaceRestoresTrashedOriginal() async {
        let file = touch("photo.png", in: src, content: "new")
        touch("photo.png", in: dst, content: "old")
        let out = await mover.move([file], into: dst, resolve: resolver(.replace))
        let failed = mover.undo(out.moved)
        XCTAssertTrue(failed.isEmpty)
        XCTAssertEqual(try? String(contentsOf: file, encoding: .utf8), "new")
        XCTAssertEqual(try? String(contentsOf: dst.appendingPathComponent("photo.png"), encoding: .utf8), "old")
    }

    func testUniqueURLNumbersFoldersAndTarGzSensibly() throws {
        try fm.createDirectory(at: dst.appendingPathComponent("My.Folder"), withIntermediateDirectories: true)
        XCTAssertEqual(mover.uniqueURL(for: "My.Folder", in: dst, isDirectory: true).lastPathComponent, "My.Folder 2")

        touch("a.tar.gz", in: dst)
        XCTAssertEqual(mover.uniqueURL(for: "a.tar.gz", in: dst).lastPathComponent, "a 2.tar.gz")
    }

    func testSkipIsReportedAsDeclined() async {
        let file = touch("photo.png", in: src)
        touch("photo.png", in: dst)
        let out = await mover.move([file], into: dst, resolve: resolver(.skip))
        XCTAssertEqual(out.declined, [file])
    }
}
