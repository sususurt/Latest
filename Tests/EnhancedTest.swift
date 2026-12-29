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

extension EnhancedTest {
    func bundle(_ version: String = "1", id: String = "test.fixture", path: String = "/Applications/Fixture.app") -> App.Bundle {
        App.Bundle(version: Version(versionNumber: version, buildNumber: nil), name: "Fixture",
                   bundleIdentifier: id, fileURL: URL(fileURLWithPath: path), source: .sparkle)
    }

    func testCacheIsReadOnlyAndCorruptionIsNonfatal() throws {
        let cache = LaunchCache(url: URL.temporaryDirectory.appending(path: UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: cache.url) }
        let b = bundle()
        cache.save([App(bundle: b, update: nil, isIgnored: false)])
        let store = AppDataStore()
        store.restoreIfEmpty(cache.read())
        XCTAssertEqual(store.snapshot().first?.bundleIdentifier, b.bundleIdentifier)
        XCTAssertTrue(store.updatableApps.isEmpty)
        try Data("invalid".utf8).write(to: cache.url)
        XCTAssertTrue(cache.read().isEmpty)
    }

    func testRescanRejectsObsoleteCompletionAndDeletedApps() {
        let store = AppDataStore()
        let first = bundle()
        let second = bundle("2")
        XCTAssertEqual(store.set(appBundles: [first]).count, 1)
        XCTAssertEqual(store.set(appBundles: [second]).count, 1)
        XCTAssertNil(store.set(nil, for: first))
        XCTAssertEqual(store.snapshot().first?.version.versionNumber, "2")
        _ = store.set(appBundles: [])
        XCTAssertNil(store.set(nil, for: second))
        XCTAssertTrue(store.snapshot().isEmpty)
    }
}
