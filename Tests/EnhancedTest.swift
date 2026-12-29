import XCTest
@testable import Latest

final class EnhancedTest: XCTestCase {
    func testVersionMetadataAndEmptyBuilds() {
        func v(_ s: String?) -> Version { Version(versionNumber: s, buildNumber: nil) }
        XCTAssertEqual(v(nil), v(nil))
        XCTAssertNotEqual(v(nil), v("1"))
        XCTAssertEqual(v("3.6.1000+next.05e2"), v("3.6.1000"))
        XCTAssertTrue(v("3.6.1001+test") > v("3.6.1000+test"))
        XCTAssertNotEqual(Version(versionNumber: nil, buildNumber: "1"), v(nil))
        XCTAssertTrue(Version(versionNumber: "1.0", buildNumber: "2") > Version(versionNumber: "1.0", buildNumber: "1"))
    }
}
