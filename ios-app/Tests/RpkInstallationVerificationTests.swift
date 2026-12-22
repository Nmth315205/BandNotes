import XCTest
@testable import BandNotes

final class RpkInstallationVerificationTests: XCTestCase {
    func testApplicationMustReplyPongWithVersion() {
        let invalidReplies: [[String: Any]?] = [nil, ["cmd": "manifest_res", "version": "1.1.1"], ["cmd": "pong"], ["cmd": "pong", "version": ""]]
        for reply in invalidReplies {
            XCTAssertThrowsError(try RpkInstallationVerification.runningVersion(reply))
        }
    }

    func testOldRunningAppDoesNotConfirmNewInstallation() throws {
        XCTAssertThrowsError(try RpkInstallationVerification.runningVersion(
            ["cmd": "pong", "version": "1.1.0"], minimumVersion: "1.1.1"))
        XCTAssertEqual(try RpkInstallationVerification.runningVersion(
            ["cmd": "pong", "version": "1.1.1"], minimumVersion: "1.1.1"), "1.1.1")
        XCTAssertEqual(try RpkInstallationVerification.runningVersion(
            ["cmd": "pong", "version": "1.1.10"], minimumVersion: "1.1.2"), "1.1.10")
    }

    private let packageName = "com.band11.notes"

    private func app(version: UInt32 = 5, fingerprint: Data = Data([1])) -> RpkAppInfo {
        RpkAppInfo(packageName: packageName, fingerprint: fingerprint,
                   versionCode: version, canRemove: true, name: "BandNotes")
    }

    func testMissingAppCannotSucceedEvenWithSuccessfulTransferResult() {
        XCTAssertThrowsError(try RpkInstallationVerification.confirm(
            packageName: packageName, minimumVersion: 5, apps: [], result: (0, packageName)))
    }

    func testExplicitFailureCannotBeHiddenByExistingApp() {
        XCTAssertThrowsError(try RpkInstallationVerification.confirm(
            packageName: packageName, minimumVersion: 5, apps: [app()], result: (1, packageName)))
    }

    func testOldVersionAndMissingFingerprintAreNotConfirmed() {
        for candidate in [app(version: 4), app(fingerprint: Data())] {
            XCTAssertThrowsError(try RpkInstallationVerification.confirm(
                packageName: packageName, minimumVersion: 5, apps: [candidate], result: nil))
        }
    }

    func testParsedAppWithUsableReferenceConfirmsInstallation() throws {
        let results: [(status: UInt32, packageName: String)?] = [nil, (0, packageName), (1, "another.app")]
        for result in results {
            let confirmed = try RpkInstallationVerification.confirm(
                packageName: packageName, minimumVersion: 5, apps: [app()], result: result)
            XCTAssertEqual(confirmed, app())
        }
    }
}
