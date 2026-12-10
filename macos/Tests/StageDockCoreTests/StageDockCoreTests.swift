import XCTest
@testable import StageDockCore

final class StageDockCoreTests: XCTestCase {
    func testSchemaVersionIsPositive() {
        XCTAssertEqual(StageDockInfo.schemaVersion, 1)
    }
}
