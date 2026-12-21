package com.bandnotes.app

import com.bandnotes.app.model.BandBlock
import com.bandnotes.app.model.BandManifestEntry
import com.bandnotes.app.model.BandRenderMode
import com.bandnotes.app.model.NoteItem
import com.bandnotes.app.service.BandSyncEngine
import com.bandnotes.app.service.TextProcessor
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TextProcessorAndSyncTest {
    @Test
    fun testMarkdownBlocksTablesAndFormulas() {
        val md = """
            # Ôn tập Di truyền học
            ## Câu 1. Phép lai hai tính trạng

            **Đáp án:**
            **Cơ sở di truyền:** Xét phép lai ${'$'}P: ♂ AaBb \times ♀ aabb${'$'} tạo ${'$'}F_1${'$'}.

            - **Quy ước gene:** A: hạt dài, a: hạt tròn.
              + Tỉ lệ kiểu gene: ${'$'}\frac{1}{8} AaBB : \frac{2}{8} AaBb${'$'}
            - [x] Ôn xong chương 1
            - [ ] Làm bài tập bảng Punnett

            > **Mẹo nhớ:** ${'$'}T = \frac{2\pi}{\omega}${'$'}

            ```
            GP: 1/4 AB : 1/4 Ab : 1/4 aB : 1/4 ab
            ```

            | Giao tử ♀\♂ | 1/4 AB | 1/4 Ab |
            | --- | --- | --- |
            | 1/2 aB | 1/8 AaBB | 1/8 AaBb |
            | 1/2 ab | 1/8 AaBb | 1/8 Aabb |

            ---
        """.trimIndent()

        val note = NoteItem(id = "n_bio", title = "Sinh 12", rawContent = md, renderMode = BandRenderMode.MARKDOWN)
        val prepared = TextProcessor.prepareForBand(note)

        assertTrue(prepared.blocks.any { it.kind == BandBlock.Kind.H1 && it.text == "Ôn tập Di truyền học" })
        assertTrue(prepared.blocks.any { it.kind == BandBlock.Kind.H2 && it.text == "Câu 1. Phép lai hai tính trạng" })
        assertTrue(prepared.blocks.any { it.kind == BandBlock.Kind.BOLD && it.text == "Đáp án:" })
        assertTrue(prepared.blocks.any {
            it.kind == BandBlock.Kind.P && it.label == "Cơ sở di truyền:" &&
                it.text.contains("(Đực)") && it.text.contains("×") && it.text.contains("F1")
        })
        assertTrue(prepared.blocks.any {
            it.kind == BandBlock.Kind.LI && it.indent == 1 && it.text.contains("1/8 AaBB : 2/8 AaBb")
        })
        assertTrue(prepared.blocks.any { it.kind == BandBlock.Kind.TODO && it.checked })
        assertTrue(prepared.blocks.any { it.kind == BandBlock.Kind.TODO && !it.checked })
        assertTrue(prepared.blocks.any { it.kind == BandBlock.Kind.QUOTE && it.label == "Mẹo nhớ:" && it.text.contains("2π/ω") })
        assertTrue(prepared.blocks.any { it.kind == BandBlock.Kind.CODE && it.text.contains("1/4 AB") })
        assertTrue(prepared.blocks.any { it.kind == BandBlock.Kind.HR })

        val table = prepared.blocks.firstOrNull { it.kind == BandBlock.Kind.TABLE }
        assertNotNull(table)
        assertEquals(listOf("Giao tử Cái/Đực", "1/4 AB", "1/4 Ab"), table!!.headers)
        assertEquals(2, table.rows.size)
        assertEquals(3, table.colWidths.size)

        val json = JSONObject(prepared.bodyJsonBytes.toString(Charsets.UTF_8))
        assertEquals(2, json.getInt("v"))
        assertTrue(json.getJSONArray("b").length() > 5)
    }

    @Test
    fun testRawPlainModePreservesRawCharacters() {
        val note = NoteItem(
            id = "n_raw",
            title = "Raw",
            rawContent = "# Không xóa **dấu sao**",
            stripMarkdown = false,
            renderMode = BandRenderMode.RAW_PLAIN
        )
        val prepared = TextProcessor.prepareForBand(note)
        assertEquals(listOf("# Không xóa **dấu sao**"), prepared.paragraphs)
    }

    @Test
    fun testDeltaSyncDiffAndVersionGate() {
        val n1 = NoteItem(id = "n1", title = "Giữ nguyên", rawContent = "Nội dung 1", tag = "A", isPinned = false, syncToBand = true)
        val n2 = NoteItem(id = "n2", title = "Đổi tiêu đề", rawContent = "Nội dung 2", tag = "B", isPinned = true, syncToBand = true)
        val n3 = NoteItem(id = "n3", title = "Bài mới", rawContent = "Nội dung mới", tag = "C", isPinned = false, syncToBand = true)
        val n4 = NoteItem(id = "n4", title = "Tắt sync", rawContent = "Ẩn khỏi Band", syncToBand = false)

        val p1 = TextProcessor.prepareForBand(n1)
        val p2Old = TextProcessor.prepareForBand(n2.copy(title = "Tiêu đề cũ", tag = "A", isPinned = false))

        val manifest = listOf(
            BandManifestEntry("n1", TextProcessor.encodeCombinedHash(p1), 0, "A", 100L),
            BandManifestEntry("n2", TextProcessor.encodeCombinedHash(p2Old), 0, "A", 100L),
            BandManifestEntry("n4", "old:hash", 0, "", 100L),
            BandManifestEntry("n_deleted", "dead:beef", 0, "", 100L)
        )

        val plan = BandSyncEngine.computeDeltaPlan(listOf(n1, n2, n3, n4), manifest)
        assertEquals(listOf("n3"), plan.toUpload.map { it.id })
        assertEquals(listOf("n2"), plan.toUpdateMeta.map { it.id })
        assertEquals(listOf("n4", "n_deleted"), plan.toDeleteIds)

        assertFalse(BandSyncEngine.supportsBlockMarkdown("1.0.3"))
        assertTrue(BandSyncEngine.supportsBlockMarkdown("1.1.0"))
        assertTrue(BandSyncEngine.supportsBlockMarkdown("2.0.0"))
    }
}
