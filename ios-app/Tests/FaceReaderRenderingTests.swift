import XCTest
@testable import BandNotes

@MainActor
final class FaceReaderRenderingTests: XCTestCase {
    func testVietnameseEmojiAndLongWordsArePaginatedWithoutDroppingText() throws {
        let text = String(repeating: "Ghi chú tiếng Việt: Trường học, Ắ ộ ễ. 👨‍👩‍👧‍👦\n\n",count: 12)
            + String(repeating: "abcdefghij",count: 35)
        let pages=try BandNotesFaceReader.pages(text)
        XCTAssertGreaterThan(pages.count,1)
        XCTAssertEqual(pages.joined(),text)
        XCTAssertTrue(pages.allSatisfy { !$0.isEmpty })
    }
    func testEmptyTextAndLimitNeverSilentlyTruncate() throws {
        XCTAssertEqual(try BandNotesFaceReader.pages(""),[""])
        XCTAssertThrowsError(try BandNotesFaceReader.pages("",limit: 0))
        XCTAssertThrowsError(try BandNotesFaceReader.pages(String(repeating: "Dòng dài để lật trang.\n",count: 100),limit: 1))
        XCTAssertThrowsError(try BandNotesFaceReader.pages(String(repeating:"a",count: 40001)))
    }
    func testRealTemplateRoundTripContainsRenderedSnapshotAndKeepsReaderCode() throws {
        let snapshot=try BandNotesFaceReader.make(notes: [NoteItem(title:"Thử tiếng Việt",rawContent:"Xin chào!\nĐọc được khi tắt Bluetooth.")])
        XCTAssertEqual(snapshot.noteCount,1);XCTAssertEqual(snapshot.pageCount,1)
        let files=try FaceReaderContainer.entries(snapshot.data)
        let page=try XCTUnwrap(files.first { $0.name.hasSuffix("n01_001.png") }?.payload)
        XCTAssertEqual(Array(page.prefix(8)),[137,80,78,71,13,10,26,10])
        XCTAssertTrue(files.contains { $0.name.hasSuffix("main.lua") })
        XCTAssertGreaterThan(snapshot.version,UInt32(BandNotesWatchface.version))
        XCTAssertLessThan(snapshot.data.count,FaceReaderContainer.maxBytes)
    }
}
