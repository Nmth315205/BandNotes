import SwiftUI
import UniformTypeIdentifiers

public struct LibraryView: View {
    @ObservedObject public var repo: NoteRepository
    @ObservedObject public var ble: MiBandBLEManager
    @ObservedObject public var syncEngine: BandSyncEngine
    public let onTriggerSync: () -> Void

    @AppStorage("BandNotes.faceReaderMode") private var usesFaceReader = true
    @State private var searchText: String = ""
    @State private var selectedFilter: String = "__ALL__"
    @State private var editingNote: NoteItem?
    @State private var isCreatingNew: Bool = false
    @State private var importMessage: String?

    public init(
        repo: NoteRepository,
        ble: MiBandBLEManager,
        syncEngine: BandSyncEngine,
        onTriggerSync: @escaping () -> Void
    ) {
        self.repo = repo
        self.ble = ble
        self.syncEngine = syncEngine
        self.onTriggerSync = onTriggerSync
    }

    private var filteredNotes: [NoteItem] {
        repo.sortedNotes(repo.notes).filter { note in
            let matchesFilter: Bool
            if selectedFilter == "__ALL__" {
                matchesFilter = true
            } else if selectedFilter == "__PIN__" {
                matchesFilter = note.isPinned
            } else if selectedFilter == "__SYNC__" {
                matchesFilter = note.syncToBand
            } else {
                matchesFilter = note.tag.trimmingCharacters(in: .whitespacesAndNewlines) == selectedFilter
            }

            guard matchesFilter else { return false }
            guard !searchText.isEmpty else { return true }
            return note.title.localizedCaseInsensitiveContains(searchText)
                || note.rawContent.localizedCaseInsensitiveContains(searchText)
                || note.tag.localizedCaseInsensitiveContains(searchText)
        }
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Filter bar
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        filterChip(id: "__ALL__", label: "Tất cả (\(repo.notes.count))")
                        filterChip(id: "__PIN__", label: "★ Ghim")
                        filterChip(id: "__SYNC__", label: "Bật đồng bộ (\(repo.syncEnabledNotes.count))")
                        ForEach(repo.allTags, id: \.self) { tag in
                            filterChip(id: tag, label: "#\(tag)")
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                }

                // Sync status banner when syncing or connected
                if syncEngine.isSyncing {
                    VStack(spacing: 4) {
                        ProgressView(value: syncEngine.progress)
                        Text(syncEngine.statusText)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 8)
                }

                if let msg = importMessage {
                    HStack {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                        Text(msg)
                            .font(.caption)
                        Spacer()
                        Button("Đóng") { importMessage = nil }
                            .font(.caption)
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 6)
                    .background(Color.green.opacity(0.1))
                }

                if filteredNotes.isEmpty {
                    VStack(spacing: 12) {
                        Spacer()
                        Image(systemName: "doc.text")
                            .font(.system(size: 42))
                            .foregroundColor(.secondary)
                        Text("Chưa có văn bản phù hợp")
                            .font(.headline)
                        Text("Bấm + để tạo ghi chú mới hoặc nhập file .md / .txt từ ứng dụng Tệp (Files) / Obsidian.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                        Spacer()
                    }
                } else {
                    List {
                        ForEach(filteredNotes) { note in
                            Button {
                                editingNote = note
                            } label: {
                                noteRow(note)
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    repo.togglePin(id: note.id)
                                    autoSyncIfReady()
                                } label: {
                                    Label(note.isPinned ? "Bỏ ghim" : "Ghim", systemImage: note.isPinned ? "star.slash" : "star.fill")
                                }
                                .tint(.orange)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    repo.delete(id: note.id)
                                    autoSyncIfReady()
                                } label: {
                                    Label("Xóa", systemImage: "trash")
                                }
                                Button {
                                    repo.toggleSync(id: note.id)
                                    autoSyncIfReady()
                                } label: {
                                    Label(note.syncToBand ? "Ẩn Band" : "Lên Band", systemImage: "applewatch")
                                }
                                .tint(.blue)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("BandNotes")
            .searchable(text: $searchText, prompt: "Tìm tiêu đề, thẻ, nội dung...")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        openImportFilePicker()
                    } label: {
                        Label("Nhập .md/.txt", systemImage: "square.and.arrow.down")
                    }
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    if ble.connectionState.isReady {
                        Button {
                            onTriggerSync()
                        } label: {
                            Image(systemName: syncEngine.isSyncing ? "arrow.triangle.2.circlepath.circle.fill" : "arrow.triangle.2.circlepath")
                        }
                        .disabled(syncEngine.isSyncing || ble.isInstallingRpk)
                    }
                    Button {
                        isCreatingNew = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $isCreatingNew) {
                NoteEditorView(
                    note: NoteItem(title: "", rawContent: "", stripMarkdown: true, renderMode: .markdown),
                    existingTags: repo.allTags,
                    onSave: { newNote in
                        repo.upsert(newNote)
                        autoSyncIfReady()
                    }
                )
            }
            .sheet(item: $editingNote) { note in
                NoteEditorView(
                    note: note,
                    existingTags: repo.allTags,
                    onSave: { updated in
                        repo.upsert(updated)
                        autoSyncIfReady()
                    },
                    onDelete: {
                        repo.delete(id: note.id)
                        autoSyncIfReady()
                    }
                )
            }
        }
    }

    private func openImportFilePicker() {
        NativeDocumentPicker.shared.presentFilePicker(
            contentTypes: NativeDocumentPicker.noteFileTypes,
            allowsMultipleSelection: true,
            asCopy: true
        ) { urls in
            let count = repo.importFiles(urls: urls)
            if count > 0 {
                importMessage = "Đã nhập \(count) tệp văn bản."
                autoSyncIfReady()
            }
        }
    }

    private func autoSyncIfReady() {
        if !usesFaceReader && ble.connectionState.isReady && repo.bandProfile.autoSyncEnabled {
            onTriggerSync()
        }
    }

    private func filterChip(id: String, label: String) -> some View {
        let active = selectedFilter == id
        return Button {
            selectedFilter = id
        } label: {
            Text(label)
                .font(.subheadline)
                .fontWeight(active ? .semibold : .regular)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(active ? Color.accentColor : Color.secondary.opacity(0.14))
                .foregroundColor(active ? .white : .primary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func noteRow(_ note: NoteItem) -> some View {
        let previewText = note.stripMarkdown
            ? TextProcessor.cleanMarkdown(note.rawContent)
            : note.rawContent
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if note.isPinned {
                    Image(systemName: "star.fill")
                        .font(.caption)
                        .foregroundColor(.orange)
                }
                Text(note.title.isEmpty ? "Không tiêu đề" : note.title)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                if note.syncToBand {
                    Image(systemName: "applewatch")
                        .font(.caption)
                        .foregroundColor(.blue)
                }
            }

            Text(previewText.replacingOccurrences(of: "\n", with: " "))
                .font(.subheadline)
                .foregroundColor(.secondary)
                .lineLimit(2)

            HStack(spacing: 8) {
                if !note.tag.isEmpty {
                    Text("#\(note.tag)")
                        .font(.caption)
                        .foregroundColor(.blue)
                }
                Text(note.effectiveRenderMode.shortBadge)
                    .font(.caption2)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(note.effectiveRenderMode == .markdown ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.12))
                    .foregroundColor(note.effectiveRenderMode == .markdown ? .accentColor : .primary)
                    .clipShape(Capsule())
                Spacer()
                Text("\(previewText.count) ký tự")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}
