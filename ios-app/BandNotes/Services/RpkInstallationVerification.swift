import Foundation

enum RpkInstallationVerification {
    static func runningVersion(_ response: [String: Any]?, minimumVersion: String? = nil) throws -> String {
        guard response?["cmd"] as? String == "pong",
              let version = response?["version"] as? String,
              !version.isEmpty else {
            throw MiWearProtocolError.installFailed("Đồng hồ chưa phản hồi kiểm tra chạy BandNotes. Chưa xác nhận ứng dụng mở được.")
        }
        if let minimumVersion = minimumVersion,
           version.compare(minimumVersion, options: .numeric) == .orderedAscending {
            throw MiWearProtocolError.installFailed("Đồng hồ đang chạy BandNotes v\(version), chưa phải bản mới v\(minimumVersion).")
        }
        return version
    }

    static func confirm(
        packageName: String,
        minimumVersion: UInt32,
        apps: [RpkAppInfo],
        result: (status: UInt32, packageName: String)?
    ) throws -> RpkAppInfo {
        if let result = result,
           result.packageName.isEmpty || result.packageName == packageName,
           result.status != 0 {
            throw MiWearProtocolError.installFailed("Đồng hồ báo cài đặt thất bại (status=\(result.status)). Chưa xác nhận cài được BandNotes.")
        }
        guard let app = apps.first(where: { $0.packageName == packageName }) else {
            throw MiWearProtocolError.installFailed("Đã gửi tệp nhưng danh sách ứng dụng của đồng hồ chưa có BandNotes. Một số firmware quốc tế hạn chế cài QuickApp; chưa thể kết luận chỉ từ việc truyền tệp.")
        }
        guard app.versionCode >= minimumVersion, !app.fingerprint.isEmpty else {
            throw MiWearProtocolError.installFailed("Đồng hồ có mục BandNotes nhưng chưa xác nhận được phiên bản vừa cài hoặc thông tin để mở ứng dụng. Không coi lần cài này là thành công.")
        }
        return app
    }
}
