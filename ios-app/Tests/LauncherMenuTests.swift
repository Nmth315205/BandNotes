import XCTest
@testable import BandNotes

final class LauncherMenuTests: XCTestCase {
    private let package = "com.band11.notes"

    private func entry(_ code: String, _ name: String, hidden: Bool = false,
                       more: Bool = false, settings: Bool = false, marker: UInt32 = 99) -> Data {
        var writer = ProtoWriter()
        writer.writeString(field: 1, value: code)
        writer.writeString(field: 2, value: name)
        writer.writeUInt32(field: 3, value: hidden ? 1 : 0)
        writer.writeUInt32(field: 4, value: settings ? 1 : 0)
        writer.writeUInt32(field: 5, value: 1)
        writer.writeUInt32(field: 6, value: more ? 1 : 0)
        writer.writeUInt32(field: 42, value: marker)
        return writer.data
    }

    private func menu(_ entries: [Data]) throws -> LauncherMenu {
        var writer = ProtoWriter()
        writer.writeUInt32(field: 88, value: 1234)
        for entry in entries { writer.writeBytes(field: 1, value: entry) }
        return try LauncherMenu(payload: writer.data)
    }

    private var normalEntries: [Data] {
        [entry("health", "Sức khỏe"), entry("settings", "Cài đặt", settings: true),
         entry("timer", "Hẹn giờ", hidden: true, more: true)]
    }

    func testAddingBandNotesPreservesEveryOtherEntryAndUnknownOuterFields() throws {
        let previous = try menu(normalEntries)
        let updated = try previous.showing(package: package, name: "BandNotes")
        XCTAssertEqual(updated.entries.dropLast().map(\.raw), previous.entries.map(\.raw))
        XCTAssertEqual(updated.entries.last?.code, package)
        XCTAssertEqual(updated.entries.last?.name, "BandNotes")
        XCTAssertEqual(updated.entries.last?.disabled, false)
        XCTAssertEqual(updated.entries.last?.inMore, false)
        XCTAssertEqual(ProtoReader.parse(updated.payload)?.first(where: { $0.number == 88 })?.varint, 1234)
        XCTAssertTrue(updated.confirmsShowing(package: package, name: "BandNotes", previous: previous))
    }

    func testHiddenNativeEntryKeepsItsCodeAndUnknownFields() throws {
        let old = try menu(normalEntries + [entry("native-rpk-15", "BandNotes", hidden: true, more: true)])
        let new = try old.showing(package: package, name: "BandNotes")
        let item = try XCTUnwrap(new.entries.last)
        XCTAssertEqual(item.code, "native-rpk-15")
        XCTAssertFalse(item.disabled)
        XCTAssertFalse(item.inMore)
        XCTAssertEqual(ProtoReader.parse(item.raw)?.first(where: { $0.number == 42 })?.varint, 99)
        XCTAssertEqual(new.entries.dropLast().map(\.raw), old.entries.dropLast().map(\.raw))
        XCTAssertTrue(new.confirmsShowing(package: package, name: "BandNotes", previous: old))
    }

    func testAlreadyVisibleEntryDoesNotCauseAnotherWriteOrDuplicate() throws {
        let old = try menu(normalEntries + [entry(package, "BandNotes")])
        let new = try old.showing(package: package, name: "BandNotes")
        XCTAssertEqual(new.payload, old.payload)
        XCTAssertEqual(new.entries.count, old.entries.count)
    }

    func testMissingOrDisabledSettingsAndDuplicateCodesBlockWrites() throws {
        for items in [[entry("health", "Health")],
                      [entry("settings", "Cài đặt", hidden: true, settings: true)],
                      normalEntries + [entry("health", "Duplicate")]] {
            XCTAssertThrowsError(try menu(items).showing(package: package, name: "BandNotes"))
        }
    }

    func testAmbiguousNamesAndSettingsMisidentificationAreRejected() throws {
        let duplicate = try menu(normalEntries + [entry("a", "BandNotes"), entry("b", "BandNotes")])
        XCTAssertThrowsError(try duplicate.showing(package: package, name: "BandNotes"))
        let settings = try menu([entry(package, "BandNotes", settings: true)])
        XCTAssertThrowsError(try settings.showing(package: package, name: "BandNotes"))
    }

    func testReadbackCannotSucceedWhenIgnoredOrOtherEntriesChanged() throws {
        let old = try menu(normalEntries)
        XCTAssertFalse(old.confirmsShowing(package: package, name: "BandNotes", previous: old))
        let changed = try menu(Array(normalEntries.reversed()) + [entry(package, "BandNotes")])
        XCTAssertFalse(changed.confirmsShowing(package: package, name: "BandNotes", previous: old))
        let dropped = try menu([normalEntries[0], entry(package, "BandNotes")])
        XCTAssertFalse(dropped.confirmsShowing(package: package, name: "BandNotes", previous: old))
        let assigned = try menu(normalEntries + [entry("native-new-id", "BandNotes")])
        XCTAssertTrue(assigned.confirmsShowing(package: package, name: "BandNotes", previous: old))
    }

    func testRestoreDoesNotOverwriteLaterChangesToOtherApps() throws {
        let old = try menu(normalEntries)
        let updated = try old.showing(package: package, name: "BandNotes")
        XCTAssertTrue(updated.canRestore(old, package: package, name: "BandNotes"))
        let later = try menu(normalEntries + [entry(package, "BandNotes"), entry("new-app", "New app")])
        XCTAssertFalse(later.canRestore(old, package: package, name: "BandNotes"))
        let unknownChanged = try menu([entry("health", "Sức khỏe", marker: 100)] + Array(normalEntries.dropFirst()) + [entry(package, "BandNotes")])
        XCTAssertFalse(unknownChanged.canRestore(old, package: package, name: "BandNotes"))
    }

    func testNativeMenuWireFormatAndMalformedReplies() throws {
        let old = try menu(normalEntries)
        let command = try XCTUnwrap(MiWearProtobuf.parsePacket(LauncherMenu.writeCommand(payload: old.payload)))
        XCTAssertEqual(command.type, 2)
        XCTAssertEqual(command.subtype, 30)
        let system = try XCTUnwrap(command.firstBytes(field: 4))
        XCTAssertEqual(ProtoReader.parse(system)?.first(where: { $0.number == 10 })?.bytes, old.payload)
        var reply = ProtoWriter()
        reply.writeUInt32(field: 1, value: 2)
        reply.writeUInt32(field: 2, value: 29)
        reply.writeBytes(field: 4, value: system)
        let parsed = try LauncherMenu.fromResponse(XCTUnwrap(MiWearProtobuf.parsePacket(reply.data)))
        XCTAssertEqual(parsed.payload, old.payload)
        XCTAssertThrowsError(try LauncherMenu.fromResponse(command))
        XCTAssertThrowsError(try LauncherMenu(payload: Data([0x0a, 0xff])))
        XCTAssertThrowsError(try LauncherMenu(payload: Data()))
    }
}
