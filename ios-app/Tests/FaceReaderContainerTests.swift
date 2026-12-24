import XCTest
@testable import BandNotes

final class FaceReaderContainerTests: XCTestCase {
    private let png = Data([137,80,78,71,13,10,26,10,0,1,2,3])
    private func put(_ value: UInt32, _ at: Int, _ data: inout Data) {
        for i in 0..<4 { data[at+i] = UInt8(truncatingIfNeeded: value >> (8*i)) }
    }
    private func fixture() -> Data {
        var data = Data(repeating: 0,count: 288)
        data.replaceSubrange(0..<4,with: [0x5a,0xa5,0x34,0x12]);data[28]=1
        put(UInt32(BandNotesWatchface.version),4,&data)
        data.replaceSubrange(40..<49,with: Data(BandNotesWatchface.id.utf8))
        put(2,216,&data);put(256,220,&data)
        for (i,file) in [("main.lua",Data("return 'immutable Lua'".utf8)),("index.dat",Data("BNR1\n0\n".utf8))].enumerated() {
            while data.count % 4 != 0 { data.append(0) }
            let name = Data((FaceReaderContainer.prefix+file.0).utf8)
            let offset = data.count, length = 20+name.count+file.1.count
            data.append(Data(repeating: 0,count: length))
            put(UInt32(name.count)<<24 | UInt32(file.1.count),offset,&data)
            data.replaceSubrange((offset+20)..<(offset+20+name.count),with: name)
            data.replaceSubrange((offset+20+name.count)..<(offset+length),with: file.1)
            put(0x05000000+UInt32(i),256+16*i,&data)
            put(UInt32(offset),264+16*i,&data);put(UInt32(length),268+16*i,&data)
        }
        return data
    }
    func testSnapshotPreservesLuaIDsOldPayloadsAndOtherHeaderFields() throws {
        let base=fixture(), before=try FaceReaderContainer.entries(base)
        let result=try FaceReaderContainer.repack(template: base,images: ["summary.png":png,"n01_title.png":png,"n01_001.png":png],pageCounts: [1],version: 100000)
        let after=try FaceReaderContainer.entries(result)
        XCTAssertEqual(after.first?.id,before.first?.id)
        XCTAssertEqual(after.first?.offset,before.first?.offset)
        XCTAssertEqual(after.first?.payload,before.first?.payload)
        XCTAssertEqual(result.subdata(in: 256..<base.count),base.subdata(in: 256..<base.count))
        XCTAssertEqual(result.subdata(in: 8..<216),base.subdata(in: 8..<216))
        XCTAssertEqual(try FaceReaderContainer.word(result,4),100000)
        XCTAssertEqual(String(data: try XCTUnwrap(after.first { $0.name.hasSuffix("index.dat") }?.payload),encoding: .utf8),"BNR1\n1\n1\n")
        XCTAssertEqual(Set(after.map(\.name)).count,after.count)
        XCTAssertTrue(after.allSatisfy { $0.offset % 4 == 0 })
    }
    func testEmptySnapshotRemovesAllNotesWithoutInventingPages() throws {
        let result=try FaceReaderContainer.repack(template: fixture(),images: ["summary.png":png],pageCounts: [],version: 100000)
        let files=try FaceReaderContainer.entries(result)
        XCTAssertEqual(files.count,3)
        XCTAssertEqual(files.first { $0.name.hasSuffix("index.dat") }?.payload,Data("BNR1\n0\n".utf8))
    }
    func testRejectsUntrustedPathsMissingPagesAndAttemptsToReplaceCode() {
        for images in [["summary.png":png,"main.lua":png],["../main.lua":png],["summary.png":png]] {
            XCTAssertThrowsError(try FaceReaderContainer.repack(template: fixture(),images: images,pageCounts: [1],version: 100000))
        }
        XCTAssertThrowsError(try FaceReaderContainer.repack(template: fixture(),images: ["summary.png":Data([0])],pageCounts: [],version: 100000))
        XCTAssertThrowsError(try FaceReaderContainer.repack(template: fixture(),images: ["summary.png":png],pageCounts: [],version: 1))
    }
    func testRejectsOutOfBoundsTablesRecordsAndDuplicateIDs() {
        for (at,value) in [(220,UInt32.max),(216,257),(264,UInt32.max),(268,UInt32.max),(272,0x05000000)] {
            var bad=fixture();put(value,at,&bad)
            XCTAssertThrowsError(try FaceReaderContainer.entries(bad))
        }
        XCTAssertThrowsError(try FaceReaderContainer.entries(Data(fixture().prefix(200))))
    }
    func testRejectsTooMuchContentBeforeTransfer() {
        var huge=png;huge.append(Data(repeating: 0,count: 420000))
        XCTAssertThrowsError(try FaceReaderContainer.repack(template: fixture(),images: ["summary.png":huge],pageCounts: [],version: 100000))
        XCTAssertThrowsError(try FaceReaderContainer.repack(template: fixture(),images: [:],pageCounts: [41],version: 100000))
        XCTAssertThrowsError(try FaceReaderContainer.repack(template: fixture(),images: [:],pageCounts: Array(repeating:1,count:11),version: 100000))
    }
}
