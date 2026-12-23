import XCTest
@testable import BandNotes

final class QuickAppSyncRegressionTests: XCTestCase {
    private enum SendFailure: Error { case disconnected }

    func testReplyDuringSendIsDelivered() async throws {
        let waiter = MiWearPacketWaiter()
        let reply = try XCTUnwrap(MiWearProtobuf.parsePacket(MiWearProtobuf.buildGetAppList()))
        let received = try await waiter.wait(timeoutSeconds: 1, sending: {
            XCTAssertTrue(waiter.deliver(reply))
        }) { $0.type == 20 && $0.subtype == 0 }
        XCTAssertEqual(received.type, 20)
        XCTAssertFalse(waiter.deliver(reply))
    }

    func testSendFailureRemovesWaiter() async throws {
        let waiter = MiWearPacketWaiter()
        do {
            _ = try await waiter.wait(timeoutSeconds: 1, sending: {
                throw SendFailure.disconnected
            }) { _ in true }
            XCTFail("Expected send failure")
        } catch SendFailure.disconnected {
            let reply = try XCTUnwrap(MiWearProtobuf.parsePacket(MiWearProtobuf.buildGetAppList()))
            XCTAssertFalse(waiter.deliver(reply))
        }
    }

    func testMissingQuickAppIsAutomaticallyInstalledForSync() {
        XCTAssertTrue(BandSyncEngine.requiresBundledQuickAppInstall(installedVersion: nil, bundledVersion: 8))
    }

    func testOlderQuickAppIsAutomaticallyUpdated() {
        XCTAssertTrue(BandSyncEngine.requiresBundledQuickAppInstall(installedVersion: 7, bundledVersion: 8))
    }

    func testInstalledQuickAppIsNotReinstalledOnNextSync() {
        XCTAssertFalse(BandSyncEngine.requiresBundledQuickAppInstall(installedVersion: 8, bundledVersion: 8))
    }

    func testNewerQuickAppIsNeverDowngradedBySync() {
        XCTAssertFalse(BandSyncEngine.requiresBundledQuickAppInstall(installedVersion: 9, bundledVersion: 8))
    }

    func testColdLaunchAnnouncesPhoneBeforeProbingWatch() throws {
        let ref = RpkRef(packageName: "com.band11.notes", fingerprint: Data(repeating: 1, count: 20))
        let messages = MiWearProtobuf.buildInterconnectOpeningSequence(ref: ref, launch: true, uri: "pages/home")
        let packets = try messages.map { try XCTUnwrap(MiWearProtobuf.parsePacket($0.data)) }
        XCTAssertEqual(packets.map(\.type), [20, 20, 20])
        XCTAssertEqual(packets.map(\.subtype), [4, 7, 8])
        let rpk = try XCTUnwrap(ProtoReader.parse(try XCTUnwrap(packets[1].firstBytes(field: 22))))
        let status = try XCTUnwrap(ProtoReader.parse(try XCTUnwrap(rpk.first(where: { $0.number == 8 })?.bytes)))
        XCTAssertEqual(status.first(where: { $0.number == 2 })?.varint, 1)
        let message = try XCTUnwrap(MiWearProtobuf.parseInterconnectMessage(packets[2]))
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: message.payload) as? [String: String])
        XCTAssertEqual(json["cmd"], "ping")
        XCTAssertEqual(message.ref.packageName, ref.packageName)
    }

    func testReconnectionProbesWithoutLaunchingOrReinstalling() throws {
        let ref = RpkRef(packageName: "com.band11.notes", fingerprint: Data(repeating: 1, count: 20))
        let packets = try MiWearProtobuf.buildInterconnectOpeningSequence(ref: ref, launch: false)
            .map { try XCTUnwrap(MiWearProtobuf.parsePacket($0.data)) }
        XCTAssertEqual(packets.map(\.subtype), [7, 8])
    }

    func testLaunchContainsHomeURI() throws {
        let ref = RpkRef(packageName: "com.band11.notes", fingerprint: Data(repeating: 1, count: 20))
        let uri = "hap://app/com.band11.notes/pages/home"
        let packet = try XCTUnwrap(MiWearProtobuf.parsePacket(MiWearProtobuf.buildLaunchApp(ref: ref, uri: uri)))
        let rpk = try XCTUnwrap(ProtoReader.parse(try XCTUnwrap(packet.firstBytes(field: 22))))
        let launch = try XCTUnwrap(ProtoReader.parse(try XCTUnwrap(rpk.first(where: { $0.number == 6 })?.bytes)))
        let actual = try XCTUnwrap(launch.first(where: { $0.number == 2 })?.bytes)
        XCTAssertEqual(String(data: actual, encoding: .utf8), uri)
    }
}

final class MiWearProtocolTests: XCTestCase {
    func testCRC16ARCTestVector() {
        let data = Data("123456789".utf8)
        XCTAssertEqual(MiWearCrypto.crc16ARC(data), 0xBB3D)
    }

    func testCRC32IEEETestVector() {
        let data = Data("123456789".utf8)
        XCTAssertEqual(MiWearCrypto.crc32IEEE(data), 0xCBF43926)
    }

    func testHKDFSessionKeyDerivation() {
        let authKey = Data(repeating: 0x11, count: 16)
        let phoneNonce = Data(repeating: 0x22, count: 16)
        let watchNonce = Data(repeating: 0x33, count: 16)

        let keys = MiWearCrypto.deriveSessionKeys(authKey: authKey, phoneNonce: phoneNonce, watchNonce: watchNonce)
        XCTAssertEqual(keys.decKey.count, 16)
        XCTAssertEqual(keys.encKey.count, 16)
        XCTAssertEqual(keys.decNonce.count, 4)
        XCTAssertEqual(keys.encNonce.count, 4)
        XCTAssertNotEqual(keys.decKey, keys.encKey)
    }

    func testAES128CTRVelaV5RoundTrip() {
        let key = Data(0..<16)
        let plaintext = Data("Hello Mi Band 11 VelaV5 CTR mode!".utf8)
        let ciphertext = MiWearCrypto.aes128CTR(data: plaintext, key: key, iv: key)
        XCTAssertEqual(ciphertext.count, plaintext.count)
        XCTAssertNotEqual(ciphertext, plaintext)
        let decrypted = MiWearCrypto.aes128CTR(data: ciphertext, key: key, iv: key)
        XCTAssertEqual(decrypted, plaintext)
    }

    func testAES128CCMRoundTripAndTamperDetection() {
        let key = Data(0..<16)
        let prefix = Data([0xAA, 0xBB, 0xCC, 0xDD])
        let plaintext = MiWearProtobuf.buildAuthDeviceInfo(phoneModel: "iPhone", apiLevel: 18.0, region: "CN")

        let encrypted = MiWearCrypto.aes128CCMEncrypt(plaintext: plaintext, key: key, noncePrefix4: prefix, counter: 0)
        XCTAssertEqual(encrypted.count, plaintext.count + 4)

        let decrypted = MiWearCrypto.aes128CCMDecrypt(ciphertextWithTag: encrypted, key: key, noncePrefix4: prefix, counter: 0)
        XCTAssertEqual(decrypted, plaintext)

        var tampered = encrypted
        tampered[0] ^= 0xFF
        XCTAssertNil(MiWearCrypto.aes128CCMDecrypt(ciphertextWithTag: tampered, key: key, noncePrefix4: prefix, counter: 0))
    }

    func testAllPostAuthCipherModesRoundTripAndCCMTamperDetection() throws {
        let authKey = Data(0..<16)
        let phoneNonce = Data(16..<32)
        let watchNonce = Data(32..<48)
        let txKeys = MiWearCrypto.deriveSessionKeys(authKey: authKey, phoneNonce: phoneNonce, watchNonce: watchNonce)
        // Watch-side perspective swaps enc/dec keys and nonces so decryptPostAuth reverses encryptPostAuth
        let rxMirroredKeys = MiWearSessionKeys(
            decKey: txKeys.encKey,
            encKey: txKeys.decKey,
            decNonce: txKeys.encNonce,
            encNonce: txKeys.decNonce
        )
        let plaintext = MiWearProtobuf.buildGetDeviceInfo()

        for mode in MiWearPostAuthCipherMode.allCases {
            let ct = MiWearCrypto.encryptPostAuth(
                plaintext,
                keys: txKeys,
                mode: mode,
                counter: 3,
                frameSequence: 7
            )
            let pt = try XCTUnwrap(
                MiWearCrypto.decryptPostAuth(
                    ct,
                    keys: rxMirroredKeys,
                    mode: mode,
                    counter: 3,
                    frameSequence: 7
                ),
                "Failed round-trip for mode \(mode.rawValue)"
            )
            XCTAssertEqual(pt, plaintext, "Plaintext mismatch for mode \(mode.rawValue)")

            if mode.isCCM {
                let expectedTagLen = (mode == .ccmTag8LE) ? 8 : 4
                XCTAssertEqual(ct.count, plaintext.count + expectedTagLen)

                var tampered = ct
                tampered[tampered.count - 1] ^= 0x01
                XCTAssertNil(
                    MiWearCrypto.decryptPostAuth(
                        tampered,
                        keys: rxMirroredKeys,
                        mode: mode,
                        counter: 3,
                        frameSequence: 7
                    ),
                    "Tamper check should fail for \(mode.rawValue)"
                )

                // Wrong sequence / counter must fail tag verification
                XCTAssertNil(
                    MiWearCrypto.decryptPostAuth(
                        ct,
                        keys: rxMirroredKeys,
                        mode: mode,
                        counter: 4,
                        frameSequence: 8
                    ),
                    "Wrong counter/sequence should fail for \(mode.rawValue)"
                )
            } else {
                XCTAssertEqual(ct.count, plaintext.count)
            }
        }
    }

    func testBuildCTRNonceIVAndCCMNonceByteLayout() {
        let prefix = Data([0x11, 0x22, 0x33, 0x44])

        let ivBE = MiWearCrypto.buildCTRNonceIV(prefix4: prefix, counter: 0x01020304, bigEndian: true)
        XCTAssertEqual([UInt8](ivBE), [0x11, 0x22, 0x33, 0x44, 0, 0, 0, 0, 0, 0, 0, 0, 0x01, 0x02, 0x03, 0x04])

        let ivLE = MiWearCrypto.buildCTRNonceIV(prefix4: prefix, counter: 0x01020304, bigEndian: false)
        XCTAssertEqual([UInt8](ivLE), [0x11, 0x22, 0x33, 0x44, 0, 0, 0, 0, 0x04, 0x03, 0x02, 0x01, 0, 0, 0, 0])

        let ccmBE = MiWearCrypto.buildCCMNonce(prefix4: prefix, counter: 0x01020304, bigEndianCounter: true)
        XCTAssertEqual(ccmBE, [0x11, 0x22, 0x33, 0x44, 0, 0, 0, 0, 0x01, 0x02, 0x03, 0x04])

        let ccmLE = MiWearCrypto.buildCCMNonce(prefix4: prefix, counter: 0x01020304, bigEndianCounter: false)
        XCTAssertEqual(ccmLE, [0x11, 0x22, 0x33, 0x44, 0, 0, 0, 0, 0x04, 0x03, 0x02, 0x01])
    }

    func testFrameCodecSessionConfigVectorAndRecovery() throws {
        // Real Band 11 SessionConfig response vector from MIBAND_GUIDE.md
        let hex = "a5a5020016004d6a02010300030212020200008003020003000402007017"
        let frameData = try XCTUnwrap(MiWearCrypto.dataFromHex(hex))

        let codec = MiWearFrameCodec()
        // Prepend noise + split across multiple BLE MTU chunks
        var stream = Data([0x00, 0xFF, 0xA5, 0x99])
        stream.append(frameData)

        var parsed: [MiWearFrame] = []
        for slice in MiWearFrameCodec.fragmentForMTU(stream, mtu: 20) {
            parsed.append(contentsOf: codec.appendReceivedBytes(slice))
        }

        XCTAssertEqual(parsed.count, 1)
        XCTAssertEqual(parsed[0].type, .sessionConfig)
        XCTAssertEqual(parsed[0].sequence, 0)
        XCTAssertEqual(parsed[0].body.count, 22)
    }

    func testAuthDeviceInfoUsesIOSDeviceTypeAndFloatWireType() throws {
        let data = MiWearProtobuf.buildAuthDeviceInfo(phoneModel: "iPhone", apiLevel: 18.0, region: "CN")
        let fields = try XCTUnwrap(ProtoReader.parse(data))
        XCTAssertEqual(fields.first(where: { $0.number == 1 })?.varint, 1)

        let apiField = try XCTUnwrap(fields.first(where: { $0.number == 2 }))
        XCTAssertEqual(apiField.wireType, 5) // IEEE 754 float32
        XCTAssertEqual(Float(bitPattern: apiField.fixed32 ?? 0), 18.0, accuracy: 0.001)
    }

    func testMassBlockAndOneBasedFragmentation() {
        let sampleRpk = Data(repeating: 0x5A, count: 2000)
        let block = MiWearInstallSupport.buildMassDataBlock(fileData: sampleRpk)
        XCTAssertEqual(block[0], 0x00)
        XCTAssertEqual(block[1], 0x40)
        XCTAssertEqual(block.count, 2 + 16 + 4 + sampleRpk.count + 4)

        let frags = MiWearInstallSupport.fragmentMassBlock(block, maxFragmentSize: 880)
        XCTAssertEqual(frags.count, 3)

        // Check totalFragments LE and 1-based fragmentIndex LE
        for (i, f) in frags.enumerated() {
            let total = UInt16(f[0]) | (UInt16(f[1]) << 8)
            let idx = UInt16(f[2]) | (UInt16(f[3]) << 8)
            XCTAssertEqual(total, 3)
            XCTAssertEqual(idx, UInt16(i + 1))
        }
    }

    func testMiFitnessParserReadsExtensionlessYYKVDataAndNestedPlist() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("test_mhwcahe_\(UUID().uuidString)")
        let dataDir = root.appendingPathComponent("MHWCahe/1000000001/VirtualDevice_registerList/data")
        try fm.createDirectory(at: dataDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let innerJSON = """
        {"deviceName":"Xiaomi Smart Band 11","model":"miwear.watch.m2616","mac":"AA:BB:CC:DD:EE:FF","encryptKey":"0123456789abcdef0123456789abcdef"}
        """
        let nestedPlist: [String: Any] = [
            "registerList_cn": Data(innerJSON.utf8)
        ]
        let bplistData = try PropertyListSerialization.data(fromPropertyList: nestedPlist, format: .binary, options: 0)
        // Extensionless file inside YYKVStorage data/ folder
        try bplistData.write(to: dataDir.appendingPathComponent("9f86d081884c7d659a2feaa0c55ad015"))

        let report = MiFitnessFolderParser.scanFolderWithReport(at: root)
        XCTAssertEqual(report.credentials.count, 1)
        XCTAssertEqual(report.credentials.first?.authKeyHex, "0123456789abcdef0123456789abcdef")
        XCTAssertEqual(report.credentials.first?.macAddress, "AA:BB:CC:DD:EE:FF")
        XCTAssertEqual(report.credentials.first?.region, "CN")
    }

    func testMiFitnessParserDecodesBase64EncryptKeyAndConnectKeyNames() throws {
        let rawKey1 = Data([0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88, 0x99, 0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF])
        let rawKey2 = Data([0xFE, 0xDC, 0xBA, 0x98, 0x76, 0x54, 0x32, 0x10, 0x01, 0x23, 0x45, 0x67, 0x89, 0xAB, 0xCD, 0xEF])

        let payload: [String: Any] = [
            "registerList_sg": [
                [
                    "deviceName": "Xiaomi Band 11 Global",
                    "model": "miwear.watch.m2616gl",
                    "mac": "11:22:33:44:55:66",
                    "encryptKey": rawKey1.base64EncodedString()
                ],
                [
                    "deviceName": "Band ConnectKey",
                    "model": "miwear.watch.m2616cn",
                    "mac": "66:55:44:33:22:11",
                    "connect_key": rawKey2.base64EncodedString()
                ]
            ]
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        let creds = MiFitnessFolderParser.parseBlob(data, regionHint: "CN", sourceLabel: "registerList_sg")

        XCTAssertEqual(creds.count, 2)
        let byHex = Dictionary(uniqueKeysWithValues: creds.map { ($0.authKeyHex, $0) })
        XCTAssertEqual(byHex["00112233445566778899aabbccddeeff"]?.region, "GL")
        XCTAssertEqual(byHex["00112233445566778899aabbccddeeff"]?.macAddress, "11:22:33:44:55:66")
        XCTAssertEqual(byHex["fedcba98765432100123456789abcdef"]?.name, "Band ConnectKey")
    }

    func testMiFitnessParserRegexExtractsBase64AndCommunicateKey() {
        let rawKey = Data([0xA1, 0xB2, 0xC3, 0xD4, 0xE5, 0xF6, 0x07, 0x18, 0x29, 0x3A, 0x4B, 0x5C, 0x6D, 0x7E, 0x8F, 0x90])
        let b64 = rawKey.base64EncodedString()
        let logLine = """
        [INFO] device=miwear.watch.m2616 mac=AA:11:BB:22:CC:33 connectKey="\(b64)"
        [INFO] device=miwear.watch.m2616b mac=DD:44:EE:55:FF:66 communicate_key=abcdef0123456789abcdef0123456789
        """
        let creds = MiFitnessFolderParser.parseBlob(Data(logLine.utf8), regionHint: "GL", sourceLabel: "ble.log")

        XCTAssertEqual(creds.count, 2)
        let hexSet = Set(creds.map(\.authKeyHex))
        XCTAssertTrue(hexSet.contains("a1b2c3d4e5f60718293a4b5c6d7e8f90"))
        XCTAssertTrue(hexSet.contains("abcdef0123456789abcdef0123456789"))
    }

    func testMiFitnessParserUnwrapsNSKeyedArchiverDictAndParseAuthKeyAcceptsBase64() throws {
        let rawKey = Data(0..<16)
        let b64 = rawKey.base64EncodedString()
        XCTAssertEqual(MiBandBLEManager.parseAuthKeyData(b64), rawKey)
        XCTAssertEqual(MiBandBLEManager.parseAuthKeyData("000102030405060708090a0b0c0d0e0f"), rawKey)

        let archivedPlist: [String: Any] = [
            "$archiver": "NSKeyedArchiver",
            "$objects": [
                "$null",
                [
                    "encryptKey": ["CF$UID": 2],
                    "mac": ["CF$UID": 3],
                    "model": ["CF$UID": 4]
                ],
                "000102030405060708090a0b0c0d0e0f",
                "AA:BB:CC:DD:EE:01",
                "miwear.watch.m2616"
            ]
        ]
        let bplist = try PropertyListSerialization.data(fromPropertyList: archivedPlist, format: .binary, options: 0)
        let creds = MiFitnessFolderParser.parseBlob(bplist, regionHint: "CN", sourceLabel: "manifest.sqlite")
        XCTAssertEqual(creds.count, 1)
        XCTAssertEqual(creds.first?.authKeyHex, "000102030405060708090a0b0c0d0e0f")
        XCTAssertEqual(creds.first?.macAddress, "AA:BB:CC:DD:EE:01")
    }

    func testHandshakeGateTimeoutDoesNotDeadlock() async {
        let gate = MiWearHandshakeGate()
        let start = Date()
        let received = await gate.waitForSessionConfig(timeoutSeconds: 0.2)
        let elapsed = Date().timeIntervalSince(start)
        XCTAssertFalse(received)
        XCTAssertLessThan(elapsed, 1.0)

        gate.markSessionConfigReceived()
        let immediate = await gate.waitForSessionConfig(timeoutSeconds: 0.5)
        XCTAssertTrue(immediate)
    }
}


final class LauncherMenuTests: XCTestCase {
    private func item(_ code: String, _ name: String, hidden: Bool = false, more: Bool = false, settings: Bool = false) -> Data {
        var value = ProtoWriter()
        value.writeString(field: 1, value: code)
        value.writeString(field: 2, value: name)
        value.writeUInt32(field: 3, value: hidden ? 1 : 0)
        value.writeUInt32(field: 4, value: settings ? 1 : 0)
        value.writeUInt32(field: 6, value: more ? 1 : 0)
        value.writeBytes(field: 27, value: Data([0, 255, 12]))
        return value.data
    }

    private func packet(_ items: [Data]) throws -> MiWearParsedPacket {
        var command = ProtoWriter()
        command.writeUInt32(field: 1, value: 2)
        command.writeUInt32(field: 2, value: 29)
        command.writeMessage(field: 4) { system in
            system.writeMessage(field: 10) { list in
                for item in items { list.writeBytes(field: 1, value: item) }
                list.writeBytes(field: 33, value: Data([5, 4, 3, 2, 1]))
            }
        }
        return try XCTUnwrap(MiWearProtobuf.parsePacket(command.data))
    }

    private func listFields(_ packet: MiWearParsedPacket) throws -> [ProtoField] {
        let system = try XCTUnwrap(ProtoReader.parse(try XCTUnwrap(packet.firstBytes(field: 4))))
        return try XCTUnwrap(ProtoReader.parse(try XCTUnwrap(system.first(where: { $0.number == 10 })?.bytes)))
    }

    private func menuAfterUpdate(_ data: Data) throws -> MiWearLauncherMenu {
        let sent = try XCTUnwrap(MiWearProtobuf.parsePacket(data))
        XCTAssertEqual(sent.type, 2)
        XCTAssertEqual(sent.subtype, 30)
        var reply = ProtoWriter()
        reply.writeUInt32(field: 1, value: 2)
        reply.writeUInt32(field: 2, value: 29)
        reply.writeBytes(field: 4, value: try XCTUnwrap(sent.firstBytes(field: 4)))
        return try XCTUnwrap(MiWearLauncherMenu.parse(try XCTUnwrap(MiWearProtobuf.parsePacket(reply.data))))
    }

    func testReadMenuUsesSystemOrderedListCommand() throws {
        let command = try XCTUnwrap(MiWearProtobuf.parsePacket(MiWearProtobuf.buildGetLauncherMenu()))
        XCTAssertEqual(command.type, 2)
        XCTAssertEqual(command.subtype, 29)
    }

    func testOnlyHiddenBandNotesChangesAndOtherEntriesRemainByteExact() throws {
        let original = try packet([
            item("settings", "Cài đặt", settings: true),
            item("app-57", "BandNotes", hidden: true, more: true),
            item("timer", "Hẹn giờ", hidden: true)
        ])
        let menu = try XCTUnwrap(MiWearLauncherMenu.parse(original))
        let update = try XCTUnwrap(menu.makingVisible(packageName: "com.band11.notes", name: "BandNotes"))
        let changed = try menuAfterUpdate(update)
        let target = try XCTUnwrap(changed.matchingApp(packageName: "com.band11.notes", name: "BandNotes"))
        XCTAssertFalse(target.hidden)
        XCTAssertFalse(target.inMore)
        XCTAssertEqual(changed.items.map(\.code), menu.items.map(\.code))
        let before = try listFields(original)
        let after = try listFields(try XCTUnwrap(MiWearProtobuf.parsePacket(update)))
        let oldItems = before.filter { $0.number == 1 }.compactMap(\.bytes)
        let newItems = after.filter { $0.number == 1 }.compactMap(\.bytes)
        XCTAssertEqual(oldItems[0], newItems[0])
        XCTAssertEqual(oldItems[2], newItems[2])
        XCTAssertEqual(before.first(where: { $0.number == 33 })?.bytes, after.first(where: { $0.number == 33 })?.bytes)
        let oldFields = try XCTUnwrap(ProtoReader.parse(oldItems[1]))
        let newFields = try XCTUnwrap(ProtoReader.parse(newItems[1]))
        XCTAssertEqual(oldFields.first(where: { $0.number == 27 })?.bytes, newFields.first(where: { $0.number == 27 })?.bytes)
    }

    func testMissingEntryDoesNotInventLauncherIdentifier() throws {
        let menu = try XCTUnwrap(MiWearLauncherMenu.parse(try packet([item("settings", "Cài đặt", settings: true)])))
        XCTAssertNil(menu.matchingApp(packageName: "com.band11.notes", name: "BandNotes"))
        XCTAssertNil(menu.makingVisible(packageName: "com.band11.notes", name: "BandNotes"))
    }

    func testAlreadyVisibleAppDoesNotWriteMenu() throws {
        let menu = try XCTUnwrap(MiWearLauncherMenu.parse(try packet([item("com.band11.notes", "BandNotes")])))
        XCTAssertNil(menu.makingVisible(packageName: "com.band11.notes", name: "BandNotes"))
    }

    func testDuplicateNamesAreAmbiguousAndDoNotWrite() throws {
        let menu = try XCTUnwrap(MiWearLauncherMenu.parse(try packet([
            item("a", "BandNotes", hidden: true), item("b", "BandNotes", hidden: true)
        ])))
        XCTAssertNil(menu.makingVisible(packageName: "com.band11.notes", name: "BandNotes"))
    }

    func testSettingsEntryCannotBeModified() throws {
        let menu = try XCTUnwrap(MiWearLauncherMenu.parse(try packet([
            item("com.band11.notes", "BandNotes", hidden: true, settings: true)
        ])))
        XCTAssertNil(menu.makingVisible(packageName: "com.band11.notes", name: "BandNotes"))
    }

    func testAbsentMenuPayloadIsNotAValidSnapshot() throws {
        let command = try XCTUnwrap(MiWearProtobuf.parsePacket(MiWearProtobuf.buildGetLauncherMenu()))
        XCTAssertNil(MiWearLauncherMenu.parse(command))
    }
}
