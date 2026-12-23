import Foundation

// CompanionDevice.device_type from Xiaomi's account protocol. This changes
// companion metadata only; authentication proofs and encryption stay unchanged.
public enum MiWearCompanionProfile: UInt32 {
    case android = 0
    case ios = 1

    public var label: String {
        self == .ios ? "iOS" : "Tương thích Android (Band 9)"
    }
}

// Opt in for one peripheral, rather than changing every Xiaomi device on iOS.
final class CompanionProfilePreferences {
    private let defaults: UserDefaults
    private let prefix = "BandNotes.companionProfile."

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func profile(for deviceID: UUID) -> MiWearCompanionProfile {
        guard let number = defaults.object(forKey: prefix + deviceID.uuidString) as? NSNumber,
              number.intValue == Int(MiWearCompanionProfile.android.rawValue) else { return .ios }
        return .android
    }

    func set(_ profile: MiWearCompanionProfile, for deviceID: UUID) {
        let key = prefix + deviceID.uuidString
        if profile == .ios { defaults.removeObject(forKey: key) }
        else { defaults.set(profile.rawValue, forKey: key) }
    }
}
