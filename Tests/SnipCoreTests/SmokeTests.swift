import XCTest
@testable import SnipCore

final class SmokeTests: XCTestCase {
    func testCoreModuleLoads() {
        XCTAssertEqual(SnipCoreInfo.name, "SnipCore")
    }
}
