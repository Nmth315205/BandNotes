import XCTest
@testable import BandNotes

final class TextProcessorAndSyncTests: XCTestCase {
    func testMarkdownCleanerStripsSyntaxAndPreservesVietnamese() {
        let md = """
        ---
        title: Test
        tags: [work]
        ---
        # Kế hoạch **tuần mới**

        > Ghi chú *quan trọng* từ [[Obsidian Note|Ghi chú gốc]]

        - [x] Hoàn thành [tài liệu](https://example.com)
        - [ ] Kiểm thử trên `Band 11`
        - Mục bình thường

        | Mục | Trạng thái |
        | --- | --- |
        | BLE | Sẵn sàng |
        """

        let cleaned = TextProcessor.cleanMarkdown(md)
        XCTAssertFalse(cleaned.contains("---"))
        XCTAssertFalse(cleaned.contains("**"))
        XCTAssertFalse(cleaned.contains("https://example.com"))
        XCTAssertTrue(cleaned.contains("Kế hoạch tuần mới"))
        XCTAssertTrue(cleaned.contains("Ghi chú quan trọng từ Ghi chú gốc"))
        XCTAssertTrue(cleaned.contains("☑ Hoàn thành tài liệu"))
        XCTAssertTrue(cleaned.contains("☐ Kiểm thử trên Band 11"))
        XCTAssertTrue(cleaned.contains("• Mục bình thường"))
        XCTAssertTrue(cleaned.contains("BLE · Sẵn sàng"))
    }

    func testPlainTextModeKeepsRawCharacters() {
        let note = NoteItem(
            id: "n_raw",
            title: "Raw",
            rawContent: "# Không xóa **dấu sao**",
            stripMarkdown: false
        )
        let prepared = TextProcessor.prepareForBand(note: note)
        XCTAssertEqual(prepared.paragraphs, ["# Không xóa **dấu sao**"])
    }

    func testLongParagraphChunkingRespectsLimit() {
        let longText = Array(repeating: "Đây là một câu tiếng Việt khá dài để kiểm tra bộ tách đoạn.", count: 8)
            .joined(separator: " ")
        let chunks = TextProcessor.chunkIntoParagraphs(longText, maxChars: 120)
        XCTAssertGreaterThan(chunks.count, 3)
        for chunk in chunks {
            XCTAssertLessThanOrEqual(chunk.count, 120)
        }
    }

    func testDeltaSyncDistinguishesUploadMetaAndDelete() {
        let unchangedNote = NoteItem(id: "n1", title: "Giữ nguyên", rawContent: "Nội dung 1", tag: "A", isPinned: false, syncToBand: true)
        let metaChangedNote = NoteItem(id: "n2", title: "Đổi tiêu đề", rawContent: "Nội dung 2", tag: "B", isPinned: true, syncToBand: true)
        let newNote = NoteItem(id: "n3", title: "Bài mới", rawContent: "Nội dung mới", tag: "C", isPinned: false, syncToBand: true)
        let disabledNote = NoteItem(id: "n4", title: "Tắt sync", rawContent: "Ẩn khỏi Band", syncToBand: false)

        let p1 = TextProcessor.prepareForBand(note: unchangedNote)
        let oldN2 = NoteItem(id: "n2", title: "Tiêu đề cũ", rawContent: "Nội dung 2", tag: "A", isPinned: false, syncToBand: true)
        let p2Old = TextProcessor.prepareForBand(note: oldN2)

        let bandManifest: [BandManifestEntry] = [
            BandManifestEntry(id: "n1", hash: TextProcessor.encodeCombinedHash(p1), pin: 0, tag: "A", updatedAt: 100),
            BandManifestEntry(id: "n2", hash: TextProcessor.encodeCombinedHash(p2Old), pin: 0, tag: "A", updatedAt: 100),
            BandManifestEntry(id: "n4", hash: "oldhash:oldfull", pin: 0, tag: "", updatedAt: 100),
            BandManifestEntry(id: "n_deleted", hash: "dead:beef", pin: 0, tag: "", updatedAt: 100)
        ]

        let plan = BandSyncEngine.computeDeltaPlan(
            phoneNotes: [unchangedNote, metaChangedNote, newNote, disabledNote],
            bandManifest: bandManifest
        )

        XCTAssertEqual(plan.toUpload.map(\.id), ["n3"])
        XCTAssertEqual(plan.toUpdateMeta.map(\.id), ["n2"])
        XCTAssertEqual(plan.toDeleteIDs, ["n4", "n_deleted"])
    }
}
