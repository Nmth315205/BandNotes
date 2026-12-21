package com.bandnotes.app.service

import com.bandnotes.app.model.BandBlock
import com.bandnotes.app.model.BandRenderMode
import com.bandnotes.app.model.NoteItem
import com.bandnotes.app.model.PreparedBandNote
import com.bandnotes.app.protocol.MiWearCrypto
import org.json.JSONArray
import org.json.JSONObject

object TextProcessor {
    const val DEFAULT_MAX_PARAGRAPH_CHARS = 160

    fun normalizeFormulasForBand(input: String): String {
        var text = input
        text = text.replace(Regex("""\\d?frac\{([^{}]+)\}\{([^{}]+)\}"""), "$1/$2")

        val latexReplacements = listOf(
            Regex("""\\rightarrow""") to "→",
            Regex("""\\leftarrow""") to "←",
            Regex("""\\leftrightarrow""") to "↔",
            Regex("""\\Rightarrow""") to "⇒",
            Regex("""\\to\b""") to "→",
            Regex("""\\times\b""") to "×",
            Regex("""\\cdot\b""") to "·",
            Regex("""\\pm\b""") to "±",
            Regex("""\\leq?\b""") to "≤",
            Regex("""\\geq?\b""") to "≥",
            Regex("""\\neq?\b""") to "≠",
            Regex("""\\approx\b""") to "≈",
            Regex("""\\infty\b""") to "∞",
            Regex("""\\pi\b""") to "π",
            Regex("""\\omega\b""") to "ω",
            Regex("""\\Omega\b""") to "Ω",
            Regex("""\\alpha\b""") to "α",
            Regex("""\\beta\b""") to "β",
            Regex("""\\gamma\b""") to "γ",
            Regex("""\\delta\b""") to "δ",
            Regex("""\\Delta\b""") to "Δ",
            Regex("""\\lambda\b""") to "λ",
            Regex("""\\mu\b""") to "μ",
            Regex("""\\phi\b""") to "φ",
            Regex("""\\theta\b""") to "θ",
            Regex("""\\text\{([^{}]*)\}""") to "$1",
            Regex("""\\mathrm\{([^{}]*)\}""") to "$1"
        )
        for ((rx, repl) in latexReplacements) {
            text = text.replace(rx, repl)
        }

        text = text.replace(Regex("""([A-Za-z])_\{([A-Za-z0-9]+)\}"""), "$1$2")
        text = text.replace(Regex("""([A-Za-z])_([A-Za-z0-9])"""), "$1$2")
        text = text.replace(Regex("""\^\{2\}|\^2\b"""), "²")
        text = text.replace(Regex("""\^\{3\}|\^3\b"""), "³")
        text = text.replace(Regex("""\^\{([^{}]+)\}"""), "^$1")

        text = text.replace(Regex("""\$\$([^$]+)\$\$"""), "$1")
        text = text.replace(Regex("""(?<!\\)\$([^$\n]+)\$(?!\d)"""), "$1")

        val glyphMap = listOf(
            "♀\\♂" to "Cái/Đực",
            "♂\\♀" to "Đực/Cái",
            "♀/♂" to "Cái/Đực",
            "♂/♀" to "Đực/Cái",
            "♂" to "(Đực)",
            "♀" to "(Cái)",
            "₀" to "0", "₁" to "1", "₂" to "2", "₃" to "3", "₄" to "4",
            "₅" to "5", "₆" to "6", "₇" to "7", "₈" to "8", "₉" to "9",
            "½" to "1/2", "¼" to "1/4", "¾" to "3/4", "⅓" to "1/3", "⅔" to "2/3",
            "⅛" to "1/8", "⅜" to "3/8", "⅝" to "5/8", "⅞" to "7/8"
        )
        for ((src, dst) in glyphMap) {
            text = text.replace(src, dst)
        }
        return text
    }

    private fun cleanInlineMarkdown(input: String): String {
        var line = normalizeFormulasForBand(input)
        line = line.replace(Regex("""!\[([^\]]*)\]\([^)]+\)"""), "$1")
        line = line.replace(Regex("""\[([^\]]+)\]\([^)]+\)"""), "$1")
        line = line.replace(Regex("""\[\[[^|\]]+\|([^\]]+)\]\]"""), "$1")
        line = line.replace(Regex("""\[\[([^\]]+)\]\]"""), "$1")
        line = line.replace(Regex("""`([^`]+)`"""), "$1")
        line = line.replace(Regex("""\*\*\*([^*]+)\*\*\*"""), "$1")
        line = line.replace(Regex("""___([^_]+)___"""), "$1")
        line = line.replace(Regex("""\*\*([^*]+)\*\*"""), "$1")
        line = line.replace(Regex("""__([^_]+)__"""), "$1")
        line = line.replace(Regex("""(?<!\w)\*([^*]+)\*(?!\w)"""), "$1")
        line = line.replace(Regex("""(?<!\w)_([^_]+)_(?!\w)"""), "$1")
        line = line.replace(Regex("""~~([^~]+)~~"""), "$1")
        line = line.replace(Regex("""==([^=]+)=="""), "$1")
        line = line.replace(Regex("""\\([\\`*_{}\[\]()#+\-.!|>~])"""), "$1")
        line = line.replace(Regex("""[ \t]{2,}"""), " ").trim()
        return line
    }

    fun cleanMarkdown(input: String): String {
        var text = input.replace("\r\n", "\n").replace("\r", "\n")
        if (text.startsWith("---\n")) {
            val end = text.indexOf("\n---\n", startIndex = 4)
            if (end >= 0) text = text.substring(end + 5)
        }
        text = text.replace(Regex("""<!--[\s\S]*?-->"""), "")

        val outputLines = mutableListOf<String>()
        var inCodeFence = false

        for (rawLine in text.split("\n")) {
            val trimmed = rawLine.trim()
            if (trimmed.startsWith("```") || trimmed.startsWith("~~~")) {
                inCodeFence = !inCodeFence
                continue
            }
            if (inCodeFence) {
                outputLines.add(normalizeFormulasForBand(trimmed))
                continue
            }
            if (Regex("""^([-*_]\s*){3,}$""").matches(trimmed)) {
                outputLines.add("────────")
                continue
            }
            if (isTableSeparatorRow(trimmed)) continue

            var line = trimmed
            if (line.startsWith("|") && line.endsWith("|") && line.length > 2) {
                line = line.trim('|').split("|").map { it.trim() }.filter { it.isNotEmpty() }.joinToString(" · ")
            }
            line = line.replace(Regex("""^(>\s*)+"""), "")
            line = line.replace(Regex("""^#{1,6}\s+"""), "")
            line = when {
                Regex("""^[-*+]\s+\[[xX]\]\s+.*""").matches(line) ->
                    "☑ " + line.replace(Regex("""^[-*+]\s+\[[xX]\]\s+"""), "")
                Regex("""^[-*+]\s+\[\s\]\s+.*""").matches(line) ->
                    "☐ " + line.replace(Regex("""^[-*+]\s+\[\s\]\s+"""), "")
                Regex("""^[-*+]\s+.*""").matches(line) ->
                    "• " + line.replace(Regex("""^[-*+]\s+"""), "")
                else -> line
            }
            outputLines.add(cleanInlineMarkdown(line))
        }

        val collapsed = mutableListOf<String>()
        var prevBlank = true
        for (l in outputLines) {
            if (l.isEmpty()) {
                if (!prevBlank) collapsed.add("")
                prevBlank = true
            } else {
                collapsed.add(l)
                prevBlank = false
            }
        }
        while (collapsed.lastOrNull() == "") collapsed.removeAt(collapsed.lastIndex)
        return collapsed.joinToString("\n")
    }

    fun chunkIntoParagraphs(text: String, maxChars: Int = DEFAULT_MAX_PARAGRAPH_CHARS): List<String> {
        val normalized = text.replace("\r\n", "\n").replace("\r", "\n").trim()
        if (normalized.isEmpty()) return emptyList()
        val result = mutableListOf<String>()
        for (rawLine in normalized.split("\n")) {
            val line = rawLine.trim()
            if (line.isEmpty()) continue
            if (line.length <= maxChars) result.add(line)
            else result.addAll(splitLongLine(line, maxChars))
        }
        return result
    }

    private fun splitLongLine(line: String, maxChars: Int): List<String> {
        val chunks = mutableListOf<String>()
        var remaining = line
        while (remaining.length > maxChars) {
            val window = remaining.substring(0, maxChars)
            val punct = window.lastIndexOfAny(charArrayOf('.', '!', '?', ';'))
            val space = window.lastIndexOf(' ')
            val splitIdx = when {
                punct > maxChars / 2 -> punct + 1
                space > 0 -> space
                else -> maxChars
            }
            val piece = remaining.substring(0, splitIdx).trim()
            if (piece.isNotEmpty()) chunks.add(piece)
            remaining = remaining.substring(splitIdx).trimStart()
        }
        if (remaining.isNotEmpty()) chunks.add(remaining)
        return chunks
    }

    private fun splitLeadingBoldLabel(raw: String): Pair<String, String>? {
        val match = Regex("""^\*\*([^*]{1,48})\*\*\s+(.+)$""").find(raw) ?: return null
        val label = cleanInlineMarkdown(match.groupValues[1])
        val body = cleanInlineMarkdown(match.groupValues[2])
        if (label.isEmpty() || body.isEmpty()) return null
        return label to body
    }

    private fun isWholeLineBold(trimmed: String): Boolean {
        if (trimmed.startsWith("**") && trimmed.endsWith("**") && trimmed.length > 4) {
            return !trimmed.substring(2, trimmed.length - 2).contains("**")
        }
        if (trimmed.startsWith("__") && trimmed.endsWith("__") && trimmed.length > 4) {
            return !trimmed.substring(2, trimmed.length - 2).contains("__")
        }
        return false
    }

    private fun isTableSeparatorRow(trimmed: String): Boolean =
        Regex("""^\|?(\s*:?-{3,}:?\s*\|)+\s*:?-{3,}:?\s*\|?$""").matches(trimmed)

    private fun parseTableCells(trimmed: String): List<String> {
        var w = trimmed
        if (w.startsWith("|")) w = w.substring(1)
        if (w.endsWith("|")) w = w.substring(0, w.length - 1)
        return w.split("|").map { cleanInlineMarkdown(it.trim()) }
    }

    fun parseMarkdownBlocks(input: String, maxParagraphChars: Int = 180): List<BandBlock> {
        var text = input.replace("\r\n", "\n").replace("\r", "\n")
        if (text.startsWith("---\n")) {
            val end = text.indexOf("\n---\n", startIndex = 4)
            if (end >= 0) text = text.substring(end + 5)
        }
        text = text.replace(Regex("""<!--[\s\S]*?-->"""), "")

        val lines = text.split("\n")
        val blocks = mutableListOf<BandBlock>()
        var idx = 0

        while (idx < lines.size) {
            val rawLine = lines[idx]
            val trimmed = rawLine.trim()
            if (trimmed.isEmpty()) {
                idx++
                continue
            }

            // 1. Fenced code block
            if (trimmed.startsWith("```") || trimmed.startsWith("~~~")) {
                val fence = if (trimmed.startsWith("```")) "```" else "~~~"
                idx++
                val codeLines = mutableListOf<String>()
                while (idx < lines.size) {
                    val cur = lines[idx]
                    if (cur.trim().startsWith(fence)) {
                        idx++
                        break
                    }
                    codeLines.add(normalizeFormulasForBand(cur))
                    idx++
                }
                val joined = codeLines.joinToString("\n").trim('\n', '\r')
                if (joined.isNotEmpty()) {
                    for (part in joined.split("\n").chunked(10)) {
                        blocks.add(BandBlock(kind = BandBlock.Kind.CODE, text = part.joinToString("\n")))
                    }
                }
                continue
            }

            // 2. Markdown Table
            if (trimmed.contains("|") && idx + 1 < lines.size && isTableSeparatorRow(lines[idx + 1].trim())) {
                val headers = parseTableCells(trimmed).toMutableList()
                idx += 2
                val rows = mutableListOf<List<String>>()
                while (idx < lines.size) {
                    val rTrim = lines[idx].trim()
                    if (rTrim.isEmpty() || !rTrim.contains("|") || isTableSeparatorRow(rTrim)) break
                    rows.add(parseTableCells(rTrim))
                    idx++
                }
                val colCount = maxOf(headers.size, rows.maxOfOrNull { it.size } ?: 0)
                if (colCount > 0) {
                    while (headers.size < colCount) headers.add("")
                    val normRows = rows.map { row ->
                        List(colCount) { c -> row.getOrElse(c) { "" } }
                    }
                    val colWidths = List(colCount) { c ->
                        var maxLen = headers[c].length
                        for (row in normRows) maxLen = maxOf(maxLen, row[c].length)
                        (maxLen * 9 + 18).coerceIn(58, 132)
                    }
                    blocks.add(
                        BandBlock(
                            kind = BandBlock.Kind.TABLE,
                            headers = headers.take(colCount),
                            rows = normRows,
                            colWidths = colWidths
                        )
                    )
                    continue
                }
            }

            // 3. Horizontal rule
            if (Regex("""^([-*_]\s*){3,}$""").matches(trimmed)) {
                blocks.add(BandBlock(kind = BandBlock.Kind.HR))
                idx++
                continue
            }

            // 4. Headings
            val headingMatch = Regex("""^(#{1,6})\s+(.+)$""").find(trimmed)
            if (headingMatch != null) {
                val level = headingMatch.groupValues[1].length
                val heading = cleanInlineMarkdown(headingMatch.groupValues[2])
                if (heading.isNotEmpty()) {
                    val kind = when (level) {
                        1 -> BandBlock.Kind.H1
                        2 -> BandBlock.Kind.H2
                        else -> BandBlock.Kind.H3
                    }
                    blocks.add(BandBlock(kind = kind, text = heading))
                }
                idx++
                continue
            }

            // 5. Blockquote
            if (trimmed.startsWith(">")) {
                val innerRaw = trimmed.replace(Regex("""^(>\s*)+"""), "")
                val split = splitLeadingBoldLabel(innerRaw)
                if (split != null) {
                    blocks.add(BandBlock(kind = BandBlock.Kind.QUOTE, text = split.second, label = split.first))
                } else {
                    val clean = cleanInlineMarkdown(innerRaw)
                    if (clean.isNotEmpty()) blocks.add(BandBlock(kind = BandBlock.Kind.QUOTE, text = clean))
                }
                idx++
                continue
            }

            var leadingSpaces = 0
            for (ch in rawLine) {
                if (ch == ' ') leadingSpaces += 1
                else if (ch == '\t') leadingSpaces += 4
                else break
            }
            val indentLevel = if (leadingSpaces >= 2) 1 else 0

            // 6. Checklist
            val doneMatch = Regex("""^[-*+]\s+\[[xX]\]\s+(.+)$""").find(trimmed)
            if (doneMatch != null) {
                val clean = cleanInlineMarkdown(doneMatch.groupValues[1])
                if (clean.isNotEmpty()) {
                    blocks.add(BandBlock(kind = BandBlock.Kind.TODO, text = clean, indent = indentLevel, checked = true))
                }
                idx++
                continue
            }
            val openMatch = Regex("""^[-*+]\s+\[\s\]\s+(.+)$""").find(trimmed)
            if (openMatch != null) {
                val clean = cleanInlineMarkdown(openMatch.groupValues[1])
                if (clean.isNotEmpty()) {
                    blocks.add(BandBlock(kind = BandBlock.Kind.TODO, text = clean, indent = indentLevel, checked = false))
                }
                idx++
                continue
            }

            // 7. Unordered list
            val bulletMatch = Regex("""^[-*+•◦]\s+(.+)$""").find(trimmed)
            if (bulletMatch != null) {
                val rawBody = bulletMatch.groupValues[1]
                val marker = if (indentLevel > 0) "◦" else "•"
                val split = splitLeadingBoldLabel(rawBody)
                if (split != null) {
                    blocks.add(BandBlock(kind = BandBlock.Kind.LI, text = split.second, label = split.first, marker = marker, indent = indentLevel))
                } else {
                    val clean = cleanInlineMarkdown(rawBody)
                    if (clean.isNotEmpty()) {
                        blocks.add(BandBlock(kind = BandBlock.Kind.LI, text = clean, marker = marker, indent = indentLevel))
                    }
                }
                idx++
                continue
            }

            // 8. Ordered / lettered list
            val orderedMatch = Regex("""^(\d+[.)]|[a-zA-Z]\))\s+(.+)$""").find(trimmed)
            if (orderedMatch != null) {
                val marker = orderedMatch.groupValues[1]
                val rawBody = orderedMatch.groupValues[2]
                val split = splitLeadingBoldLabel(rawBody)
                if (split != null) {
                    blocks.add(BandBlock(kind = BandBlock.Kind.LI, text = split.second, label = split.first, marker = marker, indent = indentLevel))
                } else {
                    val clean = cleanInlineMarkdown(rawBody)
                    if (clean.isNotEmpty()) {
                        blocks.add(BandBlock(kind = BandBlock.Kind.LI, text = clean, marker = marker, indent = indentLevel))
                    }
                }
                idx++
                continue
            }

            // 9. Standalone bold line
            if (isWholeLineBold(trimmed)) {
                val clean = cleanInlineMarkdown(trimmed)
                if (clean.isNotEmpty()) blocks.add(BandBlock(kind = BandBlock.Kind.BOLD, text = clean))
                idx++
                continue
            }

            // 10. Paragraph with bold lead-in label
            val split = splitLeadingBoldLabel(trimmed)
            if (split != null) {
                val chunks = if (split.second.length <= maxParagraphChars) listOf(split.second)
                else splitLongLine(split.second, maxParagraphChars)
                chunks.forEachIndexed { ci, piece ->
                    blocks.add(BandBlock(kind = BandBlock.Kind.P, text = piece, label = if (ci == 0) split.first else ""))
                }
                idx++
                continue
            }

            // 11. Standard paragraph
            val clean = cleanInlineMarkdown(trimmed)
            if (clean.isNotEmpty()) {
                val chunks = if (clean.length <= maxParagraphChars) listOf(clean)
                else splitLongLine(clean, maxParagraphChars)
                for (piece in chunks) blocks.add(BandBlock(kind = BandBlock.Kind.P, text = piece))
            }
            idx++
        }

        return blocks
    }

    fun prepareForBand(note: NoteItem): PreparedBandNote {
        val title = note.title.trim().ifEmpty { "Không tiêu đề" }
        val tag = note.tag.trim()
        val pin = if (note.isPinned) 1 else 0

        val blocks: List<BandBlock>
        val paragraphs: List<String>
        val bodyObj = JSONObject()

        when (note.renderMode) {
            BandRenderMode.MARKDOWN -> {
                blocks = parseMarkdownBlocks(note.rawContent)
                paragraphs = blocks.mapNotNull { it.plainFallbackText.ifEmpty { null } }
                val bArr = JSONArray()
                for (b in blocks) bArr.put(b.toJson())
                bodyObj.put("v", 2)
                bodyObj.put("id", note.id)
                bodyObj.put("b", bArr)
            }
            BandRenderMode.CLEAN_PLAIN -> {
                val cleaned = cleanMarkdown(note.rawContent)
                paragraphs = chunkIntoParagraphs(cleaned)
                blocks = paragraphs.map { BandBlock(kind = BandBlock.Kind.P, text = it) }
                bodyObj.put("id", note.id)
                bodyObj.put("p", JSONArray(paragraphs))
            }
            BandRenderMode.RAW_PLAIN -> {
                paragraphs = chunkIntoParagraphs(note.rawContent)
                blocks = paragraphs.map { BandBlock(kind = BandBlock.Kind.P, text = it) }
                bodyObj.put("id", note.id)
                bodyObj.put("p", JSONArray(paragraphs))
            }
        }

        val bodyBytes = bodyObj.toString().toByteArray(Charsets.UTF_8)
        val contentHash = shortHash(bodyBytes)
        val fullHash = shortHash("$title|$tag|$pin|$contentHash".toByteArray(Charsets.UTF_8))
        val charCount = blocks.sumOf { it.approxCharCount }

        return PreparedBandNote(
            id = note.id,
            title = title,
            tag = tag,
            pin = pin,
            renderMode = note.renderMode,
            blocks = blocks,
            paragraphs = paragraphs,
            contentHash = contentHash,
            fullHash = fullHash,
            charCount = charCount,
            bodyJsonBytes = bodyBytes
        )
    }

    fun encodeLegacyPlainBodyJson(item: PreparedBandNote): ByteArray {
        val obj = JSONObject()
        obj.put("id", item.id)
        obj.put("p", JSONArray(item.paragraphs))
        return obj.toString().toByteArray(Charsets.UTF_8)
    }

    fun encodeCombinedHash(note: PreparedBandNote): String = "${note.contentHash}:${note.fullHash}"

    fun splitCombinedHash(combined: String): Pair<String, String> {
        val idx = combined.indexOf(':')
        return if (idx >= 0) combined.substring(0, idx) to combined.substring(idx + 1)
        else combined to combined
    }

    private fun shortHash(data: ByteArray): String =
        MiWearCrypto.hexString(MiWearCrypto.sha256(data), maxBytes = 8)
}
