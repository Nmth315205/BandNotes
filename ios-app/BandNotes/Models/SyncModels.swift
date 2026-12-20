import Foundation

public struct BandManifestEntry: Equatable, Sendable {
    public let id: String
    public let hash: String
    public let pin: Int
    public let tag: String
    public let updatedAt: Int
}

public struct DeltaSyncPlan: Equatable, Sendable {
    public let toUpload: [PreparedBandNote]
    public let toUpdateMeta: [PreparedBandNote]
    public let toDeleteIDs: [String]

    public var totalOperations: Int {
        toUpload.count + toUpdateMeta.count + toDeleteIDs.count
    }

    public var isEmpty: Bool {
        totalOperations == 0
    }
}

public struct SavedBandProfile: Codable, Equatable, Sendable {
    public var peripheralID: String
    public var deviceName: String
    public var authKeyHex: String
    public var region: String
    public var autoSyncEnabled: Bool

    public init(
        peripheralID: String = "",
        deviceName: String = "",
        authKeyHex: String = "",
        region: String = "CN",
        autoSyncEnabled: Bool = true
    ) {
        self.peripheralID = peripheralID
        self.deviceName = deviceName
        self.authKeyHex = authKeyHex
        self.region = region
        self.autoSyncEnabled = autoSyncEnabled
    }
}
