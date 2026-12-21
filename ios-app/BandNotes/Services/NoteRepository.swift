import Foundation

@MainActor
public final class NoteRepository: ObservableObject {
    @Published public var notes: [NoteItem] = []
    @Published public var bandProfile: SavedBandProfile = SavedBandProfile()

    private let notesFileURL: URL
    private let profileKey = "bandnotes_saved_band_profile_v1"

    public init(storageDirectory: URL? = nil) {
        let baseDir = storageDirectory
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.notesFileURL = baseDir.appendingPathComponent("bandnotes_library.json")
        loadProfile()
        loadNotes()
    }

    // MARK: - Queries
    public var allTags: [String] {
        let set = Set(notes.map { $0.tag.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })
        return set.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    public var syncEnabledNotes: [NoteItem] {
        sortedNotes(notes.filter(\.syncToBand))
    }

    public func sortedNotes(_ input: [NoteItem]) -> [NoteItem] {
        input.sorted { a, b in
            if a.isPinned != b.isPinned { return a.isPinned }
            return a.updatedAt > b.updatedAt
        }
    }

    // MARK: - CRUD
    public func upsert(_ note: NoteItem) {
        var copy = note
        copy.updatedAt = Date()
        if let idx = notes.firstIndex(where: { $0.id == copy.id }) {
            notes[idx] = copy
        } else {
            notes.insert(copy, at: 0)
        }
        notes = sortedNotes(notes)
        saveNotes()
    }

    public func delete(id: String) {
        notes.removeAll { $0.id == id }
        saveNotes()
    }

    public func togglePin(id: String) {
        guard let idx = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[idx].isPinned.toggle()
        notes[idx].updatedAt = Date()
        notes = sortedNotes(notes)
        saveNotes()
    }

    public func toggleSync(id: String) {
        guard let idx = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[idx].syncToBand.toggle()
        notes[idx].updatedAt = Date()
        saveNotes()
    }

    // MARK: - Import .md / .txt files (Files / Obsidian)
    public func importFiles(urls: [URL], defaultTag: String = "") -> Int {
        var imported = 0
        for url in urls {
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }

            guard let data = try? Data(contentsOf: url),
                  let content = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) else {
                continue
            }

            let ext = url.pathExtension.lowercased()
            let title = url.deletingPathExtension().lastPathComponent
            let isMarkdown = (ext == "md" || ext == "markdown")
            let note = NoteItem(
                title: title.isEmpty ? "Tệp nhập" : title,
                rawContent: content,
                tag: defaultTag,
                isPinned: false,
                syncToBand: true,
                stripMarkdown: isMarkdown,
                updatedAt: Date()
            )
            upsert(note)
            imported += 1
        }
        return imported
    }

    // MARK: - Persistence
    public func saveProfile() {
        if let data = try? JSONEncoder().encode(bandProfile) {
            UserDefaults.standard.set(data, forKey: profileKey)
        }
    }

    private func loadProfile() {
        if let data = UserDefaults.standard.data(forKey: profileKey),
           let decoded = try? JSONDecoder().decode(SavedBandProfile.self, from: data) {
            bandProfile = decoded
        }
    }

    private func saveNotes() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(notes) {
            try? data.write(to: notesFileURL, options: .atomic)
        }
    }

    private func loadNotes() {
        if let data = try? Data(contentsOf: notesFileURL),
           let decoded = try? JSONDecoder().decode([NoteItem].self, from: data) {
            notes = sortedNotes(decoded)
            return
        }

        // First-launch starter note
        notes = [
            NoteItem(
                title: "Hướng dẫn BandNotes",
                rawContent: """
                # Chào mừng tới BandNotes

                Bạn có thể soạn **Markdown** hoặc dán **văn bản thuần** ngay trên iPhone, sau đó đẩy lên Xiaomi Smart Band / Watch chạy Vela OS.

                ## Tính năng nổi bật
                - [x] Tiêu đề màu, danh sách & checklist
                - [x] Bảng Markdown cuộn ngang mượt mà
                - [ ] Thử bấm **Xem trước Band 212×520** ngay!

                > **Mẹo:** Công thức như $\\frac{1}{8} AaBB$ hay $F_1$ sẽ tự chuẩn hóa gọn cho màn hình đồng hồ.

                | Chế độ | Mô tả |
                | --- | --- |
                | Markdown đẹp | Giữ cấu trúc, màu & bảng |
                | Văn bản sạch | Gọn nhẹ tối đa |
                """,
                tag: "Hướng dẫn",
                isPinned: true,
                syncToBand: true,
                stripMarkdown: true,
                renderMode: .markdown
            )
        ]
        saveNotes()
    }
}
