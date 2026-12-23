import XCTest
@testable import BandNotes

final class WatchfaceResourceTests: XCTestCase {
    func testBundledFaceHasExpectedHeaderAndDigest() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "BandNotes-Band9-launcher", withExtension: "face"))
        let data = try Data(contentsOf: url)
        XCTAssertTrue(BandNotesWatchface.hasExpectedHeader(data))
        XCTAssertEqual(MiWearCrypto.hexString(MiWearCrypto.sha256(data)), BandNotesWatchface.sha256)
    }

    func testWatchfaceMassTypeDoesNotChangeExistingRpkTransfers() {
        let file = Data([1, 2, 3, 4, 5])
        let digest = Data(repeating: 0, count: 16)
        let rpk = MiWearInstallSupport.buildMassDataBlock(fileData: file, md5sum: digest)
        let face = MiWearInstallSupport.buildMassDataBlock(fileData: file, md5sum: digest, resumeOffset: 2, uploadType: 0x10)
        XCTAssertEqual(Array(rpk.prefix(2)), [0, 0x40])
        XCTAssertEqual(Array(face.prefix(2)), [0, 0x10])
        XCTAssertEqual(Array(face[18..<22]), [3, 0, 0, 0])
        XCTAssertEqual(Array(face[22..<25]), [3, 4, 5])
    }
}
