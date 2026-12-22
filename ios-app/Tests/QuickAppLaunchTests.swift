import XCTest
@testable import BandNotes

final class QuickAppLaunchTests: XCTestCase {
    private let packageName = "com.band11.notes"

    private func launched(_ package: String, fingerprint: Data = Data([1, 2, 3])) throws -> MiWearParsedPacket {
        var writer = ProtoWriter()
        writer.writeUInt32(field: 1, value: 20)
        writer.writeUInt32(field: 2, value: 6)
        writer.writeMessage(field: 22) { rpk in
            rpk.writeMessage(field: 5) { app in
                app.writeString(field: 1, value: package)
                app.writeBytes(field: 2, value: fingerprint)
            }
        }
        return try XCTUnwrap(MiWearProtobuf.parsePacket(writer.data))
    }

    func testOnlyTargetLaunchResponseConfirmsLaunch() throws {
        XCTAssertTrue(MiWearProtobuf.isQuickAppLaunchConfirmation(try launched(packageName), packageName: packageName))
        XCTAssertFalse(MiWearProtobuf.isQuickAppLaunchConfirmation(try launched("another.app"), packageName: packageName))
        XCTAssertFalse(MiWearProtobuf.isQuickAppLaunchConfirmation(try launched(packageName, fingerprint: Data()), packageName: packageName))
        let appList = try XCTUnwrap(MiWearProtobuf.parsePacket(MiWearProtobuf.buildGetAppList()))
        XCTAssertFalse(MiWearProtobuf.isQuickAppLaunchConfirmation(appList, packageName: packageName))
    }

    @MainActor
    func testFastLaunchResponseIsNotLostAndOtherAppIsIgnored() async throws {
        let waiter = MiWearPacketWaiter()
        let correct = try launched(packageName)
        let other = try launched("another.app")
        let target = packageName
        let response = try await waiter.wait(
            timeoutSeconds: 1,
            beforeWaiting: {
                XCTAssertFalse(waiter.deliver(other))
                XCTAssertTrue(waiter.deliver(correct))
            },
            matching: { MiWearProtobuf.isQuickAppLaunchConfirmation($0, packageName: target) }
        )
        XCTAssertEqual(response.rawData, correct.rawData)
    }

    @MainActor
    func testSendFailureRemovesPendingLaunchWaiter() async throws {
        enum SendError: Error { case failed }
        let waiter = MiWearPacketWaiter()
        let packet = try launched(packageName)
        do {
            _ = try await waiter.wait(timeoutSeconds: 1, beforeWaiting: { throw SendError.failed }, matching: { _ in true })
            XCTFail("Expected send failure")
        } catch {
            XCTAssertTrue(error is SendError)
        }
        XCTAssertFalse(waiter.deliver(packet))
    }
}
