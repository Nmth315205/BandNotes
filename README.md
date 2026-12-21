<p align="center">
  <img src="assets/banner-vela.jpg" width="100%" alt="BandNotes — iPhone & Xiaomi Wearables (Vela OS) Showcase" />
</p>

<h1 align="center">BandNotes</h1>

<p align="center">
  <strong>Ứng dụng đọc &amp; đồng bộ ghi chú Markdown / văn bản thuần siêu nhẹ cho các dòng Xiaomi Smart Band &amp; đồng hồ Xiaomi Vela OS</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Android-8.0%2B_(APK)-22C55E?style=flat-square&logo=android" alt="Android 8.0+" />
  <img src="https://img.shields.io/badge/iOS-16.0%2B_(IPA)-0EA5E9?style=flat-square&logo=apple" alt="iOS 16+" />
  <img src="https://img.shields.io/badge/Xiaomi_Vela-Band_%26_Watch-38BDF8?style=flat-square" alt="Xiaomi Vela OS" />
  <img src="https://img.shields.io/badge/Sync-BLE_Direct_(Offline)-22C55E?style=flat-square" alt="Direct BLE Sync" />
  <img src="https://img.shields.io/badge/License-MIT-F5C451?style=flat-square" alt="MIT License" />
</p>

---

## Giới thiệu

**BandNotes** mang trải nghiệm lưu trữ và đọc văn bản ngắn gọn lên cổ tay cho hệ sinh thái thiết bị đeo chạy **Xiaomi Vela OS**, gồm 2 thành phần đồng bộ trực tiếp với nhau:

* **App trên thiết bị đeo (`BandNotes.rpk`)**: Trình đọc Markdown & văn bản siêu nhẹ tối ưu cho màn hình AMOLED nền đen `#000000` — hỗ trợ **tiêu đề màu (`H1–H3`)**, **danh sách 2 cấp**, **checklist (`✓`/`○`)**, **khung trích dẫn / công thức**, **bảng Markdown cuộn ngang**, lọc nhanh **Tất cả / ★ Ghim / Thẻ (`#Tag`)**, đổi cỡ chữ **S / M / L**, và giữ sáng màn hình an toàn khi đọc.
* **App trên điện thoại (`BandNotes-android.apk` & `BandNotes-unsigned.ipa`)**: Soạn/dán ghi chú, nhập file `.md` / `.txt` (từ **Tệp / Obsidian**), chọn chế độ hiển thị (**Markdown đẹp** / **Văn bản sạch** / **Giữ nguyên gốc**), tự động chuẩn hóa công thức (`\frac{1}{8}` → `1/8`, `F_1` → `F1`), **xem trước bố cục 212×520** ngay trên điện thoại, và cài đặt + đồng bộ **1 chiều (Điện thoại → Thiết bị đeo)** trực tiếp qua Bluetooth BLE.

### Tính năng nổi bật
* **Siêu nhẹ & tiết kiệm pin trên cổ tay**: Mọi bước làm sạch Markdown và chia đoạn ngắn đều xử lý sẵn trên iPhone; thiết bị đeo chỉ nạp đúng bài đang đọc nên khởi động tức thì và cuộn mượt.
* **Hỗ trợ đầy đủ tiếng Việt có dấu**: Bộ giải mã Base64 + UTF-8 thuần JavaScript tối ưu riêng cho Xiaomi Vela JS engine.
* **Đồng bộ sai khác (Delta Sync) & Auto-Sync**: Chỉ truyền những bài mới/đã sửa, gửi gói metadata siêu gọn khi chỉ đổi tiêu đề/thẻ/ghim, và tự xóa bài đã gỡ trên iPhone.
* **Cài `.rpk` trực tiếp từ iPhone**: Tích hợp sẵn gói `BandNotes.rpk` đã biên dịch & ký bằng `aiot-toolkit` (`META-INF/CERT`), cài lên thiết bị đeo trong vài giây qua BLE Mass Channel 2.

---

## Khả năng tương thích

* **Thiết bị đeo**: Hướng tới các dòng **Xiaomi Smart Band (Band 9 / 10 / 11...)** và **đồng hồ Xiaomi chạy Xiaomi Vela OS** hỗ trợ QuickApp (`.rpk`) & giao thức MiWear BLE (`FE95`).
  * *Trạng thái kiểm chứng*: Đã kiểm chứng kết nối & đồng bộ thực tế trên **Xiaomi Smart Band 10** và **Xiaomi Smart Band 11** (tự động dò 10 chế độ mã hóa sau Auth).
  * *Lưu ý firmware*: Một số firmware Quốc tế (Global stock) chặn cài QuickApp `.rpk` trực tiếp qua BLE; app có sẵn nút **Xuất file `BandNotes.rpk`** để cài qua công cụ ngoài (như AstroBox) nếu cần.
* **Điện thoại**:
  * **Android**: Android **8.0 trở lên** (cài trực tiếp file `.apk`).
  * **iPhone**: iOS **16.0 trở lên** (sideload file `.ipa`).

---

## Hướng dẫn cài đặt cho người mới (Từng bước)

### Bước 1: Cài ứng dụng `BandNotes` lên điện thoại
Vào mục **[Releases](../../releases/latest)** của repository này và tải bản phù hợp:
* **Trên Android**:
  1. Tải trực tiếp file **`BandNotes-android.apk`** và bấm cài đặt (cho phép cài ứng dụng từ nguồn không xác định nếu Android hỏi).
  2. Mở **BandNotes** và cấp quyền **Thiết bị ở gần (Bluetooth)** khi được hỏi.
* **Trên iPhone (iOS)**:
  1. Tải file **`BandNotes-unsigned.ipa`** và cài qua **SideStore / AltStore / Sideloadly / ESign / TrollStore** (file icon rời `1024×1024` nằm sẵn tại [`assets/BandNotes-AppIcon-1024.png`](assets/BandNotes-AppIcon-1024.png)).
  2. Mở **BandNotes** trên iPhone và cho phép quyền **Bluetooth**.

### Bước 2: Lấy mã `AuthKey` (32 ký tự hex hoặc Base64)
Chuyển sang tab **Thiết bị** ở thanh dưới cùng:
* **Trên Android**: Dán trực tiếp chuỗi `AuthKey` (lấy qua *Xiaomi Cloud Tokens Extractor*, *Mi Fitness Mod*, hoặc *Gadgetbridge*), hoặc bấm **"Nhập từ tệp log / JSON / MHWCahe.zip"** để app tự trích xuất.
* **Trên iPhone** *(không cần Root/Cloud)* — chọn **1 trong 3 cách**:
  * **Cách 1 (Nhanh nhất)**: Bấm **"Chọn thư mục Mi Fitness / MHWCahe"** → vào `Trên iPhone` → chọn `Mi Fitness` (hoặc `MHWCahe`) → bấm **Mở**.
  * **Cách 2 (Không bị iOS hạn chế quyền)**: Trong ứng dụng **Tệp (Files)**, sao chép thư mục **`MHWCahe`** từ `Trên iPhone → Mi Fitness` sang `Trên iPhone → BandNotes`, rồi quay lại app bấm **"Tự quét thư mục BandNotes"**.
  * **Cách 3**: Nén `MHWCahe` thành `.zip` (hoặc chọn `manifest.sqlite`) rồi bấm **"Nhập file MHWCahe.zip hoặc manifest.sqlite"**, hoặc dán thủ công chuỗi `AuthKey`.

### Bước 3: Kết nối BLE & cài `BandNotes` lên thiết bị đeo
1. **Quan trọng**: Vuốt tắt hẳn ứng dụng **Mi Fitness** khỏi trình đa nhiệm iPhone để Mi Fitness không tranh giành phiên Bluetooth.
2. Trong tab **Mi Band**, bấm **"Tìm Mi Band gần đây / đang kết nối"** → bấm **Kết nối** vào thiết bị đeo của bạn.
3. Chờ vài giây để app xác thực `miwear-auth` và hiện **`Hỗ trợ QuickApp (.rpk) qua BLE`**.
4. Bấm **"Cài / Cập nhật BandNotes.rpk tích hợp sẵn"** và đợi khoảng 10–15 giây để thiết bị giải nén & tự mở ứng dụng **BandNotes** trên cổ tay.

### Bước 4: Tạo / nhập văn bản và đồng bộ
1. Sang tab **Ghi chú**:
   * Bấm **`+`** để soạn hoặc dán văn bản trực tiếp.
   * Hoặc bấm biểu tượng **Nhập (góc trên bên trái)** để chọn file `.md` / `.txt` từ **Tệp (Files)** / kho **Obsidian**.
2. Gắn **Thẻ (`#Tag`)**, bật **Ghim (`★`)**, bật/tắt **Làm sạch ký tự Markdown**, và chuyển sang tab **Xem trước** để kiểm tra hiển thị.
3. Bấm **Lưu** (hoặc bấm nút **Đồng bộ Delta Sync ngay**) — văn bản sẽ xuất hiện ngay trên cổ tay của bạn!

---

## Khắc phục sự cố thường gặp

| Tình huống | Cách xử lý |
| :--- | :--- |
| **Báo *"Mi Fitness đang chạy nền chiếm phiên BLE"* hoặc timeout ở `SessionConfig` / `PrepareInstall`** | Vuốt tắt hẳn ứng dụng **Mi Fitness** trên iPhone, đợi ~5 giây rồi bấm **Kết nối** lại trong BandNotes. |
| **Không tìm thấy `AuthKey` khi chọn thư mục `Mi Fitness`** | Sao chép thư mục `MHWCahe` (và nếu cần thêm `com.xiaomi.miwear.deviceconfig`) vào `Trên iPhone → BandNotes`, sau đó bấm **"Tự quét thư mục BandNotes"**. |
| **Thiết bị đeo tắt màn hình khi đang chờ đồng bộ** | App sẽ tự gửi lệnh mở lại QuickApp trên đồng hồ; nếu vẫn chưa thấy, chỉ cần chạm mở app **BandNotes** trên cổ tay (thấy chấm xanh `● Đã kết nối`) rồi bấm đồng bộ lại. |

---

## Cấu trúc dự án

```text
.
├── assets/
│   ├── banner-vela.jpg              # Banner giới thiệu giao diện iPhone & Xiaomi Wearables
│   └── BandNotes-AppIcon-1024.png   # Icon 1024x1024 cho iPhone / ESign
├── band-quickapp/                   # QuickApp cho thiết bị đeo Xiaomi Vela OS
│   ├── package.json                 # Biên dịch & ký .rpk bằng aiot-toolkit
│   ├── src/
│   │   ├── manifest.json            # Cấu hình gói com.band11.notes
│   │   ├── common/                  # Base64/UTF-8, noteStore, interconnectBridge, logo
│   │   └── pages/                   # home, reader, sync
│   └── tests/                       # Node unit tests cho QuickApp
├── android-app/                     # Ứng dụng Android (Kotlin + Jetpack Compose + MiWear BLE)
│   ├── app/src/main/java/           # Models, Protocol (BLE/Crypto/Protobuf), Services, Compose UI
│   └── app/src/test/java/           # JUnit tests (Crypto, Protobuf, AuthKey, Markdown, Delta Sync)
├── ios-app/                         # Ứng dụng iOS (SwiftUI + MiWear BLE Stack)
│   ├── project.yml                  # Đặc tả XcodeGen
│   ├── BandNotes/                   # App, Models, Services (BLE/Crypto/Sync), Views
│   └── Tests/                       # XCTest (Crypto, Protobuf, AuthKey, Markdown, Delta Sync)
├── docs/
│   └── MIBAND_GUIDE.md              # Cẩm nang kỹ thuật giao thức MiWear / Vela-v5
└── .github/workflows/build.yml      # CI tự động build .rpk + test + đóng gói .apk & .ipa
```

---

## Giấy phép

Phát hành theo giấy phép **MIT** — xem chi tiết tại [`LICENSE`](LICENSE).
