import Foundation

public enum BandRenderMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case markdown = "markdown"
    case cleanPlain = "cleanPlain"
    case rawPlain = "rawPlain"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .markdown: return "Markdown đẹp"
        case .cleanPlain: return "Văn bản sạch"
        case .rawPlain: return "Giữ nguyên gốc"
        }
    }

    public var shortBadge: String {
        switch self {
        case .markdown: return "Markdown"
        case .cleanPlain: return "Văn bản sạch"
        case .rawPlain: return "Nguyên gốc"
        }
    }

    public var descriptionText: String {
        switch self {
        case .markdown:
            return "Giữ tiêu đề màu, danh sách, checklist, trích dẫn, khung công thức và bảng cuộn ngang trên Band."
        case .cleanPlain:
            return "Gỡ toàn bộ ký tự Markdown thành văn bản thuần gọn nhẹ (vẫn giữ bản gốc trên iPhone)."
        case .rawPlain:
            return "Hiển thị nguyên văn mọi ký tự thô lên Band."
        }
    }
}

public struct BandBlock: Equatable, Sendable {
    public enum Kind: String, Equatable, Sendable {
        case h1
        case h2
        case h3
        case bold
        case p
        case li
        case todo
        case quote
        case code
        case table
        case hr
    }

    public let kind: Kind
    public let text: String
    public let label: String
    public let marker: String
    public let indent: Int
    public let checked: Bool
    public let headers: [String]
    public let rows: [[String]]
    public let colWidths: [Int]

    public init(
        kind: Kind,
        text: String = "",
        label: String = "",
        marker: String = "",
        indent: Int = 0,
        checked: Bool = false,
        headers: [String] = [],
        rows: [[String]] = [],
        colWidths: [Int] = []
    ) {
        self.kind = kind
        self.text = text
        self.label = label
        self.marker = marker
        self.indent = indent
        self.checked = checked
        self.headers = headers
        self.rows = rows
        self.colWidths = colWidths
    }

    public var totalTableWidth: Int {
        colWidths.reduce(0, +)
    }

    public func toJSONObject() -> [String: Any] {
        var obj: [String: Any] = ["t": kind.rawValue]
        switch kind {
        case .h1, .h2, .h3, .bold, .code:
            obj["x"] = text
        case .p, .quote:
            obj["x"] = text
            if !label.isEmpty { obj["l"] = label }
        case .li:
            obj["x"] = text
            if !marker.isEmpty { obj["m"] = marker }
            if indent > 0 { obj["i"] = indent }
            if !label.isEmpty { obj["l"] = label }
        case .todo:
            obj["x"] = text
            obj["c"] = checked ? 1 : 0
        case .table:
            obj["h"] = headers
            obj["r"] = rows
            obj["w"] = colWidths
            obj["tw"] = totalTableWidth
        case .hr:
            break
        }
        return obj
    }

    public var plainFallbackText: String {
        switch kind {
        case .hr:
            return "────────"
        case .todo:
            return (checked ? "☑ " : "☐ ") + text
        case .li:
            let prefix = indent > 0 ? "  " : ""
            let m = marker.isEmpty ? "•" : marker
            return label.isEmpty ? "\(prefix)\(m) \(text)" : "\(prefix)\(m) \(label) \(text)"
        case .table:
            var lines: [String] = []
            if !headers.isEmpty { lines.append(headers.joined(separator: " | ")) }
            for row in rows {
                lines.append(row.joined(separator: " | "))
            }
            return lines.joined(separator: "\n")
        default:
            return label.isEmpty ? text : "\(label) \(text)"
        }
    }

    public var approxCharCount: Int {
        switch kind {
        case .hr:
            return 0
        case .table:
            let hCount = headers.reduce(0) { $0 + $1.count }
            let rCount = rows.reduce(0) { acc, row in acc + row.reduce(0) { $0 + $1.count } }
            return hCount + rCount
        default:
            return label.count + text.count
        }
    }
}

public struct NoteItem: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var rawContent: String
    public var tag: String
    public var isPinned: Bool
    public var syncToBand: Bool
    public var stripMarkdown: Bool
    public var renderMode: BandRenderMode?
    public var updatedAt: Date

    public init(
        id: String = "n_" + UUID().uuidString.prefix(8).lowercased(),
        title: String,
        rawContent: String,
        tag: String = "",
        isPinned: Bool = false,
        syncToBand: Bool = true,
        stripMarkdown: Bool = true,
        renderMode: BandRenderMode? = nil,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.rawContent = rawContent
        self.tag = tag
        self.isPinned = isPinned
        self.syncToBand = syncToBand
        self.stripMarkdown = stripMarkdown
        self.renderMode = renderMode
        self.updatedAt = updatedAt
    }

    public var effectiveRenderMode: BandRenderMode {
        get {
            if let explicit = renderMode {
                return explicit
            }
            return stripMarkdown ? .markdown : .rawPlain
        }
        set {
            renderMode = newValue
            stripMarkdown = (newValue != .rawPlain)
        }
    }

    public var preparedPayload: PreparedBandNote {
        TextProcessor.prepareForBand(note: self)
    }
}

public struct PreparedBandNote: Equatable, Sendable {
    public let id: String
    public let title: String
    public let tag: String
    public let pin: Int
    public let renderMode: BandRenderMode
    public let blocks: [BandBlock]
    public let paragraphs: [String]
    public let contentHash: String
    public let fullHash: String
    public let charCount: Int
    public let bodyJsonData: Data
}

public enum BandFontSize: String, CaseIterable, Identifiable, Sendable {
    case small = "S"
    case medium = "M"
    case large = "L"

    public var id: String { rawValue }

    public var pointSize: CGFloat {
        switch self {
        case .small: return 17
        case .medium: return 21
        case .large: return 25
        }
    }

    public var lineSpacing: CGFloat {
        switch self {
        case .small: return 5
        case .medium: return 6
        case .large: return 8
        }
    }
}
