import XCTest
@testable import BandNotes

final class WatchfaceProtocolTests: XCTestCase {
    private func packet(_ subtype: UInt32, _ body: @escaping (inout ProtoWriter) -> Void) throws -> MiWearParsedPacket {
        try XCTUnwrap(MiWearProtobuf.parsePacket(BandNotesWatchface.command(subtype, body: body)))
    }

    func testPrepareUsesWatchfaceServiceAndOwnMetadata() throws {
        let request = try XCTUnwrap(MiWearProtobuf.parsePacket(BandNotesWatchface.prepare(size: 56412)))
        XCTAssertEqual(request.type, 4)
        XCTAssertEqual(request.subtype, 4)
        let face = try XCTUnwrap(request.firstBytes(field: 6).flatMap(ProtoReader.parse))
        let info = try XCTUnwrap(face.first { $0.number == 6 }?.bytes.flatMap(ProtoReader.parse))
        XCTAssertEqual(info.first { $0.number == 1 }?.bytes, Data(BandNotesWatchface.id.utf8))
        XCTAssertEqual(info.first { $0.number == 2 }?.varint, 56412)
        XCTAssertEqual(info.first { $0.number == 3 }?.varint, 65539)
    }

    func testPrepareNeedsExplicitApprovalForExpectedID() throws {
        let simple = try packet(4) { $0.writeUInt32(field: 5, value: 0) }
        XCTAssertEqual(BandNotesWatchface.prepareStatus(simple), 0)
        let detailed = try packet(4) { face in
            face.writeMessage(field: 9) {
                $0.writeString(field: 1, value: BandNotesWatchface.id)
                $0.writeUInt32(field: 2, value: 0)
            }
        }
        XCTAssertEqual(BandNotesWatchface.prepareStatus(detailed), 0)
        let wrong = try packet(4) { face in
            face.writeUInt32(field: 5, value: 0)
            face.writeMessage(field: 9) {
                $0.writeString(field: 1, value: "another-face")
                $0.writeUInt32(field: 2, value: 0)
            }
        }
        XCTAssertNil(BandNotesWatchface.prepareStatus(wrong))
        XCTAssertNil(BandNotesWatchface.prepareStatus(try packet(4) { _ in }))
    }

    func testReaderUpdateUsesNewVersionAndParsesCurrentFace() throws {
        let request = try XCTUnwrap(MiWearProtobuf.parsePacket(BandNotesWatchface.prepare(size: 100000, version: 1800000000)))
        let face = try XCTUnwrap(request.firstBytes(field: 6).flatMap(ProtoReader.parse))
        let info = try XCTUnwrap(face.first { $0.number == 6 }?.bytes.flatMap(ProtoReader.parse))
        XCTAssertEqual(info.first { $0.number == 3 }?.varint, 1800000000)
        let response = try packet(0) { face in
            face.writeMessage(field: 1) { list in
                list.writeMessage(field: 1) {
                    $0.writeString(field: 1, value: BandNotesWatchface.id)
                    $0.writeUInt32(field: 3, value: 1)
                    $0.writeUInt64(field: 5, value: 1800000000)
                }
            }
        }
        XCTAssertEqual(BandNotesWatchface.installed(response)?.first?.isCurrent,true)
        XCTAssertEqual(BandNotesWatchface.installed(response)?.first?.version,1800000000)
    }

    func testInstallSuccessIsCodeTwoAndKeepsID() throws {
        for code in [UInt32(0), 1, 2, 3] {
            let result = try packet(5) { face in
                face.writeMessage(field: 7) {
                    $0.writeString(field: 1, value: BandNotesWatchface.id)
                    $0.writeUInt32(field: 2, value: code)
                }
            }
            XCTAssertEqual(BandNotesWatchface.installResult(result)?.code, UInt64(code))
            XCTAssertEqual(BandNotesWatchface.installResult(result)?.id, BandNotesWatchface.id)
        }
        XCTAssertNil(BandNotesWatchface.installResult(try packet(5) { _ in }))
    }

    func testListPreservesEntriesAndRejectsDuplicateOrUnrelatedPackets() throws {
        func list(_ ids: [String]) throws -> MiWearParsedPacket {
            try packet(0) { face in
                face.writeMessage(field: 1) { list in
                    for id in ids {
                        list.writeMessage(field: 1) {
                            $0.writeString(field: 1, value: id)
                            $0.writeString(field: 2, value: "Face " + id)
                            $0.writeUInt64(field: 5, value: 65539)
                        }
                    }
                }
            }
        }
        XCTAssertEqual(BandNotesWatchface.installed(try list(["old", BandNotesWatchface.id]))?.map(\.id), ["old", BandNotesWatchface.id])
        XCTAssertEqual(BandNotesWatchface.installed(try list([])), [])
        XCTAssertNil(BandNotesWatchface.installed(try list(["old", "old"])))
        XCTAssertNil(BandNotesWatchface.installed(try packet(4) { _ in }))
    }

    func testHeaderRejectsWrongIDVersionMagicAndShortFiles() {
        var data = Data(repeating: 0, count: 168)
        data.replaceSubrange(0..<4, with: [0x5a, 0xa5, 0x34, 0x12])
        data[4] = 3
        data[6] = 1
        data.replaceSubrange(40..<49, with: Data(BandNotesWatchface.id.utf8))
        XCTAssertTrue(BandNotesWatchface.hasExpectedHeader(data))
        var changed = data; changed[40] = 0x39
        XCTAssertFalse(BandNotesWatchface.hasExpectedHeader(changed))
        changed = data; changed[6] = 2
        XCTAssertFalse(BandNotesWatchface.hasExpectedHeader(changed))
        changed = data; changed[0] = 0
        XCTAssertFalse(BandNotesWatchface.hasExpectedHeader(changed))
        XCTAssertFalse(BandNotesWatchface.hasExpectedHeader(Data(data.prefix(100))))
    }
}
