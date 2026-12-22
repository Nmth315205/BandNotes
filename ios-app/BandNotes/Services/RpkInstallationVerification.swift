import Foundation

enum RpkInstallationVerification {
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
