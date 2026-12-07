import XCTest
@testable import SnipCore

final class FinderBridgeTests: XCTestCase {
    func testParsePathsSplitsLines() {
        let urls = AppleScriptFinderBridge.parsePaths("/Users/a/b.png\n/Users/a/c d.txt\n")
        XCTAssertEqual(urls.map(\.path), ["/Users/a/b.png", "/Users/a/c d.txt"])
    }

    func testParsePathsEmpty() {
        XCTAssertEqual(AppleScriptFinderBridge.parsePaths(""), [])
    }

    func testParsePathsStripsTrailingSlash() {
        let urls = AppleScriptFinderBridge.parsePaths("/Users/a/Folder/")
        XCTAssertEqual(urls.count, 1)
        XCTAssertEqual(urls[0].path, "/Users/a/Folder")
        XCTAssertTrue(urls[0].hasDirectoryPath)
    }
}
