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

    func testMarkdownBlocksParseHeadingsListsChecklistsTablesAndFormulas() throws {
        let md = """
        # Ôn tập Di truyền học
        ## Câu 1. Phép lai hai tính trạng

        **Đáp án:**
        **Cơ sở di truyền:** Xét phép lai $P: ♂ AaBb \\times ♀ aabb$ tạo $F_1$.

        - **Quy ước gene:** A: hạt dài, a: hạt tròn.
          + Tỉ lệ kiểu gene: $\\frac{1}{8} AaBB : \\frac{2}{8} AaBb$
        - [x] Ôn xong chương 1
        - [ ] Làm bài tập bảng Punnett

        > **Mẹo nhớ:** $T = \\frac{2\\pi}{\\omega}$

        ```
        GP: 1/4 AB : 1/4 Ab : 1/4 aB : 1/4 ab
        ```

        | Giao tử ♀\\♂ | 1/4 AB | 1/4 Ab |
        | --- | --- | --- |
        | 1/2 aB | 1/8 AaBB | 1/8 AaBb |
        | 1/2 ab | 1/8 AaBb | 1/8 Aabb |

        ---
        """

        let note = NoteItem(id: "n_bio", title: "Sinh 12", rawContent: md, renderMode: .markdown)
        let prepared = TextProcessor.prepareForBand(note: note)

        XCTAssertEqual(prepared.renderMode, .markdown)
        XCTAssertTrue(prepared.blocks.contains(where: { $0.kind == .h1 && $0.text == "Ôn tập Di truyền học" }))
        XCTAssertTrue(prepared.blocks.contains(where: { $0.kind == .h2 && $0.text == "Câu 1. Phép lai hai tính trạng" }))
        XCTAssertTrue(prepared.blocks.contains(where: { $0.kind == .bold && $0.text == "Đáp án:" }))
        XCTAssertTrue(prepared.blocks.contains(where: {
            $0.kind == .p && $0.label == "Cơ sở di truyền:" && $0.text.contains("(Đực)") && $0.text.contains("×") && $0.text.contains("F1")
        }))
        XCTAssertTrue(prepared.blocks.contains(where: {
            $0.kind == .li && $0.indent == 1 && $0.text.contains("1/8 AaBB : 2/8 AaBb")
        }))
        XCTAssertTrue(prepared.blocks.contains(where: { $0.kind == .todo && $0.checked && $0.text == "Ôn xong chương 1" }))
        XCTAssertTrue(prepared.blocks.contains(where: { $0.kind == .todo && !$0.checked && $0.text == "Làm bài tập bảng Punnett" }))
        XCTAssertTrue(prepared.blocks.contains(where: { $0.kind == .quote && $0.label == "Mẹo nhớ:" && $0.text.contains("2π/ω") }))
        XCTAssertTrue(prepared.blocks.contains(where: { $0.kind == .code && $0.text.contains("1/4 AB") }))
        XCTAssertTrue(prepared.blocks.contains(where: { $0.kind == .hr }))

        let table = try XCTUnwrap(prepared.blocks.first(where: { $0.kind == .table }))
        XCTAssertEqual(table.headers, ["Giao tử Cái/Đực", "1/4 AB", "1/4 Ab"])
        XCTAssertEqual(table.rows.count, 2)
        XCTAssertEqual(table.colWidths.count, 3)

        let obj = try XCTUnwrap(try JSONSerialization.jsonObject(with: prepared.bodyJsonData) as? [String: Any])
        XCTAssertEqual(obj["v"] as? Int, 2)
        XCTAssertNotNil(obj["b"] as? [[String: Any]])
    }

    func testBandSyncVersionGateForBlockMarkdown() {
        XCTAssertFalse(BandSyncEngine.supportsBlockMarkdown(version: "1.0.1"))
        XCTAssertFalse(BandSyncEngine.supportsBlockMarkdown(version: "1.0.3"))
        XCTAssertTrue(BandSyncEngine.supportsBlockMarkdown(version: "1.1.0"))
        XCTAssertTrue(BandSyncEngine.supportsBlockMarkdown(version: "2.0.0"))
    }
}
