<p align="center">
  <img src="assets/banner-vela.jpg" width="100%" alt="BandNotes — iPhone & Xiaomi Wearables (Vela OS) Showcase" />
</p>

<h1 align="center">BandNotes</h1>

<p align="center">
  <strong>Ứng dụng đọc &amp; đồng bộ ghi chú Markdown / văn bản thuần siêu nhẹ cho các dòng Xiaomi Smart Band &amp; đồng hồ Xiaomi Vela OS</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-16.0%2B-0EA5E9?style=flat-square&logo=apple" alt="iOS 16+" />
  <img src="https://img.shields.io/badge/Xiaomi_Vela-Band_%26_Watch-38BDF8?style=flat-square" alt="Xiaomi Vela OS" />
  <img src="https://img.shields.io/badge/Sync-BLE_Direct_(Offline)-22C55E?style=flat-square" alt="Direct BLE Sync" />
  <img src="https://img.shields.io/badge/License-MIT-F5C451?style=flat-square" alt="MIT License" />
</p>

---

## Giới thiệu

**BandNotes** mang trải nghiệm lưu trữ và đọc văn bản ngắn gọn lên cổ tay cho hệ sinh thái thiết bị đeo chạy **Xiaomi Vela OS**, gồm 2 thành phần đồng bộ trực tiếp với nhau:

* **App trên thiết bị đeo (`BandNotes.rpk`)**: Trình đọc văn bản siêu nhẹ tối ưu cho màn hình AMOLED nền đen `#000000`, hỗ trợ lọc nhanh **Tất cả / ★ Ghim / Thẻ (`#Tag`)**, đổi cỡ chữ **S / M / L**, và giữ sáng màn hình an toàn khi đọc.
* **App trên iPhone (`BandNotes.ipa`)**: Soạn/dán ghi chú, nhập file `.md` / `.txt` (từ **Tệp / Obsidian**), tự động **làm sạch ký tự Markdown** thành văn bản thuần dễ đọc (hoặc giữ văn bản gốc), **xem trước bố cục đọc trên cổ tay** ngay trên iPhone, và cài đặt + đồng bộ **1 chiều (iPhone → Thiết bị đeo)** trực tiếp qua Bluetooth BLE — **không cần Root, không cần máy tính hay tài khoản Cloud**.

### Tính năng nổi bật
* **Siêu nhẹ & tiết kiệm pin trên cổ tay**: Mọi bước làm sạch Markdown và chia đoạn ngắn đều xử lý sẵn trên iPhone; thiết bị đeo chỉ nạp đúng bài đang đọc nên khởi động tức thì và cuộn mượt.
* **Hỗ trợ đầy đủ tiếng Việt có dấu**: Bộ giải mã Base64 + UTF-8 thuần JavaScript tối ưu riêng cho Xiaomi Vela JS engine.
* **Đồng bộ sai khác (Delta Sync) & Auto-Sync**: Chỉ truyền những bài mới/đã sửa, gửi gói metadata siêu gọn khi chỉ đổi tiêu đề/thẻ/ghim, và tự xóa bài đã gỡ trên iPhone.
* **Cài `.rpk` trực tiếp từ iPhone**: Tích hợp sẵn gói `BandNotes.rpk` đã biên dịch & ký bằng `aiot-toolkit` (`META-INF/CERT`), cài lên thiết bị đeo trong vài giây qua BLE Mass Channel 2.

---

## Khả năng tương thích

* **Thiết bị đeo**: Hướng tới các dòng **Xiaomi Smart Band (Band 9 / 10 / 11...)** và **đồng hồ Xiaomi chạy Xiaomi Vela OS** hỗ trợ QuickApp (`.rpk`) & giao thức MiWear BLE (`FE95`).
  * *Trạng thái kiểm chứng*: Đã kiểm chứng hoạt động ổn định trên dòng Xiaomi Smart Band thế hệ mới (firmware mở dịch vụ `THIRDPARTY_APP` qua BLE), và sẽ tiếp tục tinh chỉnh giao diện cho thêm nhiều kích thước màn hình Band / Watch khác nhau.
  * *Lưu ý firmware*: Một số firmware Quốc tế (Global stock) chặn cài QuickApp `.rpk` trực tiếp qua BLE; app có sẵn nút **Xuất file `BandNotes.rpk`** để cài qua công cụ ngoài (như AstroBox) nếu cần.
* **Điện thoại**: iPhone chạy **iOS 16.0 trở lên**, đã ghép đôi sẵn thiết bị đeo trong ứng dụng **Mi Fitness**.

---

## Hướng dẫn cài đặt cho người mới (Từng bước)

### Bước 1: Cài ứng dụng `BandNotes` lên iPhone
1. Vào mục **[Releases](../../releases/latest)** của repository này và tải trực tiếp file **`BandNotes-unsigned.ipa`** (không cần giải nén ZIP từ tab Actions).
2. Cài file `.ipa` lên iPhone bằng một trong các công cụ sideload phổ biến:
   * **SideStore / AltStore**
   * **Sideloadly** (từ máy tính Windows/macOS)
   * **ESign / Scarlet / TrollStore** (nếu bạn tự ký bằng chứng chỉ riêng — file icon rời `1024×1024` nằm sẵn tại [`assets/BandNotes-AppIcon-1024.png`](assets/BandNotes-AppIcon-1024.png)).
3. Mở **BandNotes** trên iPhone và cho phép quyền **Bluetooth** khi được hỏi.

### Bước 2: Lấy mã `AuthKey` từ Mi Fitness (Không cần Root/Cloud)
Chuyển sang tab **Mi Band** ở thanh dưới cùng và chọn **1 trong 3 cách** dưới đây:
* **Cách 1 (Nhanh nhất)**: Bấm **"Chọn thư mục Mi Fitness / MHWCahe"** → vào `Trên iPhone` → chọn thư mục `Mi Fitness` (hoặc bấm vào sâu chọn `MHWCahe`) → bấm **Mở**.
* **Cách 2 (Không bao giờ bị iOS hạn chế quyền)**:
  1. Mở ứng dụng **Tệp (Files)** của iPhone → vào `Trên iPhone → Mi Fitness`.
  2. Nhấn giữ thư mục **`MHWCahe`** → chọn **Sao chép**, sau đó dán vào `Trên iPhone → BandNotes`.
  3. Quay lại app BandNotes → bấm **"Tự quét thư mục BandNotes"**.
* **Cách 3**: Nén `MHWCahe` thành `.zip` (hoặc chọn thẳng `manifest.sqlite`) rồi bấm **"Nhập file MHWCahe.zip hoặc manifest.sqlite"**, hoặc dán thủ công chuỗi `AuthKey` 32 ký tự hex.

Khi trích xuất thành công, ô `AuthKey` sẽ tự động điền và hiện tên thiết bị Xiaomi của bạn.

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
├── ios-app/                         # Ứng dụng iOS (SwiftUI + MiWear BLE Stack)
│   ├── project.yml                  # Đặc tả XcodeGen
│   ├── BandNotes/                   # App, Models, Services (BLE/Crypto/Sync), Views
│   └── Tests/                       # XCTest (Crypto, Protobuf, AuthKey, Markdown, Delta Sync)
├── docs/
│   └── MIBAND_GUIDE.md              # Cẩm nang kỹ thuật giao thức MiWear / Vela-v5
└── .github/workflows/build.yml      # CI tự động build .rpk + test + đóng gói .ipa
```

---

## Giấy phép

Phát hành theo giấy phép **MIT** — xem chi tiết tại [`LICENSE`](LICENSE).
