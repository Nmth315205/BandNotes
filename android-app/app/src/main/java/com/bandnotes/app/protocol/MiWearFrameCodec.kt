package com.bandnotes.app.protocol

enum class MiWearFrameType(val raw: Int) {
    ACK(1),
    SESSION_CONFIG(2),
    DATA(3);

    companion object {
        fun fromRaw(v: Int): MiWearFrameType? = entries.firstOrNull { it.raw == v }
    }
}

enum class MiWearChannel(val raw: Int) {
    CONTROL(0),
    PROTOBUF(1),
    MASS(2);

    companion object {
        fun fromRaw(v: Int): MiWearChannel? = entries.firstOrNull { it.raw == v }
    }
}

enum class MiWearOpcode(val raw: Int) {
    NONE(0),
    PLAIN(1),
    ENCRYPTED(2);

    companion object {
        fun fromRaw(v: Int): MiWearOpcode? = entries.firstOrNull { it.raw == v }
    }
}

data class MiWearFrame(
    val type: MiWearFrameType,
    val sequence: Int,
    val body: ByteArray
) {
    val l2Channel: MiWearChannel?
        get() = if (type == MiWearFrameType.DATA && body.size >= 2) {
            MiWearChannel.fromRaw(body[0].toInt() and 0xFF)
        } else null

    val l2Opcode: MiWearOpcode?
        get() = if (type == MiWearFrameType.DATA && body.size >= 2) {
            MiWearOpcode.fromRaw(body[1].toInt() and 0xFF)
        } else null

    val l2Payload: ByteArray
        get() = if (type == MiWearFrameType.DATA && body.size >= 2) {
            body.copyOfRange(2, body.size)
        } else ByteArray(0)
}

class MiWearFrameCodec {
    companion object {
        const val MAX_BODY_LENGTH = 32768

        // Standard 22-byte SessionConfig TLV body for Xiaomi Vela-v5 (Band 9 / 10 / 11)
        val sessionConfigRequestBody = byteArrayOf(
            0x01,                               // Direction: 0x01 Request
            0x01, 0x03, 0x00, 0x03, 0x02, 0x12, // T=1 Version/Cap
            0x02, 0x02, 0x00, 0x00, 0x80.toByte(), // T=2 MaxPacketSize = 32768
            0x03, 0x02, 0x00, 0x03, 0x00,       // T=3 Window = 3
            0x04, 0x02, 0x00, 0x70, 0x17        // T=4 Timeout = 6000 ms
        )

        fun encodeFrame(type: MiWearFrameType, sequence: Int, body: ByteArray): ByteArray {
            val bodyLen = body.size
            val crc = if (bodyLen == 0) 0 else MiWearCrypto.crc16ARC(body)
            val out = ByteArray(8 + bodyLen)
            out[0] = 0xA5.toByte()
            out[1] = 0xA5.toByte()
            out[2] = (type.raw and 0xFF).toByte()
            out[3] = (sequence and 0xFF).toByte()
            out[4] = (bodyLen and 0xFF).toByte()
            out[5] = ((bodyLen ushr 8) and 0xFF).toByte()
            out[6] = (crc and 0xFF).toByte()
            out[7] = ((crc ushr 8) and 0xFF).toByte()
            if (bodyLen > 0) {
                System.arraycopy(body, 0, out, 8, bodyLen)
            }
            return out
        }

        fun encodeAck(sequence: Int): ByteArray =
            encodeFrame(MiWearFrameType.ACK, sequence, ByteArray(0))

        fun encodeSessionConfigRequest(sequence: Int = 0): ByteArray =
            encodeFrame(MiWearFrameType.SESSION_CONFIG, sequence, sessionConfigRequestBody)

        fun fragmentForMTU(frame: ByteArray, mtu: Int): List<ByteArray> {
            val step = maxOf(20, mtu)
            if (frame.isEmpty()) return emptyList()
            val out = mutableListOf<ByteArray>()
            var offset = 0
            while (offset < frame.size) {
                val end = minOf(offset + step, frame.size)
                out.add(frame.copyOfRange(offset, end))
                offset = end
            }
            return out
        }
    }

    private val rxBuffer = ArrayList<Byte>()
    private var txSequence: Int = 0

    @Synchronized
    fun reset() {
        rxBuffer.clear()
        txSequence = 0
    }

    @Synchronized
    fun peekNextSequence(): Int = txSequence and 0xFF

    @Synchronized
    fun nextSequence(): Int {
        val cur = txSequence and 0xFF
        txSequence = (txSequence + 1) and 0xFF
        return cur
    }

    @Synchronized
    fun encodeDataFrame(channel: MiWearChannel, opcode: MiWearOpcode, payload: ByteArray): ByteArray {
        val body = ByteArray(2 + payload.size)
        body[0] = channel.raw.toByte()
        body[1] = opcode.raw.toByte()
        if (payload.isNotEmpty()) {
            System.arraycopy(payload, 0, body, 2, payload.size)
        }
        return encodeFrame(MiWearFrameType.DATA, nextSequence(), body)
    }

    @Synchronized
    fun appendReceivedBytes(data: ByteArray): List<MiWearFrame> {
        for (b in data) rxBuffer.add(b)
        val frames = mutableListOf<MiWearFrame>()

        while (rxBuffer.size >= 8) {
            val magicIdx = findMagicIndex()
            if (magicIdx < 0) {
                val keepLast = rxBuffer.isNotEmpty() && (rxBuffer.last().toInt() and 0xFF) == 0xA5
                rxBuffer.clear()
                if (keepLast) rxBuffer.add(0xA5.toByte())
                break
            }

            if (magicIdx > 0) {
                rxBuffer.subList(0, magicIdx).clear()
            }
            if (rxBuffer.size < 8) break

            val typeRaw = rxBuffer[2].toInt() and 0xFF
            val seq = rxBuffer[3].toInt() and 0xFF
            val bodyLen = (rxBuffer[4].toInt() and 0xFF) or ((rxBuffer[5].toInt() and 0xFF) shl 8)
            val expectedCrc = (rxBuffer[6].toInt() and 0xFF) or ((rxBuffer[7].toInt() and 0xFF) shl 8)

            val frameType = MiWearFrameType.fromRaw(typeRaw)
            if (frameType == null || bodyLen > MAX_BODY_LENGTH) {
                rxBuffer.subList(0, 2).clear()
                continue
            }

            if (rxBuffer.size < 8 + bodyLen) break

            val body = ByteArray(bodyLen) { i -> rxBuffer[8 + i] }
            if (bodyLen > 0) {
                val actualCrc = MiWearCrypto.crc16ARC(body)
                if (actualCrc != expectedCrc) {
                    rxBuffer.subList(0, 2).clear()
                    continue
                }
            }

            rxBuffer.subList(0, 8 + bodyLen).clear()
            frames.add(MiWearFrame(frameType, seq, body))
        }

        return frames
    }

    private fun findMagicIndex(): Int {
        for (i in 0 until rxBuffer.size - 1) {
            if ((rxBuffer[i].toInt() and 0xFF) == 0xA5 && (rxBuffer[i + 1].toInt() and 0xFF) == 0xA5) {
                return i
            }
        }
        return -1
    }
}
