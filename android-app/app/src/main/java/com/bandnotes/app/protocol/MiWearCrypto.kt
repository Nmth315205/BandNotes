package com.bandnotes.app.protocol

import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.Mac
import javax.crypto.spec.IvParameterSpec
import javax.crypto.spec.SecretKeySpec

data class MiWearSessionKeys(
    val decKey: ByteArray,    // Watch -> Phone (16B)
    val encKey: ByteArray,    // Phone -> Watch (16B)
    val decNonce: ByteArray,  // Watch -> Phone prefix (4B)
    val encNonce: ByteArray   // Phone -> Watch prefix (4B)
) {
    override fun equals(other: Any?): Boolean {
        if (this === other) return true
        if (other !is MiWearSessionKeys) return false
        return decKey.contentEquals(other.decKey) &&
            encKey.contentEquals(other.encKey) &&
            decNonce.contentEquals(other.decNonce) &&
            encNonce.contentEquals(other.encNonce)
    }

    override fun hashCode(): Int {
        var r = decKey.contentHashCode()
        r = 31 * r + encKey.contentHashCode()
        r = 31 * r + decNonce.contentHashCode()
        r = 31 * r + encNonce.contentHashCode()
        return r
    }
}

enum class MiWearPostAuthCipherMode(val label: String) {
    VELA_V5_CTR("VelaV5-CTR(IV=key)"),
    MIWEAR_CTR_NONCE_BE("MiWear-CTR(IV=nonce+BE)"),
    MIWEAR_CTR_NONCE_LE("MiWear-CTR(IV=nonce+LE)"),
    CCM_SEQUENCE_LE("MiWear-CCM(ctr=seq)"),
    CCM_COUNTER_0("MiWear-CCM(ctr=0)"),
    CCM_COUNTER_1("MiWear-CCM(ctr=1)"),
    CCM_COUNTER_0_BE("MiWear-CCM(ctr=0,BE)"),
    CCM_TAG8_LE("MiWear-CCM(tag=8)"),
    MIWEAR_CTR_ZERO_IV("MiWear-CTR(IV=0)"),
    PLAIN("Plain(op=1)");

    val isEncrypted: Boolean
        get() = this != PLAIN

    val isCCM: Boolean
        get() = when (this) {
            CCM_SEQUENCE_LE, CCM_COUNTER_0, CCM_COUNTER_1, CCM_COUNTER_0_BE, CCM_TAG8_LE -> true
            else -> false
        }
}

object MiWearCrypto {
    private val secureRandom = SecureRandom()

    private val crc32Table: IntArray = IntArray(256) { i ->
        var c = i
        repeat(8) {
            c = if ((c and 1) != 0) (0xEDB88320.toInt() xor (c ushr 1)) else (c ushr 1)
        }
        c
    }

    // CRC-16/ARC (poly 0xA001 reflected, init 0x0000, xorout 0x0000)
    fun crc16ARC(data: ByteArray): Int {
        var crc = 0x0000
        for (b in data) {
            crc = crc xor (b.toInt() and 0xFF)
            repeat(8) {
                crc = if ((crc and 0x0001) != 0) {
                    (crc ushr 1) xor 0xA001
                } else {
                    crc ushr 1
                }
            }
        }
        return crc and 0xFFFF
    }

    // CRC-32 IEEE (poly 0xEDB88320 reflected, init 0xFFFFFFFF, xorout 0xFFFFFFFF)
    fun crc32IEEE(data: ByteArray): Long {
        var crc = 0xFFFFFFFF.toInt()
        for (b in data) {
            val idx = (crc xor (b.toInt() and 0xFF)) and 0xFF
            crc = crc32Table[idx] xor (crc ushr 8)
        }
        return (crc xor 0xFFFFFFFF.toInt()).toLong() and 0xFFFFFFFFL
    }

    fun md5(data: ByteArray): ByteArray =
        MessageDigest.getInstance("MD5").digest(data)

    fun sha256(data: ByteArray): ByteArray =
        MessageDigest.getInstance("SHA-256").digest(data)

    fun hmacSha256(key: ByteArray, message: ByteArray): ByteArray {
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(key, "HmacSHA256"))
        return mac.doFinal(message)
    }

    fun randomBytes(count: Int): ByteArray =
        ByteArray(count).also { secureRandom.nextBytes(it) }

    // HKDF-SHA256 ("miwear-auth", L=64)
    fun deriveSessionKeys(
        authKey: ByteArray,
        phoneNonce: ByteArray,
        watchNonce: ByteArray
    ): MiWearSessionKeys {
        val salt = phoneNonce + watchNonce
        val prk = hmacSha256(key = salt, message = authKey)
        val info = "miwear-auth".toByteArray(Charsets.US_ASCII)

        val t1 = hmacSha256(key = prk, message = info + byteArrayOf(0x01))
        val t2 = hmacSha256(key = prk, message = t1 + info + byteArrayOf(0x02))
        val okm = t1 + t2

        return MiWearSessionKeys(
            decKey = okm.copyOfRange(0, 16),
            encKey = okm.copyOfRange(16, 32),
            decNonce = okm.copyOfRange(32, 36),
            encNonce = okm.copyOfRange(36, 40)
        )
    }

    private fun aes128ECBBlock(block: ByteArray, key: ByteArray): ByteArray {
        val cipher = Cipher.getInstance("AES/ECB/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"))
        return cipher.doFinal(block)
    }

    // AES-128-CTR (Big-Endian counter, NoPadding)
    fun aes128CTR(data: ByteArray, key: ByteArray, iv: ByteArray): ByteArray {
        if (data.isEmpty()) return ByteArray(0)
        val cipher = Cipher.getInstance("AES/CTR/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"), IvParameterSpec(iv))
        return cipher.doFinal(data)
    }

    fun buildCTRNonceIV(prefix4: ByteArray, counter: Long, bigEndian: Boolean): ByteArray {
        val iv = ByteArray(16)
        val copyLen = minOf(4, prefix4.size)
        System.arraycopy(prefix4, 0, iv, 0, copyLen)
        if (bigEndian) {
            iv[12] = ((counter ushr 24) and 0xFF).toByte()
            iv[13] = ((counter ushr 16) and 0xFF).toByte()
            iv[14] = ((counter ushr 8) and 0xFF).toByte()
            iv[15] = (counter and 0xFF).toByte()
        } else {
            iv[8] = (counter and 0xFF).toByte()
            iv[9] = ((counter ushr 8) and 0xFF).toByte()
            iv[10] = ((counter ushr 16) and 0xFF).toByte()
            iv[11] = ((counter ushr 24) and 0xFF).toByte()
        }
        return iv
    }

    // AES-128-CCM (RFC 3610: 12B nonce, L=3, 4B/8B tag, empty AAD)
    fun buildCCMNonce(
        prefix4: ByteArray,
        counter: Long,
        bigEndianCounter: Boolean = false
    ): ByteArray {
        val nonce = ByteArray(12)
        val copyLen = minOf(4, prefix4.size)
        System.arraycopy(prefix4, 0, nonce, 0, copyLen)
        if (bigEndianCounter) {
            nonce[8] = ((counter ushr 24) and 0xFF).toByte()
            nonce[9] = ((counter ushr 16) and 0xFF).toByte()
            nonce[10] = ((counter ushr 8) and 0xFF).toByte()
            nonce[11] = (counter and 0xFF).toByte()
        } else {
            nonce[8] = (counter and 0xFF).toByte()
            nonce[9] = ((counter ushr 8) and 0xFF).toByte()
            nonce[10] = ((counter ushr 16) and 0xFF).toByte()
            nonce[11] = ((counter ushr 24) and 0xFF).toByte()
        }
        return nonce
    }

    fun aes128CCMEncrypt(
        plaintext: ByteArray,
        key: ByteArray,
        noncePrefix4: ByteArray,
        counter: Long,
        tagLength: Int = 4,
        bigEndianCounter: Boolean = false
    ): ByteArray {
        val nonce12 = buildCCMNonce(noncePrefix4, counter, bigEndianCounter)
        val length = plaintext.size
        val mPrime = (tagLength - 2) / 2

        val b0 = ByteArray(16)
        b0[0] = ((mPrime shl 3) or 0x02).toByte()
        System.arraycopy(nonce12, 0, b0, 1, 12)
        b0[13] = ((length ushr 16) and 0xFF).toByte()
        b0[14] = ((length ushr 8) and 0xFF).toByte()
        b0[15] = (length and 0xFF).toByte()

        var x = aes128ECBBlock(b0, key)
        var offset = 0
        while (offset < length) {
            val block = ByteArray(16)
            val chunk = minOf(16, length - offset)
            for (i in 0 until chunk) {
                block[i] = ((plaintext[offset + i].toInt() and 0xFF) xor (x[i].toInt() and 0xFF)).toByte()
            }
            for (i in chunk until 16) {
                block[i] = x[i]
            }
            x = aes128ECBBlock(block, key)
            offset += 16
        }
        val rawTag = x.copyOfRange(0, tagLength)

        val a0 = ByteArray(16)
        a0[0] = 0x02
        System.arraycopy(nonce12, 0, a0, 1, 12)
        val s0 = aes128ECBBlock(a0, key)
        val encTag = ByteArray(tagLength) { i ->
            ((rawTag[i].toInt() and 0xFF) xor (s0[i].toInt() and 0xFF)).toByte()
        }

        val ciphertext = ByteArray(length)
        var blockIdx = 1
        offset = 0
        while (offset < length) {
            val ai = ByteArray(16)
            ai[0] = 0x02
            System.arraycopy(nonce12, 0, ai, 1, 12)
            ai[13] = ((blockIdx ushr 16) and 0xFF).toByte()
            ai[14] = ((blockIdx ushr 8) and 0xFF).toByte()
            ai[15] = (blockIdx and 0xFF).toByte()
            val si = aes128ECBBlock(ai, key)
            val chunk = minOf(16, length - offset)
            for (i in 0 until chunk) {
                ciphertext[offset + i] = ((plaintext[offset + i].toInt() and 0xFF) xor (si[i].toInt() and 0xFF)).toByte()
            }
            offset += 16
            blockIdx += 1
        }

        return ciphertext + encTag
    }

    fun aes128CCMDecrypt(
        ciphertextWithTag: ByteArray,
        key: ByteArray,
        noncePrefix4: ByteArray,
        counter: Long,
        tagLength: Int = 4,
        bigEndianCounter: Boolean = false
    ): ByteArray? {
        if (ciphertextWithTag.size < tagLength) return null
        val nonce12 = buildCCMNonce(noncePrefix4, counter, bigEndianCounter)
        val length = ciphertextWithTag.size - tagLength
        val ctBytes = ciphertextWithTag.copyOfRange(0, length)
        val encTag = ciphertextWithTag.copyOfRange(length, ciphertextWithTag.size)
        val mPrime = (tagLength - 2) / 2

        val a0 = ByteArray(16)
        a0[0] = 0x02
        System.arraycopy(nonce12, 0, a0, 1, 12)
        val s0 = aes128ECBBlock(a0, key)
        val expectedTag = ByteArray(tagLength) { i ->
            ((encTag[i].toInt() and 0xFF) xor (s0[i].toInt() and 0xFF)).toByte()
        }

        val plaintext = ByteArray(length)
        var blockIdx = 1
        var offset = 0
        while (offset < length) {
            val ai = ByteArray(16)
            ai[0] = 0x02
            System.arraycopy(nonce12, 0, ai, 1, 12)
            ai[13] = ((blockIdx ushr 16) and 0xFF).toByte()
            ai[14] = ((blockIdx ushr 8) and 0xFF).toByte()
            ai[15] = (blockIdx and 0xFF).toByte()
            val si = aes128ECBBlock(ai, key)
            val chunk = minOf(16, length - offset)
            for (i in 0 until chunk) {
                plaintext[offset + i] = ((ctBytes[offset + i].toInt() and 0xFF) xor (si[i].toInt() and 0xFF)).toByte()
            }
            offset += 16
            blockIdx += 1
        }

        val b0 = ByteArray(16)
        b0[0] = ((mPrime shl 3) or 0x02).toByte()
        System.arraycopy(nonce12, 0, b0, 1, 12)
        b0[13] = ((length ushr 16) and 0xFF).toByte()
        b0[14] = ((length ushr 8) and 0xFF).toByte()
        b0[15] = (length and 0xFF).toByte()

        var x = aes128ECBBlock(b0, key)
        offset = 0
        while (offset < length) {
            val block = ByteArray(16)
            val chunk = minOf(16, length - offset)
            for (i in 0 until chunk) {
                block[i] = ((plaintext[offset + i].toInt() and 0xFF) xor (x[i].toInt() and 0xFF)).toByte()
            }
            for (i in chunk until 16) {
                block[i] = x[i]
            }
            x = aes128ECBBlock(block, key)
            offset += 16
        }

        var diff = 0
        for (i in 0 until tagLength) {
            diff = diff or ((x[i].toInt() and 0xFF) xor (expectedTag[i].toInt() and 0xFF))
        }
        return if (diff == 0) plaintext else null
    }

    fun encryptPostAuth(
        plaintext: ByteArray,
        keys: MiWearSessionKeys,
        mode: MiWearPostAuthCipherMode,
        counter: Long,
        frameSequence: Int
    ): ByteArray {
        return when (mode) {
            MiWearPostAuthCipherMode.VELA_V5_CTR ->
                aes128CTR(plaintext, keys.encKey, keys.encKey)
            MiWearPostAuthCipherMode.MIWEAR_CTR_NONCE_BE ->
                aes128CTR(plaintext, keys.encKey, buildCTRNonceIV(keys.encNonce, counter, bigEndian = true))
            MiWearPostAuthCipherMode.MIWEAR_CTR_NONCE_LE ->
                aes128CTR(plaintext, keys.encKey, buildCTRNonceIV(keys.encNonce, counter, bigEndian = false))
            MiWearPostAuthCipherMode.MIWEAR_CTR_ZERO_IV ->
                aes128CTR(plaintext, keys.encKey, ByteArray(16))
            MiWearPostAuthCipherMode.CCM_SEQUENCE_LE ->
                aes128CCMEncrypt(plaintext, keys.encKey, keys.encNonce, (frameSequence and 0xFF).toLong(), tagLength = 4, bigEndianCounter = false)
            MiWearPostAuthCipherMode.CCM_COUNTER_0 ->
                aes128CCMEncrypt(plaintext, keys.encKey, keys.encNonce, counter, tagLength = 4, bigEndianCounter = false)
            MiWearPostAuthCipherMode.CCM_COUNTER_1 ->
                aes128CCMEncrypt(plaintext, keys.encKey, keys.encNonce, (counter + 1L) and 0xFFFFFFFFL, tagLength = 4, bigEndianCounter = false)
            MiWearPostAuthCipherMode.CCM_COUNTER_0_BE ->
                aes128CCMEncrypt(plaintext, keys.encKey, keys.encNonce, counter, tagLength = 4, bigEndianCounter = true)
            MiWearPostAuthCipherMode.CCM_TAG8_LE ->
                aes128CCMEncrypt(plaintext, keys.encKey, keys.encNonce, counter, tagLength = 8, bigEndianCounter = false)
            MiWearPostAuthCipherMode.PLAIN ->
                plaintext
        }
    }

    fun decryptPostAuth(
        ciphertext: ByteArray,
        keys: MiWearSessionKeys,
        mode: MiWearPostAuthCipherMode,
        counter: Long,
        frameSequence: Int
    ): ByteArray? {
        return when (mode) {
            MiWearPostAuthCipherMode.VELA_V5_CTR ->
                aes128CTR(ciphertext, keys.decKey, keys.decKey)
            MiWearPostAuthCipherMode.MIWEAR_CTR_NONCE_BE ->
                aes128CTR(ciphertext, keys.decKey, buildCTRNonceIV(keys.decNonce, counter, bigEndian = true))
            MiWearPostAuthCipherMode.MIWEAR_CTR_NONCE_LE ->
                aes128CTR(ciphertext, keys.decKey, buildCTRNonceIV(keys.decNonce, counter, bigEndian = false))
            MiWearPostAuthCipherMode.MIWEAR_CTR_ZERO_IV ->
                aes128CTR(ciphertext, keys.decKey, ByteArray(16))
            MiWearPostAuthCipherMode.CCM_SEQUENCE_LE ->
                aes128CCMDecrypt(ciphertext, keys.decKey, keys.decNonce, (frameSequence and 0xFF).toLong(), tagLength = 4, bigEndianCounter = false)
            MiWearPostAuthCipherMode.CCM_COUNTER_0 ->
                aes128CCMDecrypt(ciphertext, keys.decKey, keys.decNonce, counter, tagLength = 4, bigEndianCounter = false)
            MiWearPostAuthCipherMode.CCM_COUNTER_1 ->
                aes128CCMDecrypt(ciphertext, keys.decKey, keys.decNonce, (counter + 1L) and 0xFFFFFFFFL, tagLength = 4, bigEndianCounter = false)
            MiWearPostAuthCipherMode.CCM_COUNTER_0_BE ->
                aes128CCMDecrypt(ciphertext, keys.decKey, keys.decNonce, counter, tagLength = 4, bigEndianCounter = true)
            MiWearPostAuthCipherMode.CCM_TAG8_LE ->
                aes128CCMDecrypt(ciphertext, keys.decKey, keys.decNonce, counter, tagLength = 8, bigEndianCounter = false)
            MiWearPostAuthCipherMode.PLAIN ->
                ciphertext
        }
    }

    fun bytesFromHex(hex: String): ByteArray? {
        val clean = hex.trim().replace(":", "").replace(" ", "").replace("-", "")
        if (clean.isEmpty() || clean.length % 2 != 0) return null
        val out = ByteArray(clean.length / 2)
        for (i in out.indices) {
            val hi = Character.digit(clean[i * 2], 16)
            val lo = Character.digit(clean[i * 2 + 1], 16)
            if (hi < 0 || lo < 0) return null
            out[i] = ((hi shl 4) or lo).toByte()
        }
        return out
    }

    fun parseAuthKeyData(input: String): ByteArray? {
        val trimmed = input.trim()
        bytesFromHex(trimmed)?.let { if (it.size == 16) return it }
        return try {
            val cleaned = trimmed.replace("\\s".toRegex(), "")
            val decoded = Base64.getDecoder().decode(cleaned)
            if (decoded.size == 16) decoded else null
        } catch (_: IllegalArgumentException) {
            null
        }
    }

    fun hexString(data: ByteArray, maxBytes: Int = data.size): String {
        val count = minOf(maxBytes, data.size)
        val sb = StringBuilder(count * 2)
        for (i in 0 until count) {
            sb.append(String.format("%02x", data[i].toInt() and 0xFF))
        }
        return sb.toString()
    }
}
