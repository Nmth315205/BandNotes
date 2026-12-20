import Foundation
import CryptoKit
import CommonCrypto

public struct MiWearSessionKeys: Equatable, Sendable {
    public let decKey: Data      // Watch -> Phone (16B)
    public let encKey: Data      // Phone -> Watch (16B)
    public let decNonce: Data    // Watch -> Phone prefix (4B)
    public let encNonce: Data    // Phone -> Watch prefix (4B)
}

public enum MiWearPostAuthCipherMode: String, CaseIterable, Sendable {
    case velaV5CTR = "VelaV5-CTR(IV=key)"
    case ccmCounter0 = "MiWear-CCM(ctr=0)"
    case ccmCounter1 = "MiWear-CCM(ctr=1)"
    case plain = "Plain(op=1)"

    public var opcode: UInt8 {
        switch self {
        case .plain: return 1
        default: return 2
        }
    }
}

public enum MiWearCrypto {
    // MARK: - CRC-16/ARC (poly 0xA001 reflected, init 0x0000, xorout 0x0000)
    public static func crc16ARC(_ data: Data) -> UInt16 {
        let bytes = [UInt8](data)
        var crc: UInt16 = 0x0000
        for b in bytes {
            crc ^= UInt16(b)
            for _ in 0..<8 {
                if (crc & 0x0001) != 0 {
                    crc = (crc >> 1) ^ 0xA001
                } else {
                    crc >>= 1
                }
            }
        }
        return crc
    }

    // MARK: - CRC-32 IEEE (poly 0xEDB88320 reflected, init 0xFFFFFFFF, xorout 0xFFFFFFFF)
    private static let crc32Table: [UInt32] = {
        (0..<256).map { i -> UInt32 in
            var c = UInt32(i)
            for _ in 0..<8 {
                c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1)
            }
            return c
        }
    }()

    public static func crc32IEEE(_ data: Data) -> UInt32 {
        let bytes = [UInt8](data)
        var crc: UInt32 = 0xFFFFFFFF
        for b in bytes {
            let idx = Int((crc ^ UInt32(b)) & 0xFF)
            crc = crc32Table[idx] ^ (crc >> 8)
        }
        return crc ^ 0xFFFFFFFF
    }

    // MARK: - Digests & HMAC
    public static func md5(_ data: Data) -> Data {
        Data(Insecure.MD5.hash(data: data))
    }

    public static func sha256(_ data: Data) -> Data {
        Data(SHA256.hash(data: data))
    }

    public static func hmacSHA256(key: Data, message: Data) -> Data {
        let symKey = SymmetricKey(data: key)
        let mac = HMAC<SHA256>.authenticationCode(for: message, using: symKey)
        return Data(mac)
    }

    public static func randomBytes(_ count: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        if status != errSecSuccess {
            for i in 0..<count {
                bytes[i] = UInt8.random(in: 0...255)
            }
        }
        return Data(bytes)
    }

    // MARK: - HKDF-SHA256 ("miwear-auth", L=64)
    public static func deriveSessionKeys(authKey: Data, phoneNonce: Data, watchNonce: Data) -> MiWearSessionKeys {
        var salt = Data()
        salt.append(phoneNonce)
        salt.append(watchNonce)

        let prk = hmacSHA256(key: salt, message: authKey)
        let info = Data("miwear-auth".utf8)

        var m1 = Data()
        m1.append(info)
        m1.append(0x01)
        let t1 = hmacSHA256(key: prk, message: m1)

        var m2 = Data()
        m2.append(t1)
        m2.append(info)
        m2.append(0x02)
        let t2 = hmacSHA256(key: prk, message: m2)

        var okm = Data()
        okm.append(t1)
        okm.append(t2)

        return MiWearSessionKeys(
            decKey: Data(okm[0..<16]),
            encKey: Data(okm[16..<32]),
            decNonce: Data(okm[32..<36]),
            encNonce: Data(okm[36..<40])
        )
    }

    // MARK: - AES-128-ECB single block helper (for CCM)
    private static func aes128ECBBlock(_ block: [UInt8], key: [UInt8]) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: 16)
        var outLen: size_t = 0
        let status = CCCrypt(
            CCOperation(kCCEncrypt),
            CCAlgorithm(kCCAlgorithmAES),
            CCOptions(kCCOptionECBMode),
            key, 16,
            nil,
            block, 16,
            &out, 16,
            &outLen
        )
        precondition(status == kCCSuccess && outLen == 16, "AES-128-ECB failed")
        return out
    }

    // MARK: - AES-128-CTR (Big-Endian counter, no padding)
    public static func aes128CTR(data: Data, key: Data, iv: Data) -> Data {
        guard !data.isEmpty else { return Data() }
        let inputBytes = [UInt8](data)
        let keyBytes = [UInt8](key)
        let ivBytes = [UInt8](iv)
        precondition(keyBytes.count == 16 && ivBytes.count == 16, "AES-128-CTR requires 16B key and IV")

        var cryptorRef: CCCryptorRef?
        let createStatus = CCCryptorCreateWithMode(
            CCOperation(kCCEncrypt),
            CCMode(kCCModeCTR),
            CCAlgorithm(kCCAlgorithmAES),
            CCPadding(ccNoPadding),
            ivBytes,
            keyBytes,
            16,
            nil,
            0,
            0,
            CCModeOptions(kCCModeOptionCTR_BE),
            &cryptorRef
        )
        guard createStatus == kCCSuccess, let cryptor = cryptorRef else {
            return Data()
        }
        defer { CCCryptorRelease(cryptor) }

        var output = [UInt8](repeating: 0, count: inputBytes.count)
        var moved: size_t = 0
        let updateStatus = CCCryptorUpdate(cryptor, inputBytes, inputBytes.count, &output, output.count, &moved)
        guard updateStatus == kCCSuccess else {
            return Data()
        }
        return Data(output.prefix(moved))
    }

    // MARK: - AES-128-CCM (RFC 3610: 12B nonce, L=3, 4B tag, empty AAD)
    public static func buildCCMNonce(prefix4: Data, counter: UInt32) -> [UInt8] {
        var nonce = [UInt8](repeating: 0, count: 12)
        let p = [UInt8](prefix4)
        for i in 0..<min(4, p.count) {
            nonce[i] = p[i]
        }
        // Bytes 4..7 remain 0x00; bytes 8..11 are Little-Endian counter
        nonce[8] = UInt8(counter & 0xFF)
        nonce[9] = UInt8((counter >> 8) & 0xFF)
        nonce[10] = UInt8((counter >> 16) & 0xFF)
        nonce[11] = UInt8((counter >> 24) & 0xFF)
        return nonce
    }

    public static func aes128CCMEncrypt(
        plaintext: Data,
        key: Data,
        noncePrefix4: Data,
        counter: UInt32
    ) -> Data {
        let keyBytes = [UInt8](key)
        let ptBytes = [UInt8](plaintext)
        let nonce12 = buildCCMNonce(prefix4: noncePrefix4, counter: counter)
        let length = ptBytes.count

        // CBC-MAC B_0: flags = 0x0A (Adata=0, M'=1 for tag=4, L'=2 for L=3)
        var b0 = [UInt8](repeating: 0, count: 16)
        b0[0] = 0x0A
        for i in 0..<12 { b0[1 + i] = nonce12[i] }
        b0[13] = UInt8((length >> 16) & 0xFF)
        b0[14] = UInt8((length >> 8) & 0xFF)
        b0[15] = UInt8(length & 0xFF)

        var x = aes128ECBBlock(b0, key: keyBytes)
        var offset = 0
        while offset < length {
            var block = [UInt8](repeating: 0, count: 16)
            let chunk = min(16, length - offset)
            for i in 0..<chunk {
                block[i] = ptBytes[offset + i] ^ x[i]
            }
            for i in chunk..<16 {
                block[i] = x[i]
            }
            x = aes128ECBBlock(block, key: keyBytes)
            offset += 16
        }
        let rawTag = Array(x[0..<4])

        // CTR encryption: A_0 for tag, A_1.. for payload
        var a0 = [UInt8](repeating: 0, count: 16)
        a0[0] = 0x02
        for i in 0..<12 { a0[1 + i] = nonce12[i] }
        let s0 = aes128ECBBlock(a0, key: keyBytes)
        var encTag = [UInt8](repeating: 0, count: 4)
        for i in 0..<4 { encTag[i] = rawTag[i] ^ s0[i] }

        var ciphertext = [UInt8](repeating: 0, count: length)
        var blockIdx: UInt32 = 1
        offset = 0
        while offset < length {
            var ai = [UInt8](repeating: 0, count: 16)
            ai[0] = 0x02
            for i in 0..<12 { ai[1 + i] = nonce12[i] }
            ai[13] = UInt8((blockIdx >> 16) & 0xFF)
            ai[14] = UInt8((blockIdx >> 8) & 0xFF)
            ai[15] = UInt8(blockIdx & 0xFF)
            let si = aes128ECBBlock(ai, key: keyBytes)
            let chunk = min(16, length - offset)
            for i in 0..<chunk {
                ciphertext[offset + i] = ptBytes[offset + i] ^ si[i]
            }
            offset += 16
            blockIdx += 1
        }

        var out = Data(ciphertext)
        out.append(contentsOf: encTag)
        return out
    }

    public static func aes128CCMDecrypt(
        ciphertextWithTag: Data,
        key: Data,
        noncePrefix4: Data,
        counter: UInt32
    ) -> Data? {
        let bytes = [UInt8](ciphertextWithTag)
        guard bytes.count >= 4 else { return nil }
        let keyBytes = [UInt8](key)
        let nonce12 = buildCCMNonce(prefix4: noncePrefix4, counter: counter)
        let length = bytes.count - 4
        let ctBytes = Array(bytes[0..<length])
        let encTag = Array(bytes[length..<bytes.count])

        var a0 = [UInt8](repeating: 0, count: 16)
        a0[0] = 0x02
        for i in 0..<12 { a0[1 + i] = nonce12[i] }
        let s0 = aes128ECBBlock(a0, key: keyBytes)
        var expectedTag = [UInt8](repeating: 0, count: 4)
        for i in 0..<4 { expectedTag[i] = encTag[i] ^ s0[i] }

        var plaintext = [UInt8](repeating: 0, count: length)
        var blockIdx: UInt32 = 1
        var offset = 0
        while offset < length {
            var ai = [UInt8](repeating: 0, count: 16)
            ai[0] = 0x02
            for i in 0..<12 { ai[1 + i] = nonce12[i] }
            ai[13] = UInt8((blockIdx >> 16) & 0xFF)
            ai[14] = UInt8((blockIdx >> 8) & 0xFF)
            ai[15] = UInt8(blockIdx & 0xFF)
            let si = aes128ECBBlock(ai, key: keyBytes)
            let chunk = min(16, length - offset)
            for i in 0..<chunk {
                plaintext[offset + i] = ctBytes[offset + i] ^ si[i]
            }
            offset += 16
            blockIdx += 1
        }

        // Recompute CBC-MAC over recovered plaintext
        var b0 = [UInt8](repeating: 0, count: 16)
        b0[0] = 0x0A
        for i in 0..<12 { b0[1 + i] = nonce12[i] }
        b0[13] = UInt8((length >> 16) & 0xFF)
        b0[14] = UInt8((length >> 8) & 0xFF)
        b0[15] = UInt8(length & 0xFF)

        var x = aes128ECBBlock(b0, key: keyBytes)
        offset = 0
        while offset < length {
            var block = [UInt8](repeating: 0, count: 16)
            let chunk = min(16, length - offset)
            for i in 0..<chunk {
                block[i] = plaintext[offset + i] ^ x[i]
            }
            for i in chunk..<16 {
                block[i] = x[i]
            }
            x = aes128ECBBlock(block, key: keyBytes)
            offset += 16
        }

        // Constant-time tag verification
        var diff: UInt8 = 0
        for i in 0..<4 {
            diff |= (x[i] ^ expectedTag[i])
        }
        guard diff == 0 else { return nil }
        return Data(plaintext)
    }

    // MARK: - Hex Helpers
    public static func dataFromHex(_ hex: String) -> Data? {
        let clean = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: " ", with: "")
        guard clean.count % 2 == 0, !clean.isEmpty else { return nil }
        var out = Data(capacity: clean.count / 2)
        var idx = clean.startIndex
        while idx < clean.endIndex {
            let next = clean.index(idx, offsetBy: 2)
            guard let byte = UInt8(clean[idx..<next], radix: 16) else { return nil }
            out.append(byte)
            idx = next
        }
        return out
    }

    public static func hexString(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }
}
