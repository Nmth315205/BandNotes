import Foundation

// Ordinary, unsigned Gen2 AppData records. The immutable Lua entry IDs and all
// existing resource offsets are retained. This accepts only our pinned template
// at the call site; it is not an editor for arbitrary watchfaces.
enum FaceReaderContainer {
    static let maxBytes = 420_000
    static let prefix = "_lua/reader/"
    struct Entry {
        let id: UInt32
        let unknown: UInt32
        let name: String
        let payload: Data
        let offset: UInt32
        let length: UInt32
    }
    enum Failure: LocalizedError {
        case invalid, tooLarge, assets
        var errorDescription: String? {
            switch self {
            case .invalid: return "Gói mặt đồng hồ không đúng cấu trúc Reader. Chưa truyền tệp."
            case .tooLarge: return "Ghi chú vượt dung lượng mặt đồng hồ (420 KB). Hãy giảm số bài bật ‘Lên Band’ rồi đồng bộ lại. Bản gốc vẫn ở iPhone."
            case .assets: return "Thiếu trang đọc hoặc dữ liệu ghi chú không hợp lệ. Chưa truyền tệp."
            }
        }
    }
    static func word(_ data: Data, _ at: Int) throws -> UInt32 {
        guard at >= 0, at <= data.count - 4 else { throw Failure.invalid }
        return (0..<4).reduce(UInt32(0)) { $0 | UInt32(data[at + $1]) << (8 * $1) }
    }
    private static func put(_ value: UInt32, into data: inout Data, at: Int) {
        for i in 0..<4 { data[at + i] = UInt8(truncatingIfNeeded: value >> (8 * i)) }
    }
    private static func append(_ value: UInt32, to data: inout Data) {
        for i in 0..<4 { data.append(UInt8(truncatingIfNeeded: value >> (8 * i))) }
    }
    private static func section(_ data: Data) throws -> Int {
        guard data.count >= 256, data.count <= maxBytes,
              Array(data.prefix(4)) == [0x5a,0xa5,0x34,0x12], data[28] == 1,
              String(data: data.subdata(in: 40..<58).prefix { $0 != 0 }, encoding: .ascii) == BandNotesWatchface.id else { throw Failure.invalid }
        let slot = 168 + 4 * (Int(data[24]) + Int(data[29]))
        guard slot + 88 <= data.count else { throw Failure.invalid }
        return slot + 8 + 5 * 8
    }
    static func entries(_ data: Data) throws -> [Entry] {
        let at = try section(data)
        let count = Int(try word(data, at)), table = Int(try word(data, at + 4))
        guard count > 0, count <= 256, table % 4 == 0, table >= 256,
              table <= data.count - count * 16 else { throw Failure.invalid }
        var result: [Entry] = []
        var names = Set<String>(), ids = Set<UInt32>()
        for i in 0..<count {
            let pos = table + i * 16
            let id = try word(data, pos), unknown = try word(data, pos + 4)
            let offset = try word(data, pos + 8), length = try word(data, pos + 12)
            let start = Int(offset), size = Int(length)
            guard id >> 24 == 5, start >= 256, start % 4 == 0, size >= 21,
                  start <= data.count - size else { throw Failure.invalid }
            let descriptor = try word(data, start)
            let nameSize = Int(descriptor >> 24), payloadSize = Int(descriptor & 0xffffff)
            guard nameSize > 0, 20 + nameSize + payloadSize == size,
                  data[(start + 4)..<(start + 20)].allSatisfy({ $0 == 0 }),
                  let name = String(data: data.subdata(in: (start + 20)..<(start + 20 + nameSize)), encoding: .ascii),
                  name.hasPrefix(prefix), !name.contains(".."), !name.contains("\\"),
                  names.insert(name).inserted, ids.insert(id).inserted else { throw Failure.invalid }
            result.append(Entry(id: id, unknown: unknown, name: name,
                                payload: data.subdata(in: (start + 20 + nameSize)..<(start + size)), offset: offset, length: length))
        }
        guard result.contains(where: { $0.name == prefix + "main.lua" }),
              result.contains(where: { $0.name == prefix + "index.dat" }) else { throw Failure.invalid }
        return result
    }
    static func repack(template: Data, images: [String: Data], pageCounts: [Int], version: UInt32) throws -> Data {
        guard pageCounts.count <= 10, pageCounts.allSatisfy({ (1...40).contains($0) }),
              pageCounts.reduce(0,+) <= 40, version > UInt32(BandNotesWatchface.version) else { throw Failure.assets }
        var expected: Set<String> = ["summary.png"]
        for (i,count) in pageCounts.enumerated() {
            expected.insert(String(format: "n%02d_title.png", i + 1))
            for page in 1...count { expected.insert(String(format: "n%02d_%03d.png", i + 1, page)) }
        }
        guard Set(images.keys) == expected, images.values.allSatisfy({
            !$0.isEmpty && $0.count <= maxBytes && Array($0.prefix(8)) == [137,80,78,71,13,10,26,10]
        }) else { throw Failure.assets }
        var assets = images
        assets["index.dat"] = Data((["BNR1",String(pageCounts.count)] + pageCounts.map(String.init)).joined(separator: "\n").appending("\n").utf8)
        var entries = try entries(template)
        var output = template
        var nextID = (entries.map(\.id).max() ?? 0x05000000) + 1
        for name in assets.keys.sorted() {
            let path = prefix + name
            let payload = assets[name]!
            while output.count % 4 != 0 { output.append(0) }
            let offset = UInt32(output.count)
            let filename = Data(path.utf8)
            let length = 20 + filename.count + payload.count
            guard output.count + length <= maxBytes else { throw Failure.tooLarge }
            append(UInt32(filename.count) << 24 | UInt32(payload.count), to: &output)
            output.append(Data(repeating: 0, count: 16)); output.append(filename); output.append(payload)
            let existing = entries.firstIndex { $0.name == path }
            let entry = Entry(id: existing.map { entries[$0].id } ?? nextID, unknown: 0, name: path,
                              payload: payload, offset: offset, length: UInt32(length))
            if let index = existing { entries[index] = entry }
            else { entries.append(entry); nextID += 1 }
        }
        while output.count % 4 != 0 { output.append(0) }
        let table = UInt32(output.count)
        for entry in entries {
            append(entry.id,to: &output); append(entry.unknown,to: &output)
            append(entry.offset,to: &output); append(entry.length,to: &output)
        }
        guard output.count <= maxBytes else { throw Failure.tooLarge }
        let at = try section(template)
        put(UInt32(entries.count),into: &output,at: at); put(table,into: &output,at: at + 4)
        put(version,into: &output,at: 4)
        _ = try self.entries(output)
        return output
    }
}
