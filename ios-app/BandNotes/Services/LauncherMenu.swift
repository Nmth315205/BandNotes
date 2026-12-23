import Foundation

enum LauncherMenuError: LocalizedError {
    case invalidResponse, unsafeSnapshot, ambiguousEntry, notAccepted

    var errorDescription: String? {
        switch self {
        case .invalidResponse: return "Vòng không trả về danh sách ứng dụng hợp lệ."
        case .unsafeSnapshot: return "Danh sách ứng dụng thiếu thông tin để cập nhật an toàn. Chưa thay đổi danh sách."
        case .ambiguousEntry: return "Có nhiều mục trùng tên BandNotes; chưa thay đổi danh sách."
        case .notAccepted: return "Firmware chưa xác nhận mục BandNotes trong danh sách chính."
        }
    }
}

// System 2/29 and 2/30, system(4).displayItems(10).
// Preserve the full list and unknown fields instead of replacing the native menu
// with a list constructed from the third-party RPK registry.
struct LauncherMenu {
    struct Entry {
        let raw: Data
        let code: String
        let name: String
        let disabled: Bool
        let isSettings: Bool
        let inMore: Bool

        var state: [String] {
            [code, name, String(disabled), String(isSettings), String(inMore)]
        }
    }

    let payload: Data
    let entries: [Entry]

    init(payload: Data) throws {
        guard payload.count < 32_000, let fields = ProtoReader.parse(payload) else {
            throw LauncherMenuError.invalidResponse
        }
        var parsed: [Entry] = []
        for field in fields where field.number == 1 {
            guard let raw = field.bytes, let item = ProtoReader.parse(raw),
                  let codeData = item.first(where: { $0.number == 1 })?.bytes,
                  let code = String(data: codeData, encoding: .utf8), !code.isEmpty else {
                throw LauncherMenuError.invalidResponse
            }
            let name = item.first(where: { $0.number == 2 })?.bytes.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            parsed.append(Entry(raw: raw, code: code, name: name,
                                disabled: (item.first { $0.number == 3 }?.varint ?? 0) != 0,
                                isSettings: (item.first { $0.number == 4 }?.varint ?? 0) == 1,
                                inMore: (item.first { $0.number == 6 }?.varint ?? 0) != 0))
        }
        guard !parsed.isEmpty, parsed.count < 256,
              Set(parsed.map(\.code)).count == parsed.count else {
            throw LauncherMenuError.invalidResponse
        }
        self.payload = payload
        self.entries = parsed
    }

    static func readCommand() -> Data {
        var writer = ProtoWriter()
        writer.writeUInt32(field: 1, value: 2)
        writer.writeUInt32(field: 2, value: 29)
        return writer.data
    }

    static func fromResponse(_ packet: MiWearParsedPacket) throws -> LauncherMenu {
        guard packet.type == 2, packet.subtype == 29,
              packet.status == nil || packet.status == 0,
              let system = packet.firstBytes(field: 4), let fields = ProtoReader.parse(system),
              let payload = fields.first(where: { $0.number == 10 })?.bytes else {
            throw LauncherMenuError.invalidResponse
        }
        return try LauncherMenu(payload: payload)
    }

    static func writeCommand(payload: Data) throws -> Data {
        let menu = try LauncherMenu(payload: payload)
        try menu.validateSettings()
        var writer = ProtoWriter()
        writer.writeUInt32(field: 1, value: 2)
        writer.writeUInt32(field: 2, value: 30)
        writer.writeMessage(field: 4) { $0.writeBytes(field: 10, value: payload) }
        return writer.data
    }

    private func validateSettings() throws {
        guard entries.contains(where: { $0.isSettings }),
              entries.filter({ $0.isSettings }).allSatisfy({ !$0.disabled }) else {
            throw LauncherMenuError.unsafeSnapshot
        }
    }

    func target(package: String, name: String) throws -> Entry? {
        let exact = entries.filter { $0.code == package }
        if let item = exact.first { return item }
        let named = entries.filter { $0.name.caseInsensitiveCompare(name) == .orderedSame }
        guard named.count <= 1 else { throw LauncherMenuError.ambiguousEntry }
        return named.first
    }

    func showing(package: String, name: String) throws -> LauncherMenu {
        try validateSettings()
        guard !package.isEmpty, !name.isEmpty else { throw LauncherMenuError.unsafeSnapshot }
        let existing = try target(package: package, name: name)
        guard existing?.isSettings != true else { throw LauncherMenuError.unsafeSnapshot }
        if let existing = existing, !existing.disabled && !existing.inMore { return self }

        var replacement: Data
        if let existing = existing {
            guard let fields = ProtoReader.parse(existing.raw) else { throw LauncherMenuError.invalidResponse }
            replacement = fields.filter { $0.number != 3 && $0.number != 6 }.reduce(into: Data()) { $0.append(Self.encode($1)) }
            var flags = ProtoWriter()
            flags.writeUInt32(field: 3, value: 0)
            flags.writeUInt32(field: 6, value: 0)
            replacement.append(flags.data)
        } else {
            // Ask the native menu to register the exact installed package ID.
            // Firmware may reject/filter it; the caller must read back and verify.
            var entry = ProtoWriter()
            entry.writeString(field: 1, value: package)
            entry.writeString(field: 2, value: name)
            entry.writeUInt32(field: 3, value: 0)
            entry.writeUInt32(field: 5, value: 1)
            entry.writeUInt32(field: 6, value: 0)
            replacement = entry.data
        }
        let fields = ProtoReader.parse(payload)!
        var updated = Data()
        for field in fields {
            if field.number == 1, let existing = existing, field.bytes == existing.raw {
                var writer = ProtoWriter()
                writer.writeBytes(field: 1, value: replacement)
                updated.append(writer.data)
            } else {
                updated.append(Self.encode(field))
            }
        }
        if existing == nil {
            var writer = ProtoWriter()
            writer.writeBytes(field: 1, value: replacement)
            updated.append(writer.data)
        }
        return try LauncherMenu(payload: updated)
    }

    func confirmsShowing(package: String, name: String, previous: LauncherMenu) -> Bool {
        do {
            guard let item = try target(package: package, name: name),
                  !item.disabled, !item.inMore, !item.isSettings else { return false }
            let old = try previous.target(package: package, name: name)
            let previousOthers = previous.entries.filter { $0.code != old?.code }.map(\.state)
            return entries.filter { $0.code != item.code }.map(\.state) == previousOthers
        } catch {
            return false
        }
    }

    func canRestore(_ saved: LauncherMenu, package: String, name: String) -> Bool {
        do {
            return try withoutTarget(package: package, name: name)
                == saved.withoutTarget(package: package, name: name)
        } catch { return false }
    }

    private func withoutTarget(package: String, name: String) throws -> Data {
        let item = try target(package: package, name: name)
        let fields = ProtoReader.parse(payload)!
        return fields.filter { !($0.number == 1 && item != nil && $0.bytes == item?.raw) }
            .reduce(into: Data()) { $0.append(Self.encode($1)) }
    }

    // Re-encode outer fields while retaining unknown protobuf values, order,
    // and the exact byte payload of every unrelated menu entry.
    private static func encode(_ field: ProtoField) -> Data {
        var writer = ProtoWriter()
        writer.writeTag(field: field.number, wireType: field.wireType)
        switch field.wireType {
        case 0: writer.writeVarint(field.varint!)
        case 2:
            writer.writeVarint(UInt64(field.bytes!.count))
            return writer.data + field.bytes!
        case 5:
            var value = field.fixed32!.littleEndian
            return writer.data + withUnsafeBytes(of: &value) { Data($0) }
        case 1:
            var value = field.fixed64!.littleEndian
            return writer.data + withUnsafeBytes(of: &value) { Data($0) }
        default: preconditionFailure("Unsupported field from ProtoReader")
        }
        return writer.data
    }
}
