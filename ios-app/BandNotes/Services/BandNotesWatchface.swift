import Foundation

// Public Xiaomi WatchFace protocol: type 4, Command.watch_face field 6.
// This installer accepts only the bundled, original face for model M2345B1.
enum BandNotesWatchface {
    static let id = "366241229"
    static let version: UInt64 = 65539
    static let sha256 = "ad4d41430124d19eb2fcb62010844c007472244955509ff8fcfb7e2b134b5c66"

    struct Item: Equatable {
        let id: String
        let name: String
        let version: UInt64?
        var isCurrent: Bool = false
    }

    static func command(_ subtype: UInt32, body: ((inout ProtoWriter) -> Void)? = nil) -> Data {
        var writer = ProtoWriter()
        writer.writeUInt32(field: 1, value: 4)
        writer.writeUInt32(field: 2, value: subtype)
        if let body = body { writer.writeMessage(field: 6, body) }
        return writer.data
    }

    static func prepare(size: UInt32, version: UInt64 = BandNotesWatchface.version) -> Data {
        command(4) { face in
            face.writeMessage(field: 6) { info in
                info.writeString(field: 1, value: id)
                info.writeUInt32(field: 2, value: size)
                info.writeUInt64(field: 3, value: version)
            }
        }
    }

    private static func payload(_ packet: MiWearParsedPacket, subtype: UInt32) -> [ProtoField]? {
        guard packet.type == 4, packet.subtype == subtype,
              packet.status == nil || packet.status == 0,
              let data = packet.firstBytes(field: 6) else { return nil }
        return ProtoReader.parse(data)
    }

    static func prepareStatus(_ packet: MiWearParsedPacket) -> UInt64? {
        guard let fields = payload(packet, subtype: 4) else { return nil }
        if let reply = fields.first(where: { $0.number == 9 })?.bytes {
            guard let detail = ProtoReader.parse(reply),
                  let name = detail.first(where: { $0.number == 1 })?.bytes,
                  String(data: name, encoding: .utf8) == id else { return nil }
            return detail.first(where: { $0.number == 2 })?.varint
        }
        return fields.first(where: { $0.number == 5 })?.varint
    }

    static func installResult(_ packet: MiWearParsedPacket) -> (id: String, code: UInt64)? {
        guard let fields = payload(packet, subtype: 5),
              let value = fields.first(where: { $0.number == 7 })?.bytes,
              let result = ProtoReader.parse(value),
              let name = result.first(where: { $0.number == 1 })?.bytes,
              let name = String(data: name, encoding: .utf8),
              let code = result.first(where: { $0.number == 2 })?.varint else { return nil }
        return (name, code)
    }

    static func installed(_ packet: MiWearParsedPacket) -> [Item]? {
        guard let fields = payload(packet, subtype: 0),
              let value = fields.first(where: { $0.number == 1 })?.bytes,
              let list = ProtoReader.parse(value) else { return nil }
        var items: [Item] = []
        for field in list where field.number == 1 {
            guard let data = field.bytes, let item = ProtoReader.parse(data),
                  let name = item.first(where: { $0.number == 1 })?.bytes,
                  let name = String(data: name, encoding: .utf8), !name.isEmpty else { return nil }
            let title = item.first(where: { $0.number == 2 })?.bytes.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            items.append(Item(id: name, name: title, version: item.first(where: { $0.number == 5 })?.varint,
                              isCurrent: item.first(where: { $0.number == 3 })?.varint == 1))
        }
        guard Set(items.map(\.id)).count == items.count else { return nil }
        return items
    }

    static func hasExpectedHeader(_ data: Data) -> Bool {
        guard data.count >= 168, data.count <= 512_000,
              Array(data.prefix(4)) == [0x5a, 0xa5, 0x34, 0x12],
              String(data: data.subdata(in: 40..<58).prefix { $0 != 0 }, encoding: .ascii) == id else { return false }
        let bytes = Array(data.prefix(8))
        let value = UInt64(bytes[4]) | UInt64(bytes[5]) << 8 | UInt64(bytes[6]) << 16 | UInt64(bytes[7]) << 24
        // 0x04 is reserved in the stock compiler, not the transfer version.
        return value == 0
    }
}
