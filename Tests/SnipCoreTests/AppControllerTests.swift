import XCTest
@testable import SnipCore

private final class FakeBridge: FinderBridge {
    var selectionResult: Result<[URL], Error> = .success([])
    var folder: URL
    init(folder: URL) { self.folder = folder }
    func selection() async throws -> [URL] { try selectionResult.get() }
    func frontWindowFolder() async throws -> URL { folder }
}

@MainActor
private final class FakePanel: ShelfPresenting {
    var changes = 0
    func shelfChanged() { changes += 1 }
}

@MainActor
private final class FakePrompter: ClashPrompting {
    var answer = ClashAnswer(choice: .keepBoth, dontAskAgain: false)
    var asked: [String] = []
    func ask(name: String) async -> ClashAnswer {
        asked.append(name)
        return answer
    }
}

@MainActor
final class AppControllerTests: XCTestCase {
    private let fm = FileManager.default
    private var root: URL!
    private var src: URL!
    private var dst: URL!
    private var suiteName: String!
    private var settings: AppSettings!
    private var shelf: Shelf!
    private var bridge: FakeBridge!
    private var panel: FakePanel!
    private var prompter: FakePrompter!
    private var controller: AppController!

    override func setUpWithError() throws {
        root = fm.temporaryDirectory.appendingPathComponent("snip-ctrl-\(UUID().uuidString)")
        src = root.appendingPathComponent("src")
        dst = root.appendingPathComponent("dst")
        try fm.createDirectory(at: src, withIntermediateDirectories: true)
        try fm.createDirectory(at: dst, withIntermediateDirectories: true)

        suiteName = "snip-test-\(UUID().uuidString)"
        settings = AppSettings(defaults: UserDefaults(suiteName: suiteName)!)
        shelf = Shelf(store: ShelfStore(fileURL: root.appendingPathComponent("shelf.json")))
        bridge = FakeBridge(folder: dst)
        panel = FakePanel()
        prompter = FakePrompter()
        controller = AppController(shelf: shelf, bridge: bridge, mover: FileMover(),
                                   panel: panel, prompter: prompter, settings: settings)
    }

    override func tearDown() {
        try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dst.path)
        try? fm.removeItem(at: root)
        UserDefaults(suiteName: suiteName)?.removePersistentDomain(forName: suiteName)
    }

    @discardableResult
    private func touch(_ name: String, in dir: URL, content: String = "x") -> URL {
        let u = dir.appendingPathComponent(name)
        fm.createFile(atPath: u.path, contents: Data(content.utf8))
        return u
    }

    private func exists(_ u: URL) -> Bool { fm.fileExists(atPath: u.path) }

    func testAskOnClashDefaultsTrueAndPersists() {
        let name = "snip-settings-\(UUID().uuidString)"
        defer { UserDefaults(suiteName: name)?.removePersistentDomain(forName: name) }
        let first = AppSettings(defaults: UserDefaults(suiteName: name)!)
        XCTAssertTrue(first.askOnClash)
        first.askOnClash = false
        XCTAssertFalse(AppSettings(defaults: UserDefaults(suiteName: name)!).askOnClash)
    }

    func testCutPutsSelectionOnShelf() async {
        let a = touch("a.txt", in: src), b = touch("b.txt", in: src)
        bridge.selectionResult = .success([a, b])
        await controller.handle(.swallowAndCut)
        XCTAssertEqual(shelf.items.map(\.url), [a, b])
        XCTAssertEqual(panel.changes, 1)
    }

    func testCutWithEmptySelectionLeavesShelfAlone() async {
        let a = touch("a.txt", in: src)
        shelf.replace(with: [a])
        bridge.selectionResult = .success([])
        await controller.handle(.swallowAndCut)
        XCTAssertEqual(shelf.items.map(\.url), [a])
        XCTAssertEqual(panel.changes, 0)
    }

    func testCutWhenFinderFailsLeavesShelfAlone() async {
        let a = touch("a.txt", in: src)
        shelf.replace(with: [a])
        bridge.selectionResult = .failure(FinderBridgeError.automationDenied)
        await controller.handle(.swallowAndCut)
        XCTAssertEqual(shelf.items.map(\.url), [a])
    }

    func testCutReportsAutomationDenied() async {
        var problems: [Problem] = []
        controller.onProblem = { problems.append($0) }
        bridge.selectionResult = .failure(FinderBridgeError.automationDenied)
        await controller.handle(.swallowAndCut)
        XCTAssertEqual(problems.count, 1)
        XCTAssertTrue(problems[0].needsAutomation)
    }

    func testCutWithEmptySelectionIsNotAProblem() async {
        var problems: [Problem] = []
        controller.onProblem = { problems.append($0) }
        bridge.selectionResult = .success([])
        await controller.handle(.swallowAndCut)
        XCTAssertTrue(problems.isEmpty)
    }

    func testPasteReportsFailedMoves() async throws {
        var problems: [Problem] = []
        controller.onProblem = { problems.append($0) }
        shelf.replace(with: [touch("a.txt", in: src)])
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dst.path)
        await controller.handle(.swallowAndPaste)
        XCTAssertEqual(problems.count, 1)
        XCTAssertFalse(problems[0].needsAutomation)
    }

    func testPasteMovesFilesAndClearsShelf() async {
        let a = touch("a.txt", in: src)
        shelf.replace(with: [a])
        await controller.handle(.swallowAndPaste)
        XCTAssertTrue(exists(dst.appendingPathComponent("a.txt")))
        XCTAssertFalse(exists(a))
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertTrue(controller.canUndo)
    }

    func testPasteWithEmptyShelfDoesNothing() async {
        await controller.handle(.swallowAndPaste)
        XCTAssertTrue(prompter.asked.isEmpty)
        XCTAssertFalse(controller.canUndo)
    }

    func testPasteKeepsFailedItemsOnShelf() async throws {
        let a = touch("a.txt", in: src)
        shelf.replace(with: [a])
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dst.path)
        await controller.handle(.swallowAndPaste)
        XCTAssertEqual(shelf.items.map(\.url), [a])
        XCTAssertTrue(exists(a))
    }

    func testClashAsksThenHonoursAnswer() async {
        let a = touch("photo.png", in: src, content: "new")
        touch("photo.png", in: dst, content: "old")
        shelf.replace(with: [a])
        prompter.answer = ClashAnswer(choice: .replace, dontAskAgain: false)
        await controller.handle(.swallowAndPaste)
        XCTAssertEqual(prompter.asked, ["photo.png"])
        XCTAssertEqual(try? String(contentsOf: dst.appendingPathComponent("photo.png"), encoding: .utf8), "new")
        if let trashed = controller.lastMove.first?.trashedExisting {
            try? fm.removeItem(at: trashed)   // keep the user's Trash clean
        }
    }

    func testAskOnClashOffNeverPromptsAndKeepsBoth() async {
        let a = touch("photo.png", in: src)
        touch("photo.png", in: dst)
        shelf.replace(with: [a])
        settings.askOnClash = false
        await controller.handle(.swallowAndPaste)
        XCTAssertTrue(prompter.asked.isEmpty)
        XCTAssertTrue(exists(dst.appendingPathComponent("photo 2.png")))
    }

    func testDontAskAgainTurnsSettingOff() async {
        let a = touch("photo.png", in: src)
        touch("photo.png", in: dst)
        shelf.replace(with: [a])
        prompter.answer = ClashAnswer(choice: .keepBoth, dontAskAgain: true)
        await controller.handle(.swallowAndPaste)
        XCTAssertFalse(settings.askOnClash)
    }

    func testCopyClearsShelf() async {
        shelf.replace(with: [touch("a.txt", in: src)])
        await controller.handle(.clearShelfAndPassThrough)
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertEqual(panel.changes, 1)
    }

    func testUndoMovesBack() async {
        let a = touch("a.txt", in: src)
        shelf.replace(with: [a])
        await controller.handle(.swallowAndPaste)
        controller.undoLastMove()
        XCTAssertTrue(exists(a))
        XCTAssertFalse(exists(dst.appendingPathComponent("a.txt")))
        XCTAssertFalse(controller.canUndo)
    }

    func testPastePrunesVanishedFiles() async {
        let gone = src.appendingPathComponent("gone.txt")
        shelf.replace(with: [gone])
        await controller.handle(.swallowAndPaste)
        XCTAssertTrue(shelf.items.isEmpty)
    }

    func testPlayCutSoundDefaultsTrue() {
        XCTAssertTrue(settings.playCutSound)
        settings.playCutSound = false
        XCTAssertFalse(settings.playCutSound)
    }

    func testCutCallsOnCutOnlyWhenFilesWereShelved() async {
        var cuts = 0
        controller.onCut = { cuts += 1 }
        bridge.selectionResult = .success([])
        await controller.handle(.swallowAndCut)
        XCTAssertEqual(cuts, 0)

        bridge.selectionResult = .success([touch("a.txt", in: src)])
        await controller.handle(.swallowAndCut)
        XCTAssertEqual(cuts, 1)
    }

    func testSkippedFileStaysOnShelf() async {
        let a = touch("photo.png", in: src)
        touch("photo.png", in: dst)
        shelf.replace(with: [a])
        prompter.answer = ClashAnswer(choice: .skip, dontAskAgain: false)
        await controller.handle(.swallowAndPaste)
        XCTAssertEqual(shelf.items.map(\.url), [a])
        XCTAssertTrue(exists(a))
    }

    func testUndoKeepsEntriesThatFailed() async {
        var problems: [Problem] = []
        controller.onProblem = { problems.append($0) }
        let a = touch("a.txt", in: src)
        shelf.replace(with: [a])
        await controller.handle(.swallowAndPaste)
        touch("a.txt", in: src)          // something now sits where the file came from
        controller.undoLastMove()
        XCTAssertTrue(controller.canUndo)
        XCTAssertEqual(problems.count, 1)
    }

    func testHideMenuBarIconDefaultsFalse() {
        XCTAssertFalse(settings.hideMenuBarIcon)
        settings.hideMenuBarIcon = true
        XCTAssertTrue(settings.hideMenuBarIcon)
    }

    func testClipboardSettingsDefaults() {
        XCTAssertTrue(settings.copyOnCut)
        XCTAssertEqual(settings.otherAppPaste, .keepCut)
        settings.copyOnCut = false
        settings.otherAppPaste = .cancelCut
        XCTAssertFalse(settings.copyOnCut)
        XCTAssertEqual(settings.otherAppPaste, .cancelCut)
    }

    func testCutWritesFilesToClipboardByDefault() async {
        var written: [URL] = []
        controller.writeToClipboard = { written = $0 }
        let a = touch("a.txt", in: src)
        bridge.selectionResult = .success([a])
        await controller.handle(.swallowAndCut)
        XCTAssertEqual(written, [a])
    }

    func testCutSkipsClipboardWhenSettingIsOff() async {
        var written = false
        controller.writeToClipboard = { _ in written = true }
        settings.copyOnCut = false
        bridge.selectionResult = .success([touch("a.txt", in: src)])
        await controller.handle(.swallowAndCut)
        XCTAssertFalse(written)
    }

    func testMoveClearsClipboard() async {
        var cleared = 0
        controller.clearClipboard = { cleared += 1 }
        shelf.replace(with: [touch("a.txt", in: src)])
        await controller.handle(.swallowAndPaste)
        XCTAssertEqual(cleared, 1)
    }

    func testCopyCancelClearsClipboardButOtherAppCancelKeepsIt() async {
        var cleared = 0
        controller.clearClipboard = { cleared += 1 }
        shelf.replace(with: [touch("a.txt", in: src)])
        await controller.handle(.clearShelfKeepClipboard)
        XCTAssertTrue(shelf.items.isEmpty)
        XCTAssertEqual(cleared, 0)

        shelf.replace(with: [touch("b.txt", in: src)])
        await controller.handle(.clearShelfAndPassThrough)
        XCTAssertEqual(cleared, 1)
    }
}
