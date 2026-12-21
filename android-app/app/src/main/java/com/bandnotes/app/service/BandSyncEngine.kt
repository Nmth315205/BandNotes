package com.bandnotes.app.service

import com.bandnotes.app.model.BandManifestEntry
import com.bandnotes.app.model.DeltaSyncPlan
import com.bandnotes.app.model.NoteItem
import com.bandnotes.app.model.PreparedBandNote
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.json.JSONObject
import java.util.Base64

data class SyncUiState(
    val isSyncing: Boolean = false,
    val progress: Float = 0f,
    val statusText: String = "Chưa đồng bộ"
)

class BandSyncEngine {
    companion object {
        const val CHUNK_BASE64_LENGTH = 512
        const val CHUNK_DELAY_MS = 55L

        fun supportsBlockMarkdown(version: String): Boolean {
            val parts = version.split(".").mapNotNull { it.toIntOrNull() }
            if (parts.size < 2) return false
            if (parts[0] > 1) return true
            return parts[0] == 1 && parts[1] >= 1
        }

        fun computeDeltaPlan(
            phoneNotes: List<NoteItem>,
            bandManifest: List<BandManifestEntry>
        ): DeltaSyncPlan {
            val prepared = phoneNotes
                .filter { it.syncToBand }
                .map { TextProcessor.prepareForBand(it) }

            val bandById = bandManifest.associateBy { it.id }
            val phoneIds = prepared.map { it.id }.toSet()

            val toUpload = mutableListOf<PreparedBandNote>()
            val toUpdateMeta = mutableListOf<PreparedBandNote>()

            for (item in prepared) {
                val desiredCombined = TextProcessor.encodeCombinedHash(item)
                val existing = bandById[item.id]
                if (existing == null) {
                    toUpload.add(item)
                    continue
                }
                if (existing.hash == desiredCombined) continue

                val (existingContent, _) = TextProcessor.splitCombinedHash(existing.hash)
                if (existingContent == item.contentHash) {
                    toUpdateMeta.add(item)
                } else {
                    toUpload.add(item)
                }
            }

            val toDelete = bandManifest.map { it.id }.filter { it !in phoneIds }.sorted()
            return DeltaSyncPlan(toUpload, toUpdateMeta, toDelete)
        }
    }

    private val _state = MutableStateFlow(SyncUiState())
    val state: StateFlow<SyncUiState> = _state.asStateFlow()

    suspend fun syncNow(notes: List<NoteItem>, ble: MiBandBLEManager): String {
        if (_state.value.isSyncing) return "Đang đồng bộ..."
        _state.value = SyncUiState(isSyncing = true, progress = 0f, statusText = "Đang mở kênh BandNotes...")
        try {
            ble.ensureInterconnectReady()

            _state.value = _state.value.copy(statusText = "Đang đối chiếu danh sách trên Band...")
            val manifestResp = try {
                ble.sendInterconnectJson(
                    JSONObject().put("cmd", "manifest_req"),
                    expectingCmd = "manifest_res",
                    timeoutMs = 3500L
                )
            } catch (_: Exception) {
                ble.log("BandNotes chưa trả lời manifest_req — tự gửi lại LaunchApp (20/4) & thử lại...")
                ble.resetInterconnectOpen()
                ble.ensureInterconnectReady()
                ble.sendInterconnectJson(
                    JSONObject().put("cmd", "manifest_req"),
                    expectingCmd = "manifest_res",
                    timeoutMs = 4500L
                )
            }

            val bandVersion = manifestResp?.optString("version", "1.0.0") ?: "1.0.0"
            val bandSupportsBlocks = supportsBlockMarkdown(bandVersion)
            if (!bandSupportsBlocks) {
                ble.log("QuickApp trên đồng hồ đang ở v$bandVersion — gửi tạm dạng văn bản phẳng. Hãy cập nhật BandNotes.rpk v1.1.0 để xem Markdown đẹp!")
            }

            val bandEntries = parseManifestEntries(manifestResp)
            val plan = computeDeltaPlan(notes, bandEntries)

            if (plan.isEmpty) {
                val msg = "Đã đồng bộ đầy đủ (không có thay đổi)."
                _state.value = SyncUiState(isSyncing = false, progress = 1f, statusText = msg)
                ble.log(msg)
                return msg
            }

            ble.log("Delta Sync: +${plan.toUpload.size} tải lên, ~${plan.toUpdateMeta.size} cập nhật nhãn/ghim, -${plan.toDeleteIds.size} xóa.")
            val totalOps = maxOf(1, plan.totalOperations)
            var doneOps = 0

            for (id in plan.toDeleteIds) {
                _state.value = _state.value.copy(statusText = "Đang xóa bài đã gỡ...")
                ble.sendInterconnectJson(
                    JSONObject().put("cmd", "doc_delete").put("id", id),
                    expectingCmd = "delete_done",
                    timeoutMs = 4000L
                )
                doneOps++
                _state.value = _state.value.copy(progress = doneOps.toFloat() / totalOps)
            }

            for (item in plan.toUpdateMeta) {
                _state.value = _state.value.copy(statusText = "Cập nhật nhãn/ghim: ${item.title}")
                ble.sendInterconnectJson(
                    JSONObject()
                        .put("cmd", "doc_meta")
                        .put("id", item.id)
                        .put("title", item.title)
                        .put("tag", item.tag)
                        .put("pin", item.pin)
                        .put("hash", TextProcessor.encodeCombinedHash(item))
                        .put("updatedAt", System.currentTimeMillis() / 1000L),
                    expectingCmd = "meta_done",
                    timeoutMs = 4000L
                )
                doneOps++
                _state.value = _state.value.copy(progress = doneOps.toFloat() / totalOps)
            }

            for (item in plan.toUpload) {
                _state.value = _state.value.copy(statusText = "Đang gửi: ${item.title}")
                uploadDocument(item, bandSupportsBlocks, ble)
                doneOps++
                _state.value = _state.value.copy(progress = doneOps.toFloat() / totalOps)
            }

            runCatching {
                ble.sendInterconnectJson(
                    JSONObject().put("cmd", "sync_complete").put("syncedCount", totalOps),
                    expectingCmd = "sync_ack",
                    timeoutMs = 2000L
                )
            }

            val summary = "Xong: ${plan.toUpload.size} mới/sửa, ${plan.toUpdateMeta.size} cập nhật nhãn, ${plan.toDeleteIds.size} xóa."
            _state.value = SyncUiState(isSyncing = false, progress = 1f, statusText = summary)
            ble.log(summary)
            return summary
        } catch (e: Exception) {
            val errMsg = "Lỗi đồng bộ: ${e.message ?: "Không xác định"}"
            _state.value = SyncUiState(isSyncing = false, progress = 0f, statusText = errMsg)
            ble.log(errMsg)
            throw e
        }
    }

    private suspend fun uploadDocument(
        item: PreparedBandNote,
        supportsBlocks: Boolean,
        ble: MiBandBLEManager
    ) = coroutineScope {
        val payloadBytes = if (supportsBlocks) item.bodyJsonBytes else TextProcessor.encodeLegacyPlainBodyJson(item)
        val b64 = Base64.getEncoder().encodeToString(payloadBytes)
        val chunks = if (b64.isEmpty()) emptyList() else b64.chunked(CHUNK_BASE64_LENGTH)
        val combinedHash = TextProcessor.encodeCombinedHash(item)

        ble.sendInterconnectJson(
            JSONObject()
                .put("cmd", "doc_start")
                .put("id", item.id)
                .put("title", item.title)
                .put("tag", item.tag)
                .put("pin", item.pin)
                .put("hash", combinedHash)
                .put("updatedAt", System.currentTimeMillis() / 1000L)
                .put("chars", item.charCount)
                .put("totalChunks", chunks.size)
                .put("totalBytes", payloadBytes.size),
            expectingCmd = "doc_ready",
            timeoutMs = 3000L
        )

        chunks.forEachIndexed { idx, piece ->
            ble.sendInterconnectJson(
                JSONObject()
                    .put("cmd", "doc_chunk")
                    .put("id", item.id)
                    .put("index", idx)
                    .put("data", piece),
                expectingCmd = null
            )
            delay(CHUNK_DELAY_MS)
        }

        val waitResult = async {
            ble.waitForInterconnectJson(timeoutMs = 5000L) { json ->
                val cmd = json.optString("cmd")
                json.optString("id") == item.id && (cmd == "doc_done" || cmd == "doc_error")
            }
        }
        ble.sendInterconnectJson(
            JSONObject().put("cmd", "doc_commit").put("id", item.id),
            expectingCmd = null
        )
        val res = waitResult.await()
        if (res.optString("cmd") == "doc_error") {
            throw IllegalStateException("Band lưu bài ${item.title} thất bại: ${res.optString("reason", "unknown")}")
        }
    }

    private fun parseManifestEntries(json: JSONObject?): List<BandManifestEntry> {
        val arr = json?.optJSONArray("items") ?: return emptyList()
        val out = mutableListOf<BandManifestEntry>()
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            val id = o.optString("id", "")
            if (id.isEmpty()) continue
            out.add(
                BandManifestEntry(
                    id = id,
                    hash = o.optString("hash", ""),
                    pin = o.optInt("pin", 0),
                    tag = o.optString("tag", ""),
                    updatedAt = o.optLong("updatedAt", 0L)
                )
            )
        }
        return out
    }
}
