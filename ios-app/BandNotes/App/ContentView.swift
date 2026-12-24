import SwiftUI

public struct ContentView: View {
    @StateObject private var repo = NoteRepository()
    @StateObject private var ble = MiBandBLEManager()
    @StateObject private var syncEngine = BandSyncEngine()
    @AppStorage("BandNotes.faceReaderMode") private var usesFaceReader = true
    @State private var readerMessage: String?
    @State private var didAttemptAutoConnect = false

    public init() {}

    public var body: some View {
        TabView {
            LibraryView(
                repo: repo,
                ble: ble,
                syncEngine: syncEngine,
                onTriggerSync: triggerDeltaSync
            )
            .tabItem {
                Label("Ghi chú", systemImage: "doc.text.fill")
            }

            ConnectionView(
                repo: repo,
                ble: ble,
                syncEngine: syncEngine,
                onTriggerSync: triggerDeltaSync
            )
            .tabItem {
                Label("Mi Band", systemImage: "applewatch.radiowaves.left.and.right")
            }
        }
        .alert("Đồng bộ mặt đồng hồ", isPresented: Binding(get: { readerMessage != nil }, set: { if !$0 { readerMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(readerMessage ?? "") }
        .onChange(of: ble.bluetoothState) { newState in
            if newState == .poweredOn {
                attemptAutoConnectAndSync()
            }
        }
    }

    private func attemptAutoConnectAndSync() {
        guard !usesFaceReader, !didAttemptAutoConnect,
              repo.bandProfile.autoSyncEnabled,
              let uuid = UUID(uuidString: repo.bandProfile.peripheralID),
              repo.bandProfile.authKeyHex.count == 32 else {
            return
        }
        didAttemptAutoConnect = true
        Task {
            do {
                try await ble.connect(
                    deviceID: uuid,
                    authKeyHex: repo.bandProfile.authKeyHex,
                    region: repo.bandProfile.region
                )
                if ble.targetAppRef != nil {
                    _ = try await syncEngine.syncNow(notes: repo.notes, ble: ble)
                }
            } catch {
                ble.log("Auto-connect/sync bỏ qua: \(error.localizedDescription)")
            }
        }
    }

    private func triggerDeltaSync() {
        guard !ble.isInstallingRpk, !syncEngine.isSyncing else { return }
        Task {
            do {
                if usesFaceReader {
                    let message = try await ble.installBandNotesWatchface(notes: repo.syncEnabledNotes)
                    syncEngine.statusText = message
                    readerMessage = message
                } else {
                    _ = try await syncEngine.syncNow(notes: repo.notes, ble: ble)
                }
            } catch {
                syncEngine.statusText = "Lỗi đồng bộ: \(error.localizedDescription)"
                if usesFaceReader { readerMessage = error.localizedDescription }
                ble.log("Lỗi đồng bộ: \(error.localizedDescription)")
            }
        }
    }
}
