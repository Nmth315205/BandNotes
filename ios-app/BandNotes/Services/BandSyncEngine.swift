import Foundation

@MainActor
public final class BandSyncEngine: ObservableObject {
    public static let chunkBase64Length = 512
    public static let chunkDelayNanoseconds: UInt64 = 20_000_000
    public static let maximumDocumentBytes = 64 * 1024

    @Published public var isSyncing: Bool = false
    @Published public var progress: Double = 0
    @Published public var statusText: String = "Chưa đồng bộ"
    @Published public var lastSyncedAt: Date?
    @Published public var lastSummary: String = ""

    public init() {}

    // MARK: - Pure One-Way Delta Sync Diff (Phone -> Band)
    nonisolated public static func computeDeltaPlan(
        phoneNotes: [NoteItem],
        bandManifest: [BandManifestEntry]
    ) -> DeltaSyncPlan {
        let prepared = phoneNotes
            .filter(\.syncToBand)
            .map { TextProcessor.prepareForBand(note: $0) }

        let bandByID = Dictionary(uniqueKeysWithValues: bandManifest.map { ($0.id, $0) })
        let phoneIDs = Set(prepared.map(\.id))

        var toUpload: [PreparedBandNote] = []
        var toUpdateMeta: [PreparedBandNote] = []

        for item in prepared {
            let desiredCombined = TextProcessor.encodeCombinedHash(item)
            guard let existing = bandByID[item.id] else {
                toUpload.append(item)
                continue
            }
            if existing.hash == desiredCombined {
                continue
            }
            let existingParts = TextProcessor.splitCombinedHash(existing.hash)
            if existingParts.content == item.contentHash {
                // Content identical, only title/tag/pin changed -> lightweight metadata update
                toUpdateMeta.append(item)
            } else {
                toUpload.append(item)
            }
        }

        let toDelete = bandManifest
            .map(\.id)
            .filter { !phoneIDs.contains($0) }
            .sorted()

        return DeltaSyncPlan(
            toUpload: toUpload,
            toUpdateMeta: toUpdateMeta,
            toDeleteIDs: toDelete
        )
    }

    // MARK: - Execute One-Way Delta Sync over BLE Interconnect
    public func syncNow(
        notes: [NoteItem],
        ble: MiBandBLEManager
    ) async throws -> String {
        guard !isSyncing else { return "Đang đồng bộ..." }
        guard ble.connectionState.isReady, !ble.isConnecting, !ble.isProbing else {
            throw MiWearProtocolError.notConnected
        }
        guard !ble.isInstallingRpk else {
            throw MiWearProtocolError.interconnectFailed("Đang cài BandNotes, hãy đồng bộ sau khi cài hoàn tất.")
        }
        isSyncing = true
        progress = 0
        statusText = "Đang mở kênh BandNotes..."
        var completedSuccessfully = false
        defer {
            if !completedSuccessfully { ble.endInterconnectSession() }
            isSyncing = false
        }

        _ = try await ble.ensureInterconnectReady(packageName: MiBandBLEManager.targetPackageName)

        statusText = "Đang đối chiếu danh sách trên Band..."
        let manifestResp: [String: Any]?
        do {
            manifestResp = try await ble.sendInterconnectJSON(
                ["cmd": "manifest_req"],
                expectingCmd: "manifest_res",
                timeoutSeconds: 3.5
            )
        } catch {
            // QuickApp may have gone to sleep when the Band screen turned off — re-launch (20/4) and retry once.
            ble.log("BandNotes chưa trả lời manifest_req — tự gửi lại LaunchApp (20/4) & thử lại...")
            ble.interconnectOpen = false
            _ = try await ble.ensureInterconnectReady(packageName: MiBandBLEManager.targetPackageName)
            manifestResp = try await ble.sendInterconnectJSON(
                ["cmd": "manifest_req"],
                expectingCmd: "manifest_res",
                timeoutSeconds: 4.5
            )
        }

        let bandVersion = (manifestResp?["version"] as? String) ?? "1.0.0"
        let bandSupportsBlocks = Self.supportsBlockMarkdown(version: bandVersion)
        if !bandSupportsBlocks {
            ble.log("QuickApp trên đồng hồ đang ở v\(bandVersion) (chưa hỗ trợ Markdown Block) — gửi tạm dạng văn bản phẳng. Hãy cập nhật BandNotes.rpk v1.1.0 để xem định dạng Markdown đẹp!")
        }

        let bandEntries = parseManifestEntries(from: manifestResp)
        let plan = Self.computeDeltaPlan(phoneNotes: notes, bandManifest: bandEntries)
        if let oversized = plan.toUpload.first(where: {
            let bytes = bandSupportsBlocks ? $0.bodyJsonData : TextProcessor.encodeLegacyPlainBodyJSON(for: $0)
            return bytes.count > Self.maximumDocumentBytes
        }) {
            throw MiWearProtocolError.interconnectFailed("Bài \(oversized.title) vượt giới hạn 64 KB. Hãy chia bài để giảm bộ nhớ sử dụng trên vòng.")
        }

        if plan.isEmpty {
            progress = 1.0
            lastSyncedAt = Date()
            let msg = "Đã đồng bộ đầy đủ (không có thay đổi)."
            statusText = msg
            lastSummary = msg
            ble.log(msg)
            completedSuccessfully = true
            return msg
        }

        ble.log("Delta Sync: +\(plan.toUpload.count) tải lên, ~\(plan.toUpdateMeta.count) cập nhật nhãn/ghim, -\(plan.toDeleteIDs.count) xóa.")

        let totalOps = plan.totalOperations
        var completedOps = 0

        // 1. Delete notes removed or toggled off on iPhone
        for id in plan.toDeleteIDs {
            statusText = "Đang xóa bài đã gỡ..."
            _ = try await ble.sendInterconnectJSON(
                ["cmd": "doc_delete", "id": id],
                expectingCmd: "delete_done",
                timeoutSeconds: 4.0
            )
            completedOps += 1
            progress = Double(completedOps) / Double(totalOps)
        }

        // 2. Fast metadata-only updates (title / tag / pin)
        for item in plan.toUpdateMeta {
            statusText = "Cập nhật nhãn/ghim: \(item.title)"
            let combinedHash = TextProcessor.encodeCombinedHash(item)
            _ = try await ble.sendInterconnectJSON([
                "cmd": "doc_meta",
                "id": item.id,
                "title": item.title,
                "tag": item.tag,
                "pin": item.pin,
                "hash": combinedHash,
                "updatedAt": Int(Date().timeIntervalSince1970)
            ], expectingCmd: "meta_done", timeoutSeconds: 4.0)
            completedOps += 1
            progress = Double(completedOps) / Double(totalOps)
        }

        // 3. Upload new or content-modified notes in 512-char Base64 chunks (55ms pacing)
        for item in plan.toUpload {
            statusText = "Đang gửi: \(item.title)"
            try await uploadDocument(item, supportsBlocks: bandSupportsBlocks, ble: ble)
            completedOps += 1
            progress = Double(completedOps) / Double(totalOps)
        }

        _ = try await ble.sendInterconnectJSON(
            ["cmd": "sync_complete", "syncedCount": totalOps],
            expectingCmd: "sync_ack",
            timeoutSeconds: 2.0
        )

        lastSyncedAt = Date()
        let summary = "Xong: \(plan.toUpload.count) mới/sửa, \(plan.toUpdateMeta.count) cập nhật nhãn, \(plan.toDeleteIDs.count) xóa."
        statusText = summary
        lastSummary = summary
        ble.log(summary)
        completedSuccessfully = true
        return summary
    }

    nonisolated public static func supportsBlockMarkdown(version: String) -> Bool {
        let parts = version.split(separator: ".").compactMap { Int($0) }
        guard parts.count >= 2 else { return false }
        if parts[0] > 1 { return true }
        return parts[0] == 1 && parts[1] >= 1
    }

    private func uploadDocument(_ item: PreparedBandNote, supportsBlocks: Bool, ble: MiBandBLEManager) async throws {
        let payloadData = supportsBlocks
            ? item.bodyJsonData
            : TextProcessor.encodeLegacyPlainBodyJSON(for: item)
        let base64 = payloadData.base64EncodedString()
        let chunks = splitString(base64, size: Self.chunkBase64Length)
        let combinedHash = TextProcessor.encodeCombinedHash(item)

        _ = try await ble.sendInterconnectJSON([
            "cmd": "doc_start",
            "id": item.id,
            "title": item.title,
            "tag": item.tag,
            "pin": item.pin,
            "hash": combinedHash,
            "updatedAt": Int(Date().timeIntervalSince1970),
            "chars": item.charCount,
            "totalChunks": chunks.count,
            "totalBytes": payloadData.count
        ], expectingCmd: "doc_ready", timeoutSeconds: 3.0)

        for (index, piece) in chunks.enumerated() {
            let message: [String: Any] = [
                "cmd": "doc_chunk",
                "id": item.id,
                "index": index,
                "data": piece
            ]
            do {
                _ = try await ble.sendInterconnectJSON(message, expectingCmd: "chunk_ack", matching: {
                    ($0["id"] as? String) == item.id && ($0["index"] as? Int) == index
                })
            } catch {
                try Task.checkCancellation()
                _ = try await ble.sendInterconnectJSON(message, expectingCmd: "chunk_ack", matching: {
                    ($0["id"] as? String) == item.id && ($0["index"] as? Int) == index
                })
            }
            try await Task.sleep(nanoseconds: Self.chunkDelayNanoseconds)
        }

        let result = try await ble.sendInterconnectJSON(
            ["cmd": "doc_commit", "id": item.id],
            timeoutSeconds: 8.0,
            matching: { json in
                let cmd = json["cmd"] as? String
                return (json["id"] as? String) == item.id && (cmd == "doc_done" || cmd == "doc_error")
            }
        ) ?? [:]
        if (result["cmd"] as? String) == "doc_error" {
            let reason = (result["reason"] as? String) ?? "unknown"
            throw MiWearProtocolError.interconnectFailed("Band lưu bài \(item.title) thất bại: \(reason)")
        }
    }

    private func parseManifestEntries(from json: [String: Any]?) -> [BandManifestEntry] {
        guard let arr = json?["items"] as? [[String: Any]] else { return [] }
        return arr.compactMap { dict in
            guard let id = dict["id"] as? String else { return nil }
            return BandManifestEntry(
                id: id,
                hash: (dict["hash"] as? String) ?? "",
                pin: (dict["pin"] as? Int) ?? 0,
                tag: (dict["tag"] as? String) ?? "",
                updatedAt: (dict["updatedAt"] as? Int) ?? 0
            )
        }
    }

    private func splitString(_ str: String, size: Int) -> [String] {
        guard !str.isEmpty else { return [] }
        var out: [String] = []
        var idx = str.startIndex
        while idx < str.endIndex {
            let next = str.index(idx, offsetBy: size, limitedBy: str.endIndex) ?? str.endIndex
            out.append(String(str[idx..<next]))
            idx = next
        }
        return out
    }
}
