# Offline watchface reader (iOS 1.1.9)

This replaces the failed QuickApp launch button with a self-contained reader for
Band 9 Global M2345B1 (192×490). It does not require an RPK or change the phone's
pairing/profile. All artwork and Lua here are original BandNotes material.

iPhone CoreText paginates selected notes into PNGs. The manifest contains only
bounded page counts. Lua reads that manifest and local images; it has no shell,
network, registry or pairing operations. Home shows time and the snapshot date.
Tap ĐỌC GHI CHÚ, select a note with TRƯỚC/SAU, tap ĐỌC BÀI NÀY, then turn pages.
Back goes to the note list; VỀ ĐỒNG HỒ goes home. Long press still bubbles to the
system face picker. Text is plain readable content (or original text in raw mode).

Synchronizing explicitly regenerates the complete snapshot of `syncToBand` notes,
including deletions. Limits are 10 notes, 40 pages and 420,000 bytes for the whole
face. Oversize content is rejected before Bluetooth transmission, never silently
truncated. iPhone originals are unchanged. Reading requires no active BLE link.
Automatic QuickApp sync is disabled by default in reader mode. After editing,
tap sync again; this is not Delta Sync. The legacy QuickApp mode remains opt-in.

The stock EasyFace 4.51 compiler builds the immutable template with ID 366241229.
`build_reader.py` requires a fresh directory. iPhone pins its SHA-256, appends only
the reader's own PNG/manifest records and a replacement AppData table, retains all
Lua entry IDs and original resource offsets, and keeps the stock header reserved bytes unchanged. The incrementing version
is sent as PrepareInfo.version_code in the public transfer protocol. It does not modify a signed/encrypted watchface or firmware. No checksum
or signature bypass is involved. Gen2 AppData reference:
https://github.com/m0tral/UnpackMiColorFace/blob/master/Decompiler/FaceV2Decompiler.cs

Transfer uses the existing normal iOS session, standard WatchFace prepare/report
and Mass type 0x10. Same owned ID/new version updates the snapshot; no old faces
are removed. Install acknowledgement and face list/version are checked. Selecting
the new face is attempted using standard SET_WATCH_FACE; manual selection remains
available. An acknowledgement does not prove that pixels/navigation work on the
physical firmware.

Mi Fitness and BandNotes must take turns owning BLE during transfer. Temporarily
close Mi Fitness, connect BandNotes normally, sync, disconnect BandNotes, reopen
Mi Fitness. Do not reset, unpair or use Connect new phone. Retention after Mi Fitness
reconnect and a second update of the same face still require user device testing.

Validation includes five production Lua navigation/empty/bounds/lifecycle tests,
portable Swift container/protocol tests and iOS CoreText Unicode pagination plus
real template round-trip tests. Physical validation is pending; the previous v3
Steps button was verified, but its QuickApp launch route was not supported.

Required device checks: first sync/read, all pages including Vietnamese, offline
read, reopen Mi Fitness/read again, edit/delete a note and resync the same face.
Confirm unrelated faces and existing pairing remain intact. The RPK and original
phone library are preserved as fallback.
