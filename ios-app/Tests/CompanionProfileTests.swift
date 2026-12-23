import XCTest
@testable import BandNotes

final class CompanionProfileTests: XCTestCase {
    func testDefaultWirePayloadRemainsIOS() throws {
        let data = MiWearProtobuf.buildAuthDeviceInfo()
        let fields = try XCTUnwrap(ProtoReader.parse(data))
        XCTAssertEqual(fields.first { $0.number == 1 }?.varint, 1)
        XCTAssertEqual(fields.first { $0.number == 2 }?.wireType, 5)
        XCTAssertEqual(fields.first { $0.number == 3 }?.bytes, Data("iPhone".utf8))
    }

    func testCompatibilityOnlyChangesCompanionType() throws {
        let normal = MiWearProtobuf.buildAuthDeviceInfo(phoneModel: "iPhone", apiLevel: 18, region: "GL")
        let compatible = MiWearProtobuf.buildAuthDeviceInfo(phoneModel: "iPhone", apiLevel: 18,
                                                           region: "GL", companionProfile: .android)
        XCTAssertEqual(Array(normal.prefix(2)), [0x08, 0x01])
        XCTAssertEqual(Array(compatible.prefix(2)), [0x08, 0x00])
        XCTAssertEqual(normal.dropFirst(2), compatible.dropFirst(2))
        let fields = try XCTUnwrap(ProtoReader.parse(compatible))
        XCTAssertEqual(fields.first { $0.number == 1 }?.varint, 0)
    }

    func testOptInPersistsPerDeviceAndCanBeRemoved() throws {
        let suite = "BandNotesTests.companion." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = UUID(), second = UUID()
        let preferences = CompanionProfilePreferences(defaults: defaults)
        XCTAssertEqual(preferences.profile(for: first), .ios)
        preferences.set(.android, for: first)
        let reloaded = CompanionProfilePreferences(defaults: defaults)
        XCTAssertEqual(reloaded.profile(for: first), .android)
        XCTAssertEqual(reloaded.profile(for: second), .ios)
        reloaded.set(.ios, for: first)
        XCTAssertEqual(preferences.profile(for: first), .ios)
        XCTAssertNil(defaults.object(forKey: "BandNotes.companionProfile." + first.uuidString))
    }

    func testUnknownStoredProfileFallsBackToIOS() throws {
        let suite = "BandNotesTests.companion." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let device = UUID(), key = "BandNotes.companionProfile." + device.uuidString
        let preferences = CompanionProfilePreferences(defaults: defaults)
        defaults.set(15, forKey: key)
        XCTAssertEqual(preferences.profile(for: device), .ios)
        defaults.set("android", forKey: key)
        XCTAssertEqual(preferences.profile(for: device), .ios)
    }
}
