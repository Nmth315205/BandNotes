# Cẩm Nang Kỹ Thuật Mi Band (Xiaomi Vela-v5 / MiWear Protocol)

> **Tài liệu tổng hợp tinh hoa kỹ thuật** được rút ra và kiểm chứng thực tế trên **Xiaomi Smart Band 11** (`M2616B1`, FW `4.200.086`, Xiaomi Vela OS, màn hình `212×520` AMOLED) từ dự án **MiBand PhotoView**.
> Tài liệu được thiết kế độc lập ngôn ngữ (kèm cấu trúc byte, công thức mật mã, schema Protobuf, test vector và các "cạm bẫy" thực chiến) để bạn có thể tái sử dụng nhanh cho mọi dự án Mi Band sau này (iOS/Swift, Android/Kotlin, Python, Rust, Node.js...).

---

## Mục Lục

1. [Kiến trúc tổng thể hệ sinh thái Mi Band (Vela-v5)](#1-kiến-trúc-tổng-thể-hệ-sinh-thái-mi-band-vela-v5)
2. [Trích xuất `AuthKey` (`encryptKey`) từ Mi Fitness (Không cần Root/Cloud)](#2-trích-xuất-authkey-encryptkey-từ-mi-fitness-không-cần-rootcloud)
3. [Kết nối BLE GATT (`FE95`) & Quy tắc mở phiên L1](#3-kết-nối-ble-gatt-fe95--quy-tắc-mở-phiên-l1)
4. [Giao thức đóng khung L1 / L2 & SessionConfig](#4-giao-thức-đóng-khung-l1--l2--sessionconfig)
5. [Thuật toán mật mã & Bắt tay xác thực `miwear-auth`](#5-thuật-toán-mật-mã--bắt-tay-xác-thực-miwear-auth)
6. [Từ điển Protobuf `WearPacket` (Zero-Dependency Schema)](#6-từ-điển-protobuf-wearpacket-zero-dependency-schema)
7. [Thuật toán cài đặt ứng dụng `.rpk` (Vela QuickApp) qua BLE](#7-thuật-toán-cài-đặt-ứng-dụng-rpk-vela-quickapp-qua-ble)
8. [Giao tiếp hai chiều Phone ↔ QuickApp (`@system.interconnect`)](#8-giao-tiếp-hai-chiều-phone--quickapp-systeminterconnect)
9. [Phát triển, Biên dịch, Ký & Đóng gói Vela QuickApp (`.rpk`)](#9-phát-triển-biên-dịch-ký--đóng-gói-vela-quickapp-rpk)
10. [Cẩm nang các bẫy thực chiến (Battle-Tested Pitfalls)](#10-cẩm-nang-các-bẫy-thực-chiến-battle-tested-pitfalls)
11. [CI/CD & Checklist tái sử dụng cho dự án mới](#11-cicd--checklist-tái-sử-dụng-cho-dự-án-mới)

---

## 1. Kiến trúc tổng thể hệ sinh thái Mi Band (Vela-v5)

Giao tiếp trực tiếp giữa Điện thoại (Phone) và Mi Band chạy Xiaomi Vela OS (Band 9 / 10 / 11...) gồm **4 tầng chồng lên nhau**:

```text
┌─────────────────────────────────────────────────────────────────────────┐
│ Tầng 4: Ứng dụng (Protobuf WearPacket / Mass File Block / Interconnect) │
│   • Type 1  (Account):     miwear-auth Step 1 / 2 / 3                   │
│   • Type 2  (System):      GetDeviceInfo (kiểm tra kênh & FW)           │
│   • Type 20 (ThirdParty):  Quản lý .rpk & nhắn tin @system.interconnect │
│   • Type 22 (DataUpload):  Thương lượng truyền tệp lớn qua Mass Ch 2    │
├─────────────────────────────────────────────────────────────────────────┤
│ Tầng 3: Bảo mật phiên (Post-Auth Cipher)                                │
│   • HKDF-SHA256("miwear-auth") sinh decKey, encKey, decNonce, encNonce  │
│   • Tự dò chế độ: VelaV5-CTR(IV=key) → CCM(ctr=0) → CCM(ctr=1) → Plain  │
├─────────────────────────────────────────────────────────────────────────┤
│ Tầng 2: Khung truyền tải L1 + L2 (MiWearFrameCodec)                     │
│   • L1 Header (8B): 0xA5A5 | type | seq | bodyLen(LE) | crc16_arc(LE)   │
│   • L2 Body (type=3): channel (1=Pb, 2=Mass) | opcode (1=Plain, 2=Enc)  │
│   • Mọi gói SessionConfig & Data đều phải trả L1 ACK(seq)               │
├─────────────────────────────────────────────────────────────────────────┤
│ Tầng 1: BLE GATT (Service 0xFE95)                                       │
│   • BLE V2 (Band 9/10/11): Notify 005E + Write/Notify 005F              │
│   • BLE V1 (đời cũ):       Notify 0051 + Write 0052                     │
│   • Cắt mảnh theo BLE GATT MTU (≥ 20 bytes)                             │
└─────────────────────────────────────────────────────────────────────────┘
```

### Lưu ý quan trọng: Bản Nội địa (CN) vs Bản Quốc tế (Global stock)
* **Bản Nội địa (CN)**: Mở đầy đủ dịch vụ `THIRDPARTY_APP` (`type = 20`), hỗ trợ cài `.rpk` và mở kênh `@system.interconnect` trực tiếp qua BLE.
* **Bản Quốc tế (Global stock)**: Một số firmware Global tắt dịch vụ `THIRDPARTY_APP` ở tầng firmware (không phản hồi `type = 20`, dù `GetDeviceInfo` `type = 2` vẫn phản hồi bình thường).
* **Quy tắc phát hiện chuẩn**: Luôn gọi `GetDeviceInfo (type=2, sub=2)` **trước** để chứng minh kênh mã hóa sau Auth đã thông; **chỉ khi** `GetDeviceInfo` thành công mà `GetAppList (type=20, sub=0)` im lặng thì mới kết luận firmware chặn `THIRDPARTY_APP`.

---

## 2. Trích xuất `AuthKey` (`encryptKey`) từ Mi Fitness (Không cần Root/Cloud)

Để xác thực `miwear-auth` với Band đã ghép đôi sẵn, bạn cần **`AuthKey` dài đúng 16 byte (32 ký tự hex)**. Trên iOS, ứng dụng **Mi Fitness** công khai thư mục dữ liệu trong ứng dụng **Tệp (Files)** (`Trên iPhone → Mi Fitness`).

### 2.1. Cấu trúc thư mục Mi Fitness & Chiến lược quét 2 pha
Các thư mục đặc trưng bên trong `Mi Fitness`:
* `MHWCahe/<UserID>/VirtualDevice_registerList/manifest.sqlite` *(ưu tiên hàng đầu — chứa `encryptKey`, `mac`, `model`, `name`, `did`)*
* `com.xiaomi.miwear.deviceconfig` *(ưu tiên pha 1)*
* `DataBase` và `MIWDataLog` *(pha 2 — chỉ quét dự phòng nếu pha 1 không thấy key, giúp giảm thời gian quét xuống < 200ms)*

### 2.2. Thuật toán đọc SQLite an toàn trong Security-Scoped Container
1. Khi đọc file `.sqlite` trong thư mục của ứng dụng khác trên iOS, khóa WAL/SHM có thể khiến `sqlite3_open_v2` lỗi hoặc thiếu bản ghi chưa commit.
2. **Giải pháp**: Copy cả 3 file `manifest.sqlite`, `manifest.sqlite-wal`, `manifest.sqlite-shm` (nếu tồn tại) sang `temporaryDirectory`, sau đó mở bản copy bằng `SQLITE_OPEN_READONLY` và xóa sau khi đọc xong.
3. Duyệt toàn bộ bảng (`SELECT name FROM sqlite_master WHERE type='table'`), truy vấn `SELECT * FROM "<table>" LIMIT 500`, xử lý từng cột `SQLITE_TEXT` và `SQLITE_BLOB`.
   * *Mẹo suy đoán vùng (Region)*: Chú ý cột `key` chứa chuỗi như `registerList_cn` → `.china`; `_de`, `_sg`, `_us`, `global` → `.global`.

### 2.3. Chuỗi giải mã BLOB đa tầng (YYKVStorage → Plist → NSKeyedArchiver → JSON → Regex)
Dữ liệu trong `manifest.sqlite` thường được gói bởi `YYKVStorage` dưới dạng Binary Plist (`bplist00`) hoặc `NSKeyedArchiver`:

1. **Thử PropertyList trực tiếp** (`bplist00` hoặc XML plist).
2. **Quét `bplist00` nhúng bên trong BLOB** (tìm chuỗi byte `"bplist00"`, tối đa 12 vị trí/blob) rồi giải mã đệ quy.
3. **Giải nén cấu trúc `NSKeyedArchiver`**: Nếu dict chứa mảng `"$objects"`, duyệt từng phần tử và phân giải các tham chiếu `CF$UID` (hoặc `CFKeyedArchiverUID` dạng `value = <index>`) thành object thật.
4. **Thử JSON**: Parse `JSONSerialization` nếu là JSON.
5. **Trích xuất theo danh sách khóa tương đương**:
   * **AuthKey (32 hex chars / 16B `Data`)**: `encryptKey`, `encrypt_key`, `authKey`, `auth_key`, `token`, `bleKey`, `bindKey`
   * **MAC**: `mac`, `macAddress`, `btMac`, `bleMac`, `address`
   * **Model**: `model`, `deviceModel`, `productModel` (Band 11 thường có dạng `miwear.watch.*`, `m25*`, `m26*`, `n66*`)
   * **Tên / DID / FW**: `name`/`deviceName`/`alias`, `did`/`deviceId`, `firmwareVersion`/`fwVersion`
6. **Fallback Regex trên file text/log** (chỉ đọc tối đa 512 KB cuối file để tránh OOM):
   * Key: `(?i)(?:encryptKey|encrypt_key|authKey|auth_key|bindKey|token)["'\s:=]+([0-9a-f]{32})`
   * Tìm MAC (`([0-9A-Fa-f]{2}(?::[0-9A-Fa-f]{2}){5})`) và model (`(miwear\.watch\.[a-zA-Z0-9._-]+|hmpace\.[a-zA-Z0-9._-]+)`) trong cửa sổ ±250 ký tự xung quanh key tìm được.
7. **Hỗ trợ nhập tệp `.zip`**: Người dùng có thể nén `MHWCahe` thành `.zip` rồi chọn 1 file duy nhất; giải nén raw DEFLATE (`COMPRESSION_ZLIB`) các entry `.sqlite`/`.plist`/`.json`/`.log` (ưu tiên đường dẫn chứa `mhwcahe`/`virtualdevice`).

---

## 3. Kết nối BLE GATT (`FE95`) & Quy tắc mở phiên L1

### 3.1. Tìm thiết bị đang kết nối sẵn với Mi Fitness
Khi Mi Band đang nối sẵn với hệ điều hành (iOS/Mi Fitness), nó **ngừng phát quảng cáo BLE (Advertising)** nên `scanForPeripherals` thuần túy sẽ không thấy!
* **Bắt buộc kết hợp 2 bước**:
  1. Gọi ngay `centralManager.retrieveConnectedPeripherals(withServices: [CBUUID(string: "FE95")])` để lấy ngay Band đã kết nối hệ thống.
  2. Song song chạy `scanForPeripherals(withServices: [FE95])` trong ~8 giây để tìm các Band đang quảng cáo.
* *Lưu ý*: Nếu Mi Fitness đang giữ phiên L1 độc quyền, Band sẽ không trả `SessionConfig` cho app mới → cần hướng dẫn người dùng vuốt tắt hẳn app Mi Fitness rồi kết nối lại.

### 3.2. Dịch vụ & Đặc tính (GATT UUIDs)

| Vai trò | BLE V2 (Band 9 / 10 / 11 - Ưu tiên) | BLE V1 (Fallback đời cũ) | Ghi chú |
| :--- | :--- | :--- | :--- |
| **Service UUID** | `FE95` | `FE95` | Xiaomi MiWear Service |
| **Notify (Watch → Phone)** | `005E` (hoặc `0000005E-...`) | `0051` | Luôn bật Notify |
| **Write (Phone → Watch)** | `005F` (hoặc `0000005F-...`) | `0052` | **Trên Band 11, `005F` cũng có thuộc tính Notify!** |

### 3.3. Quy tắc "Cổng bắt tay" (`MiWearHandshakeGate`) — RẤT QUAN TRỌNG
Hai bài học xương máu từ trace thực tế trên Band 11:
1. **Subscribe ĐỦ tất cả đặc tính có Notify/Indicate (`005E` VÀ `005F`)**:
   * Trên Band 11, cả `005E` và `005F` đều hỗ trợ Notify. Band xác nhận `005E` trước, `005F` chậm hơn ~360ms.
   * **Không được gửi bất kỳ byte nào** cho đến khi callback `didUpdateNotificationStateFor` xác nhận `isNotifying == true` cho **mọi** đặc tính đã đăng ký (cộng thêm trễ an toàn ~150ms). Nếu gửi sớm khi CCCD của `005F` chưa xong, gói `SessionConfig` phản hồi có thể bị rớt!
2. **Tách `MiWearFrameCodec` theo từng Characteristic UUID**:
   * Lưu `rxCodecs: [UUID -> MiWearFrameCodec]` riêng cho mỗi characteristic nhận Notify để các gói từ `005E` và `005F` không trộn lẫn buffer.
3. **Cách ghi BLE tối ưu**:
   * Ưu tiên `writeWithoutResponse` nếu characteristic hỗ trợ, ngược lại dùng `writeWithResponse`.
   * Lấy `mtu = max(20, peripheral.maximumWriteValueLength(for: writeType))` và cắt mọi L1 frame thành từng lát kích thước `<= mtu`.

---

## 4. Giao thức đóng khung L1 / L2 & SessionConfig

### 4.1. Cấu trúc khung L1 (8-byte Header)

```text
Offset  Size   Field        Endianness   Mô tả
──────  ─────  ───────────  ──────────   ────────────────────────────────────────
0       2 B    magic        —            Cố định: 0xA5, 0xA5
2       1 B    type         —            1 = ACK | 2 = SessionConfig | 3 = Data
3       1 B    sequence     —            Số thứ tự frame (u8, quay vòng mod 256)
4       2 B    bodyLen      Little-End.  Độ dài phần body (bytes, tối đa 32768)
6       2 B    crc16_arc    Little-End.  CRC-16/ARC tính trên toàn bộ `body`
8       N B    body         —            Nội dung L2 (trống nếu type == 1 ACK)
```

* **ACK Frame (`type = 1`)**: Luôn dài đúng **8 bytes** (`bodyLen = 0`, `crc16_arc = 0x0000`), `sequence` **lặp lại đúng `sequence` của frame vừa nhận**.
  * *Quy tắc vàng*: Phải gửi ngay L1 ACK mỗi khi nhận được `SessionConfig (type=2)` hoặc `Data (type=3)` từ Band!
* **Data Sequence (`txSequence`)**: Bắt đầu từ **`0`** cho Data frame đầu tiên trong phiên, tăng `+1` (wrapping `UInt8`) sau mỗi lần mã hóa một Data frame.

### 4.2. Cấu trúc phần Body L2 (khi `type == 3` Data)

```text
Offset  Size   Field       Giá trị
──────  ─────  ──────────  ─────────────────────────────────────────────────
0       1 B    channel     0 = Control | 1 = Protobuf (Pb) | 2 = Mass Data
1       1 B    opcode      0 = None    | 1 = Plain         | 2 = Encrypted
2       M B    payload     Dữ liệu Protobuf (hoặc ciphertext) / Mass Fragment
```

### 4.3. Gói `SessionConfig` (Step 0 — Mở kênh L1)
Band 11 dùng gói `SessionConfig` dài **30 bytes** (8B L1 header + 22B body TLV, `type = 2`, `seq = 0`):

```hex
# Phone -> Band (Request: byte đầu body = 0x01):
body (22B) =
  01                        # Direction: 0x01 = Request (0x02 = Response từ Band)
  01 03 00  03 02 12        # T=0x01, L=3 (LE): Version / Capabilities = 03 02 12
  02 02 00  00 80           # T=0x02, L=2 (LE): Max packet size = 0x8000 = 32768 B
  03 02 00  03 00           # T=0x03, L=2 (LE): Window size = 3
  04 02 00  70 17           # T=0x04, L=2 (LE): Timeout = 0x1770 = 6000 ms

# Vector thực tế thu từ Xiaomi Smart Band 11 (C215) trên BLE 005E (30B):
a5a5 02 00 1600 4d6a 02 010300030212 0202000080 0302000300 0402007017
```

**Trình tự Step 0 chuẩn**:
1. Sau khi bật Notify xong, chờ tối đa `500ms` xem Band có chủ động đẩy `SessionConfig` (`0x02...`) không.
2. Nếu chưa nhận được, gửi `SessionConfig Request` (`0x01...`) tối đa **3 lần**, mỗi lần chờ tối đa **2 giây**.
3. Khi nhận `SessionConfig` từ Band → lập tức gửi `ACK(seq)` và đánh dấu `sessionConfigReceived = true`.
4. Đợi thêm ~`200ms` rồi mới được gửi Auth Step 1. **Nếu không nhận được `SessionConfig` từ Band, tuyệt đối dừng lại** (vì Band sẽ im lặng bỏ qua mọi Data frame gửi lên).

### 4.4. Thuật toán Reassembly & Phục hồi lỗi CRC (RX Stream)
```text
Khi nhận thêm bytes từ BLE Notify:
  1. Nối vào rxBuffer (mảng byte [UInt8]).
  2. Lặp khi rxBuffer.count >= 8:
     a. Tìm magic [0xA5, 0xA5]. Nếu không thấy: giữ lại byte cuối nếu là 0xA5, xóa phần còn lại, dừng.
     b. Bỏ các byte rác trước vị trí magic. Nếu còn < 8 bytes, dừng chờ mảnh sau.
     c. Đọc type, seq, bodyLen (u16 LE), expectedCRC (u16 LE).
     d. Nếu type không thuộc {1, 2, 3} hoặc bodyLen > 32768: bỏ 2 byte magic và tiếp tục tìm.
     e. Nếu rxBuffer.count < 8 + bodyLen: dừng chờ mảnh sau.
     f. Cắt body[8 ..< 8+bodyLen]. Nếu bodyLen > 0 và CRC16_ARC(body) != expectedCRC:
        bỏ 2 byte magic và tiếp tục tìm (tự phục hồi khi gói bị nhiễu!).
     g. Xóa 8 + bodyLen byte khỏi rxBuffer và xuất MiWearFrame hợp lệ.
```

---

## 5. Thuật toán mật mã & Bắt tay xác thực `miwear-auth`

### 5.1. Các thuật toán mật mã nguyên thủy & Test Vectors

| Thuật toán | Tham số chuẩn | Test Vector (`"123456789"`) |
| :--- | :--- | :--- |
| **CRC-16/ARC** | Polynomial `0xA001` (reflected), Init `0x0000`, XorOut `0x0000` | `0xBB3D` |
| **CRC-32 (IEEE)** | Polynomial `0xEDB88320` (reflected), Init `0xFFFFFFFF`, XorOut `0xFFFFFFFF` | `0xCBF43926` |
| **MD5** | Chuẩn 16-byte raw digest (dùng cho `DataUpload` & Mass Block) | — |
| **HMAC-SHA256** | Chuẩn RFC 2104 (32 bytes) | — |
| **HKDF-SHA256** | `salt = phoneNonce(16B) \|\| watchNonce(16B)`, `IKM = authKey(16B)`, `info = "miwear-auth"`, `L = 64` | Xem công thức dưới |
| **AES-128-CCM** | RFC 3610, Key 16B, Nonce **12B** (`L = 3`), Tag **4B** (`M' = 1`), AAD rỗng | Xem công thức dưới |
| **AES-128-CTR** | Key 16B, IV 16B, Big-Endian counter (`kCCModeOptionCTR_BE`), NoPadding | — |

#### Công thức dẫn xuất khóa phiên (Session Key Derivation)
```text
Input:
  authKey    : 16 bytes (từ Mi Fitness)
  phoneNonce : 16 bytes ngẫu nhiên (CSPRNG)
  watchNonce : 16 bytes (nhận từ Band ở Step 2)

Bước 1 (HKDF-Extract):
  salt = phoneNonce || watchNonce                   // 32 bytes
  PRK  = HMAC-SHA256(key = salt, msg = authKey)     // 32 bytes

Bước 2 (HKDF-Expand, info = ASCII("miwear-auth"), L = 64 bytes):
  T1   = HMAC-SHA256(key = PRK, msg = info || 0x01)
  T2   = HMAC-SHA256(key = PRK, msg = T1 || info || 0x02)
  OKM  = T1 || T2                                   // 64 bytes

Bước 3 (Tách khóa — theo góc nhìn của Phone):
  decKey   = OKM[0..15]    // 16B: giải mã Watch -> Phone (Watch dùng làm encKey)
  encKey   = OKM[16..31]   // 16B: mã hóa Phone -> Watch (Watch dùng làm decKey)
  decNonce = OKM[32..35]   // 4B:  nonce prefix Watch -> Phone
  encNonce = OKM[36..39]   // 4B:  nonce prefix Phone -> Watch
```

#### Cấu trúc 12-byte Nonce cho AES-128-CCM
```text
nonce12 = noncePrefix4 (4B) || 0x00 0x00 0x00 0x00 (4B) || counter (u32 Little-Endian, 4B)
```
* Cấu trúc block `B_0` của CBC-MAC (RFC 3610, `aad = empty`, `tagLen = 4`, `l = 3`):
  * `B_0[0] = (0 << 6) | (((4 - 2) / 2) << 3) | (3 - 1) = 0x0A`
  * `B_0[1..12] = nonce12`
  * `B_0[13..15] = plaintext.length` (3 byte Big-Endian)
* Counter block `A_i`:
  * `A_i[0] = l - 1 = 0x02`, `A_i[1..12] = nonce12`, `A_i[13..15] = i` (Big-Endian)
  * `A_0` dùng để XOR mã hóa tag (`encTag = tag[0..3] ^ AES_ECB(A_0)`).
  * `A_1, A_2, ...` dùng để XOR mã hóa plaintext; output = `ciphertext || encTag` (dài hơn plaintext đúng 4 bytes).
  * Khi giải mã: bắt buộc so sánh tag theo **constant-time**!

### 5.2. Sơ đồ tuần tự bắt tay `miwear-auth` & Dò chế độ mã hóa

```mermaid
sequenceDiagram
    participant P as Phone (BLE Central)
    participant B as Mi Band 11 (FE95)

    Note over P,B: Step 0: GATT Subscribe & L1 Session Open
    P->>B: Subscribe Notify 005E & 005F (chờ cả 2 isNotifying=true)
    P->>B: L1 SessionConfig Req (type=2, seq=0, 0x01 + TLV 21B)
    B-->>P: L1 SessionConfig Resp (type=2, seq=0, 0x02 + TLV 21B)
    P->>B: L1 ACK (type=1, seq=0)

    Note over P,B: Step 1 & 2: Nonce Exchange & Mutual Key Derivation (op=1 Plain)
    P->>B: Ch1 Plain: Command(type=1, sub=26) { auth(3).phoneNonce(30) }
    B-->>P: L1 ACK + Ch1 Plain: Command(type=1, sub=26) { auth(3).watchNonce(31) { watchNonce, watchHMAC } }
    P->>B: L1 ACK
    Note over P: HKDF-SHA256("miwear-auth") -> decKey, encKey, decNonce, encNonce<br/>Verify watchHMAC == HMAC(decKey, watchNonce || phoneNonce)

    Note over P,B: Step 3: Phone Proof & AuthDeviceInfo (op=1 Plain, inner CCM)
    Note over P: encryptedNonces = HMAC(encKey, phoneNonce || watchNonce)<br/>encryptedDeviceInfo = AES-CCM(AuthDeviceInfo[iOS=1, float apiLevel], encKey, encNonce||0*8)
    P->>B: Ch1 Plain: Command(type=1, sub=27) { auth(3).step3(32) { encryptedNonces, encryptedDeviceInfo } }
    B-->>P: L1 ACK + Ch1 Plain: Command(type=1, sub=27) { auth(3).result(33) { status(1) } }
    P->>B: L1 ACK

    Note over P,B: Post-Auth Probe: Lock Cipher Mode & Check Firmware
    P->>B: Ch1 Enc(probe): Command(type=2, sub=2) GetDeviceInfo
    B-->>P: L1 ACK + Ch1 Enc: DeviceInfo (Model, FW, Serial)
    P->>B: L1 ACK
    P->>B: Ch1 Enc: Command(type=20, sub=0) GetAppList
    B-->>P: L1 ACK + Ch1 Enc: Installed RpkApp[] (kèm 20B fingerprint)
```

### 5.3. Hai bẫy chí mạng ở Auth Step 3 (`AuthDeviceInfo`)
Payload `AuthDeviceInfo` (được mã hóa AES-128-CCM với `counter = 0`) có cấu trúc:
```protobuf
message AuthDeviceInfo {
  uint32 device_type = 1; // BẮT BUỘC = 1 (iOS)!
  float  api_level   = 2; // BẮT BUỘC wireType=5 (IEEE 754 float 32-bit LE), VD: 18.0!
  string phone_model = 3; // VD: "iPhone"
  uint32 unknown4    = 4; // 224
  string region      = 5; // "CN" hoặc "GL"
}
```
1. **Bẫy `device_type`**: Nếu gửi `0` (Android), firmware Vela-v5 sẽ **chủ động ngắt/đóng kênh BLE V2 ngay sau Step 3** để chuyển sang chờ Classic Bluetooth SPP! Phải gửi `1` (iOS) để Band giữ mở hoàn toàn kênh BLE V2 `005E/005F`.
2. **Bẫy `api_level`**: Trường 2 là `float` (wireType `5`, 4 bytes IEEE 754 LE) — nếu encode nhầm thành `varint` (wireType `0`), Band sẽ parse lỗi và từ chối phiên!

### 5.4. Tự động dò chế độ mã hóa sau Auth (`MiWearPostAuthCipherMode`)
Các đời firmware Xiaomi MiWear / Vela-v5 khác nhau dùng cách mã hóa khác nhau cho các gói `op = 2 (Encrypted)` sau Step 3. Gửi `GetDeviceInfo (type=2, sub=2)` để dò tuần tự cho đến khi nhận được phản hồi `type = 2`:

| Thứ tự | Chế độ | OpCode | Cách mã hóa TX / Giải mã RX | Ghi chú thực tế |
| :--- | :--- | :--- | :--- | :--- |
| **1** | `VelaV5-CTR(IV=key)` | `2` | `AES-128-CTR(data, key=encKey, iv=encKey)` (TX)<br>`AES-128-CTR(data, key=decKey, iv=decKey)` (RX) | **Chế độ chuẩn trên Band 9/10/11!** **KHÔNG** chèn 4 byte counter vào đầu ciphertext (`len(ct) == len(pt)`). |
| **2** | `MiWear-CCM(ctr=0)` | `2` | `AES-128-CCM(data, key, nonce4\|\|0*4\|\|ctrLE, tag=4B)` từ `ctr = 0` | `len(ct) == len(pt) + 4` |
| **3** | `MiWear-CCM(ctr=1)` | `2` | Như trên nhưng bắt đầu từ `ctr = 1` (vì Step 3 đã dùng `ctr = 0`) | `len(ct) == len(pt) + 4` |
| **4** | `Plain(op=1)` | `1` | Không mã hóa | Fallback chẩn đoán xem kênh L1 có còn sống không |

* **Mẹo giải mã chiều RX**: Khi nhận frame `op = 2`, thử giải mã bằng `activeCipherMode` trước, sau đó thử các mode mã hóa còn lại; với Channel 1 (Protobuf), xác nhận ứng viên hợp lệ khi parse được `WearPacket` với `1 <= packet.type <= 100`.

---

## 6. Từ điển Protobuf `WearPacket` (Zero-Dependency Schema)

Mọi lệnh trên Channel 1 đều là một Protobuf message `Command` (không cần thư viện protobuf nặng, chỉ cần writer/reader ~140 dòng hỗ trợ wireType `0` varint, `1` fixed64, `2` bytes, `5` fixed32):

```protobuf
message Command {
  uint32 type    = 1; // 1=Account, 2=System, 20=ThirdPartyApp, 22=DataUpload
  uint32 subtype = 2;

  // Payload theo từng CommandType:
  AccountAuth    auth       = 3;  // type = 1 (chuẩn MiWear / Band 11)
  SystemPayload  system     = 4;  // type = 2
  AccountVelaAlt auth_alt   = 7;  // type = 1 (biến thể dự phòng VelaV5)
  RpkMessage     rpk        = 22; // type = 20 (0x14)
  DataUploadMsg  dataUpload = 24; // type = 22 (0x16)
  uint32         status     = 100; // Mã trạng thái tùy chọn ở một số phản hồi
}
```

### 6.1. Account Auth (`type = 1`)
| Subtype | Hướng | Đường dẫn trường Protobuf | Ý nghĩa |
| :--- | :--- | :--- | :--- |
| `26` (`0x1a`) | P → B | `auth(3).phoneNonce(30).nonce(1)` *(hoặc fallback `f7.f1.f1`)* | Gửi `phoneNonce` (16B) |
| `26` (`0x1a`) | B → P | `auth(3).watchNonce(31) { nonce(1)[16B], hmac(2)[32B] }` | Trả `watchNonce` + `watchHMAC` |
| `27` (`0x1b`) | P → B | `auth(3).step3(32) { encryptedNonces(1)[32B], encryptedDeviceInfo(2) }` *(fallback `f7.f3`)* | Chứng minh sở hữu `authKey` + gửi thông tin máy |
| `27` (`0x1b`) | B → P | `auth(3).result(33).status(1)` *(fallback `field 100`)* | Kết quả xác thực |

### 6.2. System (`type = 2`)
| Subtype | Hướng | Cấu trúc | Ý nghĩa |
| :--- | :--- | :--- | :--- |
| `2` | P → B | `{ type=2, subtype=2 }` | `GetDeviceInfo` |
| `2` | B → P | `system(4)` (hoặc `3`) chứa chuỗi ASCII lồng nhau | Model (`miwear.*`/`M2*`/`N6*`), Firmware (`x.y.z`), Serial |

### 6.3. ThirdPartyApp / Vela QuickApp (`type = 20`, `Command.field 22`)
Các kiểu con dùng chung:
```protobuf
message RpkRef {
  string packageName = 1; // VD: "com.band11.photoview"
  bytes  fingerprint = 2; // 20-byte certificate fingerprint lấy từ 20/0 hoặc 20/6
}

message RpkApp {
  string packageName = 1;
  bytes  fingerprint = 2;
  uint32 versionCode = 3;
  uint32 canRemove   = 4; // 0 = false, !=0 = true
  string name        = 5;
}
```

| Subtype | Hướng | Trường trong `rpk(22)` | Chi tiết |
| :--- | :--- | :--- | :--- |
| `0` `getAppList` | P → B | *(trống)* | Hỏi danh sách QuickApp đã cài |
| `0` `getAppList` | B → P | `rpkList(1)` chứa repeated `item(1): RpkApp` | Trả danh sách app + **20B `fingerprint`** |
| `1` `prepareInstall` | P → B | `rpkInfo(2) { id(1), versionCode(2), size(3) }` | Xin phép cài `.rpk` mới |
| `1` `prepareInstall` | B → P | `rpkInstallStart(3).cmd(1)` | **`0` = Phê duyệt cài** (VD thực tế: `field 22 = 1a020800`) |
| `2` `installResult` | B → P | `result(4) { status(1), packageName(2) }` | Band tự đẩy sau khi giải nén `.rpk` (VD hex: `08141002b2011a221808011214...`) |
| `3` `uninstallApp` | P → B | `app(5): RpkRef` | Gỡ cài đặt QuickApp |
| `4` `launchApp` | P → B | `launch(6) { app(1): RpkRef, targetPackage(2) }` | Mở QuickApp trên màn hình Band |
| `6` `appStatusRequest` | B → P | `app(5): RpkRef` | Band vừa mở QuickApp, hỏi Phone đã sẵn sàng Interconnect chưa |
| `7` `phoneAppStatus` | P → B | `phoneAppStatus(8) { app(1): RpkRef, status(2) }` | `status`: `1` = connected, `2` = disconnected, `3` = not installed |
| `8` `sendMessage` | P → B | `message(9) { app(1): RpkRef, payload(2): bytes }` | Gửi message tới `@system.interconnect` của QuickApp |
| `9` `receiveMessage` | B → P | `message(9) { app(1): RpkRef, payload(2): bytes }` | Nhận message từ `@system.interconnect` của QuickApp |

### 6.4. DataUpload / Mass Negotiation (`type = 22`, `Command.field 24`)
| Subtype | Hướng | Trường trong `dataUpload(24)` | Chi tiết |
| :--- | :--- | :--- | :--- |
| `0` | P → B | `request(1) { type(1)=64, md5sum(2)[16B], size(3) }` | `type = 64 (0x40)` dành cho RPK / Mass upload |
| `0` | B → P | `ack(2) { md5sum(1), status(2), resumePosition(4), chunkSize(5) }` | Vị trí tiếp tục (`resumePosition`) và kích thước khối gợi ý |

---

## 7. Thuật toán cài đặt ứng dụng `.rpk` (Vela QuickApp) qua BLE

```mermaid
sequenceDiagram
    participant P as Phone
    participant B as Mi Band 11

    Note over P: Đọc package & versionCode từ manifest.json trong ZIP .rpk<br/>Tính md5(16B) & size
    P->>B: [Ch1 Enc] 20/1 PrepareInstall(packageName, versionCode, size)
    B-->>P: [Ch1 Enc] 20/1 rpkInstallStart.cmd == 0 (Approved)

    P->>B: [Ch1 Enc] 22/0 DataUploadRequest(type=64, md5, size)
    B-->>P: [Ch1 Enc] 22/0 DataUploadAck(resumePosition, chunkSize)

    Note over P: Bọc TOÀN BỘ phần còn lại vào ĐÚNG 1 Mass Block:<br/>[0x00, 0x40] || md5(16B) || len(u32 LE) || fileBytes || crc32(u32 LE)<br/>Cắt thành N fragment (<= 880B/mảnh), đánh số 1..N
    loop idx = 1 .. N (delay ~70ms mỗi mảnh)
        P->>B: [Ch2 PLAIN op=1] totalFrags(u16 LE) || idx(u16 LE) || slice
    end

    B-->>P: [Ch1 Enc] 20/2 InstallResult(status, packageName)
    P->>B: [Ch1 Enc] 20/0 GetAppList (Xác minh chắc chắn)
    B-->>P: [Ch1 Enc] 20/0 RpkApp[] (chứa packageName + 20B fingerprint)
    P->>B: [Ch1 Enc] 20/4 LaunchApp + 20/7 PhoneAppStatus(status=1)
```

### 7.1. Định dạng Mass Data Block & Fragment trên Channel 2

**1. Đóng gói 1 khối Mass duy nhất (`buildMassDataBlock`)**:
```text
┌────────┬────────┬───────────────┬───────────────────┬───────────────┬───────────────┐
│ 0x00   │ 0x40   │ md5sum (16 B) │ payloadLen (4 B)  │ payload (N B) │ crc32 (4 B)   │
│ (1 B)  │ (1 B)  │ MD5 toàn file │ Little-Endian u32 │ Bytes .rpk    │ IEEE CRC32 LE │
└────────┴────────┴───────────────┴───────────────────┴───────────────┴───────────────┘
                                                                        ▲
                                           CRC-32 tính trên toàn bộ các byte đứng trước nó
```
> **CẢNH BÁO QUAN TRỌNG**:
> * **Phải bọc toàn bộ file vào ĐÚNG 1 khối `[0x00, 0x40]` duy nhất!** Nếu tự ý chia file thành nhiều khối `[0x00, 0x40]` theo `chunkSize`, ngay khi Band nhận mảnh cuối của khối 1 (`fragIdx == totalFrags`), Band sẽ kết thúc kiểm tra và báo lỗi lệch MD5/độ dài.
> * **Channel 2 truyền ở chế độ `opcode = 1 (Plain)`**, KHÔNG mã hóa AES lớp L2 trên Band 11!

**2. Phân mảnh khối Mass (`fragmentMassBlock`)**:
```text
Mỗi mảnh (maxFragmentSize = 880 bytes dữ liệu):
┌─────────────────────────┬──────────────────────────────┬────────────────────────┐
│ totalFragments (2 B LE) │ fragmentIndex 1-based (2 B)  │ sliceData (<= 880 B)   │
└─────────────────────────┴──────────────────────────────┴────────────────────────┘
                           ▲ Bắt đầu từ 1 (1, 2, ..., totalFragments), KHÔNG phải 0!
```

**3. Điều tiết tốc độ (Throttling)**:
* Nghỉ khoảng **`70 ms`** giữa mỗi fragment gửi ra trên Channel 2 để tránh tràn bộ đệm BLE khiến Band âm thầm rớt gói.

### 7.2. Xác minh cài đặt thành công
1. Đợi tối đa ~4s cho thông báo tự đẩy `type=20, subtype=2` từ Band.
2. **Luôn gọi lại `GetAppList (20/0)`** làm nguồn sự thật cuối cùng (source of truth): kiểm tra `packageName` có trong danh sách trả về hay không và lưu lại `fingerprint` (20B) để dùng ngay cho `LaunchApp (20/4)` và `Interconnect`.

---

## 8. Giao tiếp hai chiều Phone ↔ QuickApp (`@system.interconnect`)

### 8.1. Bắt tay mở kênh Interconnect (Bắt buộc có `fingerprint` 20B)
Mọi lệnh `20/4`, `20/7`, `20/8` đều yêu cầu `RpkRef { packageName, fingerprint }`. Lấy `fingerprint` từ phản hồi `GetAppList (20/0)` hoặc từ gói `20/6` do Band gửi lên.

**Trình tự chuẩn phía Phone**:
1. Kiểm tra đã có `RpkRef` (nếu thiếu hoặc `fingerprint` rỗng → gọi `20/0 GetAppList`).
2. Nếu kênh chưa mở:
   * Gửi `20/4 LaunchApp(ref)` để mở QuickApp trên đồng hồ.
   * Chờ tối đa `2.5s` cho gói `20/6 AppStatusRequest` từ Band (bộ xử lý RX toàn cục cũng nên **tự động trả lời ngay `20/7 status=1`** mỗi khi thấy `20/6`, để ngay cả khi người dùng tự bấm mở app trên đồng hồ thì kênh cũng tự thông!).
   * Gửi chủ động `20/7 PhoneAppStatus(ref, status=1)` và **ngủ ~`500ms`** vì Band thường bỏ rơi các gói `20/8` gửi quá sớm ngay lúc QuickApp vừa khởi động.
3. Nếu kênh đã mở: gửi lại `20/7 (status=1)` + chờ ~`120ms` để tái xác nhận trước khi truyền batch lớn.
4. Khi ngắt kết nối BLE chủ động: gửi `20/7 (status=2)` để QuickApp nhận sự kiện `onclose`.

### 8.2. Giao thức truyền dữ liệu nhị phân (VD: Ảnh) qua Interconnect JSON
Do `@system.interconnect` truyền chuỗi JSON và giới hạn kích thước mỗi tin nhắn, dự án dùng giao thức phân mảnh Base64 đã chạy ổn định:

| Bước | Chiều | Command JSON (`20/8` hoặc `20/9`) | Tham số khuyến nghị |
| :--- | :--- | :--- | :--- |
| 1 | P → B | `{"cmd":"upload_start","id":"...","name":"...","mime":"image/jpeg","sha256":"...","totalChunks":N,"totalBytes":B}` | Chờ `upload_ready` tối đa `2s` |
| 2 | B → P | `{"cmd":"upload_ready","id":"..."}` | QuickApp khởi tạo bộ đệm `chunks[]` |
| 3 | P → B | `{"cmd":"upload_chunk","id":"...","index":i,"data":"<base64_piece>"}` | **512 ký tự Base64 / mảnh**, delay **`55ms` / mảnh** |
| 4 | B → P | `{"cmd":"chunk_ack","id":"...","index":i}` | *(Tùy chọn theo dõi)* |
| 5 | P → B | `{"cmd":"upload_commit","id":"..."}` | Chờ `upload_done`/`upload_error` tối đa `5s` |
| 6 | B → P | `{"cmd":"upload_done","id":"...","sizeBytes":B}` | QuickApp rung nhẹ (`vibrator.vibrate({mode:'short'})`) và lưu file |

* Các lệnh tiện ích khác: `ping` ↔ `pong` (trả về phiên bản, dung lượng, số item), `list` ↔ `list_result`, `delete` ↔ `delete_done`.

### 8.3. Lưu ý phía QuickApp (`@system.interconnect` & `@system.file`)
* **Không có `atob()` trên Vela JS engine**: Cần tự cài đặt hàm `decodeBase64ToUint8Array(b64)` thuần JS (tra bảng 64 ký tự, xử lý padding `=`).
* **Lưu file nhị phân**: Tạo thư mục bằng `file.mkdir({ uri: 'internal://files/photos', recursive: true })` (lưu ý mã lỗi `300`/`301` có nghĩa là thư mục đã tồn tại — coi như thành công), sau đó ghi bằng `file.writeArrayBuffer({ uri, buffer: uint8Array })`.
* **Lưu metadata/index**: Dùng `@system.storage` (`storage.get` / `storage.set`) lưu mảng JSON chỉ mục; các file đóng gói sẵn trong `.rpk` đọc qua đường dẫn `/assets/...` bằng `file.readText`.

---

## 9. Phát triển, Biên dịch, Ký & Đóng gói Vela QuickApp (`.rpk`)

### 9.1. Bắt buộc biên dịch & ký bằng `aiot-toolkit`
Một file `.rpk` thật chạy được trên Mi Band **không phải là ZIP chứa source `.ux` thô**! Nó phải được biên dịch bằng **`aiot-toolkit`** (`devDependencies: { "aiot-toolkit": "^2.0.5" }`, lệnh `aiot build` hoặc `aiot release`).

Cấu trúc bên trong 1 file `.rpk` chuẩn sau khi build bằng `aiot-toolkit`:
```text
PhotoView.rpk (ZIP Archive)
├── META-INF/
│   ├── CERT                  # Chữ ký chứng chỉ (~3.7 KB) — BẮT BUỘC để Vela OS cho cài!
│   └── build.txt
├── manifest.json             # Metadata gói (package, versionCode, designWidth, features...)
├── manifest-watch.json       # Manifest riêng cho đồng hồ do aiot-toolkit sinh ra
├── app.js                    # Entry app đã biên dịch
├── common/
│   └── logo.png              # Icon 96x96 PNG (RGBA)
├── assets/                   # Tài nguyên tĩnh (nếu có)
└── pages/
    ├── gallery/gallery.js    # Bundle JS biên dịch riêng cho từng trang!
    ├── viewer/viewer.js
    └── info/info.js
```

> **Lưu ý về chữ ký `META-INF/CERT`**: Nếu chỉnh sửa nội dung file ZIP `.rpk` sau khi build (ví dụ bơm thêm file ảnh vào ZIP bằng `RPKBuilder` trên điện thoại), chữ ký `META-INF/CERT` sẽ không còn khớp. Vì vậy kiến trúc tối ưu là: **giữ nguyên file `.rpk` đã ký từ `aiot-toolkit` để cài app, còn dữ liệu người dùng thì đồng bộ động qua BLE Interconnect**.

### 9.2. Cấu hình `manifest.json` chuẩn cho Band 11 (`212×520`)
```json
{
  "package": "com.band11.photoview",
  "name": "Photo View",
  "versionName": "1.2.0",
  "versionCode": 3,
  "minPlatformVersion": 1000,
  "icon": "/common/logo.png",
  "deviceTypeList": ["watch"],
  "features": [
    { "name": "system.file" },
    { "name": "system.interconnect" },
    { "name": "system.storage" },
    { "name": "system.brightness" },
    { "name": "system.vibrator" },
    { "name": "system.router" }
  ],
  "config": { "logLevel": "log", "designWidth": 212 },
  "router": {
    "entry": "pages/gallery",
    "pages": {
      "pages/gallery": { "component": "gallery" },
      "pages/viewer":  { "component": "viewer" },
      "pages/info":    { "component": "info" }
    }
  },
  "display": { "backgroundColor": "#000000" }
}
```
* *Mẹo cập nhật app*: Mỗi lần nâng cấp app trên Band, tăng `versionCode` (trường này được đọc từ `manifest.json` gửi lên Band trong lệnh `20/1 PrepareInstall`).

### 9.3. Cạm bẫy UI/Runtime trên Xiaomi Vela QuickApp
1. **Cách ly trạng thái theo từng trang (Per-Page Bundle State)**:
   * `aiot-toolkit` biên dịch mỗi trang (`gallery.js`, `viewer.js`, `info.js`) thành một bundle độc lập. Do đó **biến singleton trong module JS dùng chung (như `cachedSynced` trong `photoStore.js`) KHÔNG chia sẻ RAM giữa các trang!**
   * *Cách làm đúng*: Truyền dữ liệu cần hiển thị tức thì qua `router.push({ uri, params })` (khai báo trong `protected: {}` ở trang đích), đồng thời gọi `initStore()` tải lại từ `@system.storage` / `@system.file` trong cả `onInit()` và `onShow()`.
2. **Bố cục `<stack>` bị chồng đè Top/Bottom**:
   * Trên Vela OS, `<stack>` không xử lý thuộc tính CSS `bottom: ...` ổn định cho các thanh nổi.
   * *Cách làm đúng*: Dùng tọa độ tường minh `top` và `left` dựa trên kích thước cố định `212px × 520px` (VD: thanh trên `top: 24px`, thanh dưới `top: 432px`), luôn chừa vùng an toàn cho 2 đầu bo tròn hình viên thuốc (`padding-top: 34px`, `padding-bottom: 30px`).
3. **Tối ưu AMOLED & Pin**:
   * Luôn dùng nền đen tuyệt đối `#000000`.
   * Khi cần giữ sáng màn hình (`brightness.setKeepScreenOn({ keepScreenOn: true })`), bắt buộc gọi `keepScreenOn: false` trong `onDestroy()`.
   * Xử lý ảnh trước khi gửi lên Band 11: Chuẩn hóa orientation, resize chính xác `212×520` (`scale = 1.0`, nền đen `#000000`), nén JPEG chất lượng ~`0.78` (giúp ảnh vừa nét vừa chỉ tốn vài chục KB, truyền qua Interconnect rất nhanh).

---

## 10. Cẩm nang các bẫy thực chiến (Battle-Tested Pitfalls)

| # | Triệu chứng gặp phải | Nguyên nhân gốc rễ | Giải pháp đã kiểm chứng |
| :-: | :--- | :--- | :--- |
| 1 | Band im lặng hoàn toàn sau khi gửi Auth Step 1 | Gửi Step 1 trước khi CCCD của **cả `005E` & `005F`** bật xong, hoặc chưa nhận & ACK `SessionConfig` của Band | Dùng `MiWearHandshakeGate`: đợi đủ mọi `isNotifying == true`, chờ/gửi `SessionConfig` (retry 3×2s), ACK `seq=0` rồi mới gửi Step 1 |
| 2 | Step 3 thành công nhưng ngay sau đó mọi lệnh sau Auth đều không có phản hồi / mất kết nối | `AuthDeviceInfo` gửi `device_type = 0` (Android) khiến Band Vela-v5 đóng BLE chuyển sang chờ Classic BT SPP; hoặc `api_level` encode bằng `varint` thay vì `float` | Đặt `device_type = 1 (iOS)` và `api_level = 18.0` kiểu **IEEE 754 `float` (`wireType = 5`)** |
| 3 | Giải mã gói `op = 2` ra dữ liệu rác trên Band 11 | Tự ý thêm 4 byte counter vào đầu ciphertext hoặc dùng sai IV | Band 11 dùng `VelaV5-CTR(IV=key)`: `AES-128-CTR` với `IV = encKey` (TX) / `decKey` (RX), **không** thêm 4B prefix; kết hợp dò 4 mode qua `GetDeviceInfo` |
| 4 | Lệnh sau bị timeout oan sau 1–2s hoặc nhận nhầm kết quả của gói khác | **Ghost timeout** (timer `Task.sleep` của request cũ tỉnh dậy hủy request mới) hoặc gói thông báo ngẫu nhiên từ Band làm mở continuation | Dùng `MiWearPacketWaiter`: gắn `UUID` định danh cho từng lần wait, hủy `timeoutTask` cũ ngay khi xong/thay thế, và lọc gói bằng predicate `(MiWearParsedPacket) -> Bool` |
| 5 | Truyền `.rpk` xong 100% nhưng Band báo lỗi cài đặt / lệch MD5 | Chia `.rpk` thành nhiều khối `[0x00, 0x40]`, đánh số mảnh từ `0`, hoặc truyền không có delay | Đóng **TOÀN BỘ file vào 1 khối `[0x00, 0x40]` duy nhất**, gửi Channel 2 **`opcode = 1 (Plain)`**, đánh số mảnh **1-based (`1..N`)**, kích thước ≤ `880B`, nghỉ **`70ms`/mảnh** |
| 6 | Band cài `.rpk` báo lỗi dù truyền đúng Mass protocol | File `.rpk` tự nén bằng script ZIP không có chữ ký `META-INF/CERT` hoặc bị sửa ZIP sau khi ký | Biên dịch & ký bằng `aiot-toolkit` (`aiot build`); giữ nguyên chữ ký khi cài |
| 7 | Gửi tin nhắn `20/8` qua Interconnect nhưng QuickApp không nhận được | Thiếu `fingerprint` (20B) trong `RpkRef`, chưa trả `20/7 (status=1)`, hoặc gửi quá sớm ngay sau `20/4 Launch` | Lấy đủ 20B `fingerprint` từ `20/0` hoặc `20/6`; tự động trả `20/7 (status=1)` khi nhận `20/6`; ngủ `500ms` sau khi mở app rồi mới gửi `20/8` |
| 8 | Swift crash `Index out of range` khi đọc `Data` slice | `Data.subdata` hoặc `data.dropFirst(2)` giữ nguyên `startIndex != 0` | Luôn bọc `Data(slice)` (copy để reset `startIndex = 0`) hoặc thao tác trên `[UInt8]` |
| 9 | Trên iOS 18/26, nút **"Mở"** khi chọn thư mục hiện xanh nhưng bấm không phản hồi, hoặc không chọn được `.rpk`/`.sqlite` | Bọc `UIDocumentPickerViewController` trong SwiftUI `.sheet` hoặc ép `modalPresentationStyle = .formSheet`, hoặc trộn `.item` vào file picker | Present `UIDocumentPickerViewController` trực tiếp từ `topMostViewController`, **KHÔNG** ép `.formSheet`, gọi `startAccessingSecurityScopedResource()` đồng bộ trong `didPickDocumentsAt`; dùng `[.folder]` riêng cho thư mục và concrete types (`asCopy: true`) cho file |
| 10 | Không trích xuất được `AuthKey` trên Mi Fitness bản Global (GL) hoặc bản dùng WAL | Bản GL lưu khóa 16B dạng **Base64** (hoặc tên khóa `connectKey`/`communicateKey`); dữ liệu mới nằm trong `-wal` hoặc file không đuôi trong `YYKVStorage/data/` | Hỗ trợ cả 32 hex + Base64 16B + `connectKey`/`communicateKey`; mở bản copy SQLite bằng `SQLITE_OPEN_READWRITE` để replay `-wal`; quét cả file không đuôi trong `data/` và giữ nguyên cấu trúc thư mục khi giải nén ZIP |
| 11 | QuickApp nhận được `20/8` nhưng Phone không bao giờ nhận gói phản hồi `20/9` | Gọi `conn.send({ data: JSON.stringify(obj) })` trên Xiaomi Vela OS | `@system.interconnect` trên Vela **bắt buộc `data` là JS Object thuần** (`conn.send({ data: obj })`), không dùng `JSON.stringify` |
| 12 | Cài `.rpk` xong báo "GetAppList chưa thấy app" nhưng vài giây sau app vẫn xuất hiện trên đồng hồ | Chờ `InstallResult (20/2)` quá ngắn (4s), trong khi Band 11 mất ~8–10s để giải nén & kiểm tra `META-INF/CERT` | Chờ `20/2` tối đa **15s** rồi mới gọi `GetAppList`; lưu ý khi `status = 0` trên Band 11, `packageName` nằm trong `field 3 (RpkApp)` của `result(4)` |
| 13 | Kết nối GATT xong (`005E`/`005F` đều sẵn sàng) nhưng treo đứng mãi ở `Đang mở phiên L1...` | Dùng `withThrowingTaskGroup` bọc `withCheckedThrowingContinuation` không hỗ trợ hủy khi timeout, hoặc so sánh cứng UUID Bluetooth SIG thay vì prefix `0000005E`/`0000005F` | Dùng polling 50ms có `Task.checkCancellation()` cho `MiWearHandshakeGate`, và khớp `005E`/`005F` theo prefix + gán Notify/Write theo `.properties` thực tế |

---

## 11. CI/CD & Checklist tái sử dụng cho dự án mới

### 11.1. Build `.rpk` + `.ipa` tự động không cần máy Mac (GitHub Actions `macos-15`)
1. **Node 20 + `aiot-toolkit`**: `cd quickapp && npm install && npm run build` → xuất `.rpk` có chữ ký `META-INF/CERT`, copy vào `Resources/` của app iOS.
2. **XcodeGen (`project.yml`)**: Tự sinh `.xcodeproj` sạch, link `-lsqlite3`, tắt `GENERATE_INFOPLIST_FILE` để dùng `Info.plist` tùy chỉnh (có quyền `NSBluetoothAlwaysUsageDescription`, `UIFileSharingEnabled`, và UTI cho `.rpk`/`.sqlite`).
3. **Unsigned `.ipa`**: Build với `CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM=""`, đóng gói thư mục `Payload/<App>.app` thành `.ipa` để cài qua **SideStore / AltStore / Sideloadly / TrollStore**.

### 11.2. Các module lõi trong dự án BandNotes
Trong repository này, bộ SDK giao tiếp MiWear BLE đã được tách sạch kèm Unit Tests ([MiWearProtocolTests.swift](../ios-app/Tests/MiWearProtocolTests.swift)):

* **Mật mã**: [MiWearCrypto.swift](../ios-app/BandNotes/Services/MiWearCrypto.swift) — CRC16/ARC, CRC32, HKDF-SHA256, AES-128-CTR, AES-128-CCM (RFC 3610), Post-Auth Cipher Modes.
* **Khung L1/L2**: [MiWearFrameCodec.swift](../ios-app/BandNotes/Services/MiWearFrameCodec.swift) — Magic `0xA5A5`, SessionConfig 22B TLV, ACK, phân mảnh MTU, RX stream reassembly.
* **Protobuf & Protocol**: [MiWearProtobuf.swift](../ios-app/BandNotes/Services/MiWearProtobuf.swift) — Zero-dependency `ProtoWriter`/`ProtoReader` + toàn bộ packet Auth, System, ThirdPartyApp (`20/*`), DataUpload (`22/0`).
* **Đồng bộ hóa & Độ tin cậy**:
  * [MiWearHandshakeGate.swift](../ios-app/BandNotes/Services/MiWearHandshakeGate.swift) — Khóa thứ tự Notify & SessionConfig an toàn không deadlock.
  * [MiWearPacketWaiter.swift](../ios-app/BandNotes/Services/MiWearPacketWaiter.swift) — Request/Response waiter chống ghost timeout & gói nhiễu.
  * [MiWearInstallSupport.swift](../ios-app/BandNotes/Services/MiWearInstallSupport.swift) — Đóng gói Mass Block `[0x00, 0x40]` & cắt mảnh 1-based.
* **BLE Orchestrator**: [MiBandBLEManager.swift](../ios-app/BandNotes/Services/MiBandBLEManager.swift) — CoreBluetooth `FE95`, toàn bộ luồng Auth → Probe → Install RPK → Interconnect.
* **Trích xuất AuthKey**: [MiFitnessFolderParser.swift](../ios-app/BandNotes/Services/MiFitnessFolderParser.swift) — Quét 2 pha `MHWCahe/manifest.sqlite` + WAL/SHM + `bplist00`/`NSKeyedArchiver` + Base64 + ZIP.
* **QuickApp phía Band**: [manifest.json](../band-quickapp/src/manifest.json) & [interconnectBridge.js](../band-quickapp/src/common/interconnectBridge.js) — Khởi tạo `@system.interconnect`, decode Base64/UTF-8 thuần JS, lưu file `internal://files/notes/`.
