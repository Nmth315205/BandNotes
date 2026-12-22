import XCTest
@testable import BandNotes

final class InterconnectSessionTests: XCTestCase {
    private enum SendFailure: Error { case disconnected }

    private func phoneStatusRequest() throws -> MiWearParsedPacket {
        var writer = ProtoWriter()
        writer.writeUInt32(field: 1, value: 20)
        writer.writeUInt32(field: 2, value: 6)
        writer.writeMessage(field: 22) { rpk in
            rpk.writeMessage(field: 5) { app in
                app.writeString(field: 1, value: "com.band11.notes")
                app.writeBytes(field: 2, value: Data(repeating: 1, count: 20))
            }
        }
        return try XCTUnwrap(MiWearProtobuf.parsePacket(writer.data))
    }

    func testPhoneStatusRequestDuringSendIsDelivered() async throws {
        let waiter = MiWearPacketWaiter()
        let reply = try phoneStatusRequest()
        let received = try await waiter.wait(timeoutSeconds: 1, sending: {
            XCTAssertTrue(waiter.deliver(reply))
        }) { packet in
            packet.type == 20 && packet.subtype == 6
                && MiWearProtobuf.parseAppStatusRequest(packet)?.packageName == "com.band11.notes"
        }
        XCTAssertEqual(received.subtype, 6)
        XCTAssertFalse(waiter.deliver(reply))
    }

    func testSendFailureRemovesPendingWaiter() async throws {
        let waiter = MiWearPacketWaiter()
        do {
            _ = try await waiter.wait(timeoutSeconds: 1, sending: {
                throw SendFailure.disconnected
            }) { _ in true }
            XCTFail("Expected send failure")
        } catch SendFailure.disconnected {
            XCTAssertFalse(waiter.deliver(try phoneStatusRequest()))
        }
    }

    func testCompatibilityCompanionDeclaresAndroidAndAppCapabilities() throws {
        let fields = try XCTUnwrap(ProtoReader.parse(MiWearProtobuf.buildAuthDeviceInfo(quickAppCompatibility: true)))
        XCTAssertEqual(fields.first(where: { $0.number == 1 })?.varint, 0)
        XCTAssertEqual(fields.first(where: { $0.number == 4 })?.varint, UInt64(UInt32.max))
    }

    func testLaunchUsesExplicitHomeURI() throws {
        let ref = RpkRef(packageName: "com.band11.notes", fingerprint: Data(repeating: 1, count: 20))
        let uri = "hap://app/com.band11.notes/pages/home"
        let packet = try XCTUnwrap(MiWearProtobuf.parsePacket(MiWearProtobuf.buildLaunchApp(ref: ref, uri: uri)))
        let rpk = try XCTUnwrap(ProtoReader.parse(try XCTUnwrap(packet.firstBytes(field: 22))))
        let launch = try XCTUnwrap(ProtoReader.parse(try XCTUnwrap(rpk.first(where: { $0.number == 6 })?.bytes)))
        let actualURI = try XCTUnwrap(launch.first(where: { $0.number == 2 })?.bytes)
        XCTAssertEqual(String(data: actualURI, encoding: .utf8), uri)
        XCTAssertEqual(packet.subtype, 4)
    }

    func testPhoneAppStatusUsesSubtypeSevenAndConnectedOne() throws {
        let ref = RpkRef(packageName: "com.band11.notes", fingerprint: Data(repeating: 1, count: 20))
        let packet = try XCTUnwrap(MiWearProtobuf.parsePacket(MiWearProtobuf.buildPhoneAppStatus(ref: ref, status: 1)))
        XCTAssertEqual(packet.type, 20)
        XCTAssertEqual(packet.subtype, 7)
        let rpk = try XCTUnwrap(ProtoReader.parse(try XCTUnwrap(packet.firstBytes(field: 22))))
        let end = try XCTUnwrap(ProtoReader.parse(try XCTUnwrap(rpk.first(where: { $0.number == 8 })?.bytes)))
        XCTAssertEqual(end.first(where: { $0.number == 2 })?.varint, 1)
    }
}
