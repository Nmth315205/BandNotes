import Foundation

public struct NoteItem: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var rawContent: String
    public var tag: String
    public var isPinned: Bool
    public var syncToBand: Bool
    public var stripMarkdown: Bool
    public var updatedAt: Date

    public init(
        id: String = "n_" + UUID().uuidString.prefix(8).lowercased(),
        title: String,
        rawContent: String,
        tag: String = "",
        isPinned: Bool = false,
        syncToBand: Bool = true,
        stripMarkdown: Bool = true,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.rawContent = rawContent
        self.tag = tag
        self.isPinned = isPinned
        self.syncToBand = syncToBand
        self.stripMarkdown = stripMarkdown
        self.updatedAt = updatedAt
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
