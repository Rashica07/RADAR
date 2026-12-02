import XCTest
@testable import RADAR

/// The app ships a privacy manifest that says it does not track and collects nothing.
/// If a change starts using a required-reason API or collecting data, this is the reminder to update it.
final class PrivacyManifestTests: XCTestCase {
    private func manifest() throws -> [String: Any] {
        let url = try XCTUnwrap(Bundle(for: PersistenceController.self).url(forResource: "PrivacyInfo", withExtension: "xcprivacy"),
                                "PrivacyInfo.xcprivacy is not in the app bundle")
        let data = try Data(contentsOf: url)
        return try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    func testTheAppDoesNotTrack() throws {
        let m = try manifest()
        XCTAssertEqual(m["NSPrivacyTracking"] as? Bool, false)
        XCTAssertEqual((m["NSPrivacyTrackingDomains"] as? [Any])?.count, 0)
    }

    func testTheManifestDeclaresEveryRequiredSection() throws {
        let m = try manifest()
        XCTAssertNotNil(m["NSPrivacyCollectedDataTypes"] as? [Any])
        XCTAssertNotNil(m["NSPrivacyAccessedAPITypes"] as? [Any])
    }
}
