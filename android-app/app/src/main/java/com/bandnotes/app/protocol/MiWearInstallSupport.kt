package com.bandnotes.app.protocol

import org.json.JSONObject
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.util.zip.ZipInputStream

data class RpkPackageMetadata(
    val packageName: String,
    val name: String,
    val versionCode: Int,
    val versionName: String,
    val hasCertificate: Boolean
)

object MiWearInstallSupport {
    fun parseRpkMetadata(rpkData: ByteArray): RpkPackageMetadata? {
        var manifestJson: JSONObject? = null
        var hasCert = false
        try {
            ZipInputStream(ByteArrayInputStream(rpkData)).use { zis ->
                var entry = zis.nextEntry
                while (entry != null) {
                    val lower = entry.name.lowercase()
                    if (lower == "manifest.json" || lower.endsWith("/manifest.json")) {
                        val content = zis.readBytes().toString(Charsets.UTF_8)
                        manifestJson = JSONObject(content)
                    } else if (lower.startsWith("meta-inf/cert")) {
                        hasCert = true
                    }
                    zis.closeEntry()
                    entry = zis.nextEntry
                }
            }
        } catch (_: Exception) {
            return null
        }

        val json = manifestJson ?: return null
        val pkg = json.optString("package", "").trim()
        if (pkg.isEmpty()) return null
        return RpkPackageMetadata(
            packageName = pkg,
            name = json.optString("name", pkg),
            versionCode = json.optInt("versionCode", 1),
            versionName = json.optString("versionName", "1.0.0"),
            hasCertificate = hasCert
        )
    }

    // Wrap ENTIRE remaining file into ONE Mass Block:
    // [0x00, 0x40] || md5(16B) || remainingLen(u32 LE) || slice || crc32_ieee(u32 LE)
    fun buildMassDataBlock(
        fileData: ByteArray,
        md5sum: ByteArray = MiWearCrypto.md5(fileData),
        resumeOffset: Int = 0
    ): ByteArray {
        val safeOffset = resumeOffset.coerceIn(0, fileData.size)
        val slice = fileData.copyOfRange(safeOffset, fileData.size)
        val out = ByteArrayOutputStream(2 + 16 + 4 + slice.size + 4)
        out.write(0x00)
        out.write(0x40)
        out.write(md5sum)
        val len = slice.size
        out.write(len and 0xFF)
        out.write((len ushr 8) and 0xFF)
        out.write((len ushr 16) and 0xFF)
        out.write((len ushr 24) and 0xFF)
        out.write(slice)
        val crc = MiWearCrypto.crc32IEEE(slice)
        out.write((crc and 0xFFL).toInt())
        out.write(((crc ushr 8) and 0xFFL).toInt())
        out.write(((crc ushr 16) and 0xFFL).toInt())
        out.write(((crc ushr 24) and 0xFFL).toInt())
        return out.toByteArray()
    }

    // Fragment Mass Block into <= 880B payloads prefixed with [totalFrags u16 LE][1-based idx u16 LE]
    fun fragmentMassBlock(massBlock: ByteArray, maxFragmentSize: Int = 880): List<ByteArray> {
        val payloadCap = maxOf(64, maxFragmentSize - 4)
        val total = maxOf(1, (massBlock.size + payloadCap - 1) / payloadCap)
        val result = ArrayList<ByteArray>(total)
        for (i in 0 until total) {
            val start = i * payloadCap
            val end = minOf(start + payloadCap, massBlock.size)
            val sliceLen = end - start
            val frag = ByteArray(4 + sliceLen)
            frag[0] = (total and 0xFF).toByte()
            frag[1] = ((total ushr 8) and 0xFF).toByte()
            val oneBased = i + 1
            frag[2] = (oneBased and 0xFF).toByte()
            frag[3] = ((oneBased ushr 8) and 0xFF).toByte()
            if (sliceLen > 0) {
                System.arraycopy(massBlock, start, frag, 4, sliceLen)
            }
            result.add(frag)
        }
        return result
    }

    fun describe(packet: MiWearParsedPacket): String {
        val parts = packet.fields.map { f ->
            when {
                f.varint != null -> "${f.number}=${f.varint}"
                f.bytes != null -> "${f.number}=${f.bytes.size}B:${MiWearCrypto.hexString(f.bytes, 14)}"
                f.fixed32 != null -> "${f.number}=f32:${f.fixed32}"
                else -> "${f.number}=?"
            }
        }
        return "type=${packet.type}, sub=${packet.subtype}, fields=[${parts.joinToString(", ")}]"
    }
}
