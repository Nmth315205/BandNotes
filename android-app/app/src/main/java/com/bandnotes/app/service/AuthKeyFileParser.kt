package com.bandnotes.app.service

import com.bandnotes.app.model.ExtractedBandCredential
import com.bandnotes.app.protocol.MiWearCrypto
import java.io.ByteArrayInputStream
import java.util.zip.ZipInputStream

object AuthKeyFileParser {
    private val keyHexRegex = Regex(
        """(?i)(?:encrypt_?key|auth_?key|connect_?key|communicate_?key|bind_?key|ble_?key|token)["'\s:=]+([0-9a-f]{32})\b"""
    )
    private val keyBase64Regex = Regex(
        """(?i)(?:encrypt_?key|auth_?key|connect_?key|communicate_?key|bind_?key)["'\s:=]+([A-Za-z0-9+/]{22}==)"""
    )
    private val macRegex = Regex("""([0-9A-Fa-f]{2}(?::[0-9A-Fa-f]{2}){5})""")
    private val modelRegex = Regex("""(miwear\.watch\.[a-zA-Z0-9._-]+|hmpace\.[a-zA-Z0-9._-]+|Xiaomi Smart Band [0-9A-Za-z ]+)""")

    fun parseBytes(data: ByteArray, fileName: String = "file"): List<ExtractedBandCredential> {
        val found = linkedMapOf<String, ExtractedBandCredential>()
        val isZip = data.size >= 4 && data[0] == 0x50.toByte() && data[1] == 0x4B.toByte()
        if (isZip) {
            try {
                ZipInputStream(ByteArrayInputStream(data)).use { zis ->
                    var entry = zis.nextEntry
                    while (entry != null) {
                        if (!entry.isDirectory && entry.size <= 4 * 1024 * 1024) {
                            val bytes = zis.readBytes()
                            extractFromRawBlob(bytes, entry.name, found)
                        }
                        zis.closeEntry()
                        entry = zis.nextEntry
                    }
                }
            } catch (_: Exception) {
                // Fall back to scanning raw bytes
            }
        }
        extractFromRawBlob(data, fileName, found)
        return found.values.toList()
    }

    private fun extractFromRawBlob(
        data: ByteArray,
        sourceName: String,
        out: MutableMap<String, ExtractedBandCredential>
    ) {
        // Scan up to the last 1MB for text/JSON/SQLite strings
        val slice = if (data.size > 1_048_576) data.copyOfRange(data.size - 1_048_576, data.size) else data
        val text = String(slice, Charsets.ISO_8859_1)
        val defaultRegion = inferRegion(sourceName, text)

        for (m in keyHexRegex.findAll(text)) {
            val hex = m.groupValues[1].lowercase()
            if (hex == "0".repeat(32) || hex == "f".repeat(32)) continue
            addMatch(hex, m.range.first, text, defaultRegion, sourceName, out)
        }
        for (m in keyBase64Regex.findAll(text)) {
            val raw = MiWearCrypto.parseAuthKeyData(m.groupValues[1]) ?: continue
            val hex = MiWearCrypto.hexString(raw)
            if (hex == "0".repeat(32) || hex == "f".repeat(32)) continue
            addMatch(hex, m.range.first, text, defaultRegion, sourceName, out)
        }
    }

    private fun addMatch(
        hex: String,
        pos: Int,
        fullText: String,
        defaultRegion: String,
        sourceName: String,
        out: MutableMap<String, ExtractedBandCredential>
    ) {
        val start = maxOf(0, pos - 280)
        val end = minOf(fullText.length, pos + 280)
        val window = fullText.substring(start, end)
        val mac = macRegex.find(window)?.groupValues?.get(1)?.uppercase() ?: ""
        val model = modelRegex.find(window)?.groupValues?.get(1)?.trim() ?: "Xiaomi Band"
        val region = inferRegion(sourceName, window).ifEmpty { defaultRegion }

        if (!out.containsKey(hex)) {
            out[hex] = ExtractedBandCredential(
                name = model,
                macAddress = mac,
                authKeyHex = hex,
                region = region,
                source = sourceName
            )
        }
    }

    private fun inferRegion(name: String, sample: String): String {
        val lower = "$name $sample".lowercase()
        return when {
            lower.contains("registerlist_cn") || lower.contains("\"cn\"") || lower.contains("_cn") -> "CN"
            lower.contains("registerlist_sg") || lower.contains("registerlist_de") ||
                lower.contains("registerlist_us") || lower.contains("global") || lower.contains("\"gl\"") -> "GL"
            else -> "CN"
        }
    }
}
