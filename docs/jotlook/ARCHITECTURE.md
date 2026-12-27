# JOTLOOK — ARCHITECTURE SPECIFICATION

> **Cập nhật:** 2026-12-23 · **Stack:** Flutter `3.50.0` / Dart `3.14.0` · **State:** Riverpod `3.3.1` · **Database:** SQLite (`sqflite` schema **v6**) · **Crypto:** `cryptography` (PBKDF2-HMAC-SHA256 + AES-GCM-256)

---

## 1. Kiến trúc tổng quan & Nguyên tắc bất biến

Jotlook là ứng dụng **Living Photo Journal** thuần ngoại tuyến (**Offline-First, Local-First, Zero-Account, Zero-Ads, Zero-Telemetry**).

```mermaid
flowchart TD
    UI["Features UI (Camera, Desk/Calendar, Timeline, Map, Recap Studio, Spaces, Trash, Vault, Settings)"]
    STATE["Riverpod Providers (SettingsController, MomentsController, SpacesController, JourneysController, TrashController)"]
    POLICY["MemoryAccessPolicy (Default-Deny Single Source of Truth)"]
    REPO["Repositories (MomentRepository, SpaceRepository, JourneyRepository)"]
    SERVICES["Core Services (MediaStorage, BackupService, SecurityService, AudioBite, PdfMemoryBook, VideoExport, WidgetSync, Entitlements, LocalMetrics)"]
    DB["SQLite v6 (moments, spaces, space_moments, journeys, pending_writes)"]
    FS["Private App Sandbox Files (images/, thumbs/, audio/, videos/, widgets/)"]
    NATIVE["Native Platform Channels (Android CameraX/MediaCodec/Widgets/FLAG_SECURE · iOS AVFoundation/PrivacyBlur/DeepLink)"]

    UI --> STATE
    UI --> POLICY
    STATE --> REPO
    STATE --> SERVICES
    SERVICES --> POLICY
    REPO --> DB
    SERVICES --> FS
    SERVICES --> NATIVE
```

### Quy ước phân lớp
- **`lib/core/`**: Design System (`design_system/`), cấu hình cờ tính năng (`config/app_config.dart`), bộ lọc quyền truy cập trung tâm (`security/memory_access_policy.dart`), tiện ích toán học lịch dân sự / không dấu tiếng Việt / organic blob / khoảng cách Haversine (`utils/`), và hợp đồng mở rộng 2.0 (`extensions/v2_contracts.dart`).
- **`lib/data/`**: Mô hình bất biến (`Moment`, `JotlookSpace`, `Journey`), lớp schema & migration SQLite (`db/jotlook_database.dart`), và Repository (`MomentRepository`, `SpaceRepository`, `JourneyRepository`).
- **`lib/services/`**: Toàn bộ tác vụ hệ thống nặng (xử lý ảnh Isolate, ghi tệp nguyên tử, sao lưu mã hóa `.jlbak`, sinh PDF sách kỷ niệm, xác thực PIN/KDF, đồng bộ Widget, đo chẩn đoán cục bộ 0 PII, cổng thanh toán trừu tượng).
- **`lib/features/`**: Các màn hình theo miền nghiệp vụ (Camera, Onboarding, Calendar/Desk/Timeline, Map, Recap Studio/Then & Now/Sound of Life/Vault, Spaces, Security, Settings/Trash/Paywall).

---

## 2. Cơ sở dữ liệu SQLite Schema v6 & Cơ chế Migration an toàn

File nguồn: [jotlook_database.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/data/db/jotlook_database.dart)

### 2.1 Các bảng chính
1. **`moments`**:
   - Khóa chính `id` (UUID v4), `created_at` (UTC epoch ms), `local_date` (`YYYY-MM-DD`), `tz_offset_minutes`.
   - Đường dẫn tương đối bên trong thư mục app: `image_path`, `thumb_path`, `audio_path`, `video_path`, `device_gallery_uri`.
   - Trạng thái cảm xúc & tổ chức: `caption`, `journey_id`, `mood_id`, `mood_level` (1..5), `is_favorite` (0/1), `dominant_color`, `blob_spec_json`, `is_day_cover`, `focal_x`, `focal_y`.
   - Bảo mật & vòng đời: `unlock_at` (niêm phong Hộp Thời Gian), `deleted_at` (Thùng rác 30 ngày), `hide_location`, `hide_from_memories`, `source` (`camera`/`import`/`recovered`), `storage_state` (`committed`/`staged`).
2. **`spaces`**:
   - Hỗ trợ đa Không gian độc lập: `id`, `name`, `type` (`soul`/`baby`/`pet`/`travel`/`custom`), `subject_name`, `anchor_date_ymd` (ngày sinh / ngày khởi hành), `secondary_date_ymd` (Gotcha Day cho thú cưng), `end_date_ymd`, `cover_moment_id`, `is_archived`, `sort_order`.
3. **`space_moments`** (Quan hệ Nhiều-Nhiều `M:N`):
   - Khóa chính kép `(space_id, moment_id)` với `ON DELETE CASCADE`, `is_day_cover`, `added_at`.
   - Một khoảnh khắc có thể thuộc nhiều Không gian mà **không nhân đôi tệp ảnh/video/âm thanh** trên đĩa.
   - Hỗ trợ rõ 2 hành vi: *Gỡ khỏi Không gian hiện tại* (chỉ xóa liên kết khi còn thuộc Không gian khác) vs *Chuyển vào Thùng rác ở mọi nơi* (`deleted_at`).
4. **`journeys`**:
   - Danh mục Tag (`Ăn uống`, `Du lịch`, `Tập luyện`, `Kỷ niệm` hoặc tùy biến theo Space).
5. **`pending_writes`** (Crash-Recovery Journal):
   - Lưu trạng thái ghi dở (`moment_id`, `stage`, `temp_path`, `payload_json`, `created_at`, `updated_at`) để khôi phục hoặc dọn tệp tạm an toàn khi ứng dụng bị đóng đột ngột giữa lúc chụp.

### 2.2 Idempotent Migration (v1 → v6)
- Hàm `JotlookDatabase.runMigrations(db, oldVersion, newVersion)` sử dụng `_addColumnIfMissing` kiểm tra `PRAGMA table_info(...)` trước mọi lệnh `ALTER TABLE` và `CREATE TABLE IF NOT EXISTS` / `CREATE INDEX IF NOT EXISTS`.
- **An toàn khi nâng cấp bị gián đoạn giữa chừng**: chạy lại `runMigrations` nhiều lần không gây lỗi cột trùng và không làm mất dữ liệu cũ.
- Khi nâng từ v5 → v6: tự tạo `space_default`, giữ nguyên 100% ảnh/ghi chú/Hộp Thời Gian/Tag và backfill liên kết vào `space_moments`.

---

## 3. Lưu trữ nguyên tử, Quản lý dung lượng & Thùng rác 30 ngày

File nguồn: [media_storage_service.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/services/media_storage_service.dart), [moment_repository.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/data/repositories/moment_repository.dart)

```mermaid
stateDiagram-v2
    [*] --> StagedTemp: Capture / Import
    StagedTemp --> AtomicRename: Write .tmp -> flush -> verify size -> renameSync
    AtomicRename --> CommittedDB: Insert moments + space_moments (SQLite transaction)
    CommittedDB --> Trash30Days: Soft Delete (set deleted_at, keep files & links)
    Trash30Days --> CommittedDB: Restore (clear deleted_at)
    Trash30Days --> Purged: Manual Permanent Delete OR > 30 days
    Purged --> [*]
```

- **Ghi tệp nguyên tử (`writeFileAtomicallySync`)**: ghi ra `<target>.<pid>.<us>.tmp`, flush, kiểm tra đúng độ dài byte, sau đó `renameSync` vào đích cuối để không bao giờ sinh ảnh lỗi 0 byte hay nửa khung hình.
- **Thư mục mặc định riêng tư**: `saveCopyToGallery` mặc định là **`false`**, chỉ lưu bản sao vào thư viện chung khi người dùng chủ động bật.
- **Báo cáo dung lượng chi tiết (`StorageUsageReport`)**: tách bạch 5 hạng mục: `photosBytes`, `videosBytes`, `audioBytes`, `databaseBytes`, và `cacheBytes + orphanBytes`. Khi dọn cache/tệp mồ côi luôn bảo vệ cả tài sản của ảnh đang nằm trong Thùng rác 30 ngày.

---

## 4. Bản đồ Bảo mật, Quyền riêng tư & Luồng dữ liệu

### 4.1 Chính sách truy cập trung tâm (`MemoryAccessPolicy` — Default-Deny)
File nguồn: [memory_access_policy.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/core/security/memory_access_policy.dart)

Mọi bề mặt hiển thị và xuất dữ liệu đều kiểm tra qua `MemoryAccessPolicy`:
| Bề mặt | App đang khóa (`isAppLocked`) | Đang niêm phong (`isSealed`) | Trong Thùng rác (`isDeleted`) | Ghi chú |
|---|---|---|---|---|
| Xem ảnh / ghi chú / phát âm thanh / video | **Chặn** | **Chặn** | **Chặn** | Chỉ hiện phong bì trung tính khi niêm phong |
| Widget màn hình chính (Ảnh & Dải màu 7 ngày) | **Chặn hoàn toàn** | **Chặn** | **Chặn** | Ảnh trên Widget mặc định **TẮT** (`widgetShowPhotos = false`) |
| Bản đồ cá nhân | **Chặn** | **Chặn** | **Chặn** | Tôn trọng cờ `hideLocation` & chế độ `mapOfflineOnly` |
| Recap / PDF Memory Book / Chia sẻ / MP4 | **Chặn** | **Chặn** | **Chặn** | Mặc định **gỡ GPS, tên địa điểm và tên chủ thể** (`ShareRedactionOptions`) |
| Gợi ý ký ức (On This Day / Roulette) | **Chặn** | **Chặn** | **Chặn** | Tôn trọng thêm cờ `hideFromMemories` và công tắc `enableMemoriesDiscovery` |
| Deep Link (`jotlook://open`) | **Bắt mở khóa trước** | Mở phong bì niêm phong | Từ chối an toàn | Không bao giờ vượt qua khóa ứng dụng |

### 4.2 Khóa ứng dụng & Nâng cấp KDF (`SecurityService`)
File nguồn: [security_service.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/services/security_service.dart)
- **Thuật toán**: `PBKDF2-HMAC-SHA256`, **100.000 vòng lặp**, muối ngẫu nhiên CSPRNG **16 byte** mỗi thiết bị, so sánh constant-time (`_constantTimeEquals`).
- **Hỗ trợ**: PIN 6 số (mặc định mới), mật khẩu chữ-số, và **tương thích ngược tuyệt đối với PIN 4 số SHA-256 cũ** (tự động nâng cấp ngầm lên PBKDF2 ngay lần nhập đúng đầu tiên).
- **Chống dò mật khẩu**: thử sai liên tiếp áp dụng giãn cách tăng dần (`5→15s`, `8→30s`, `10→60s`, `12+→300s`), **tuyệt đối không tự xóa dữ liệu người dùng**.
- **Bảo vệ màn hình chuyển đổi ứng dụng**: Android `FLAG_SECURE` (`MainActivity.kt`), iOS blur privacy overlay (`AppDelegate.swift`).

### 4.3 Sao lưu & Khôi phục mã hóa (`.jlbak` & `.zip`)
File nguồn: [backup_service.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/services/backup_service.dart)
- **Định dạng `.jlbak` (Mã hóa có xác thực toàn vẹn)**:
  - Header: `JLBAK002` (8B) + `salt` (16B CSPRNG) + `nonce` (12B CSPRNG) + `GCM Auth Tag` (16B) + `ciphertext`.
  - Dẫn xuất khóa: `PBKDF2-HMAC-SHA256` (100.000 vòng) → khóa 256-bit cho **AES-GCM-256**.
  - Bao bọc toàn bộ `manifest.json`, `jotlook_data.json` và cả media của **Hộp Thời Gian đang niêm phong**. Sai mật khẩu hoặc sửa đổi dù chỉ 1 bit sẽ bị từ chối ngay trước khi chạm vào dữ liệu sống.
- **Định dạng `.zip` (Thường)**: Mặc định **`includeSealedMedia = false`** — không ghi ảnh/âm thanh đang niêm phong ở dạng rõ vào tệp ZIP.
- **Phòng thủ khi khôi phục**:
  - Chặn Path Traversal (`..`, `/`) và Zip Bomb (giới hạn số mục `50.000`, tổng dung lượng giải nén tối đa `4 GB`).
  - **Xem trước thay đổi (`inspectBackup`)**: báo rõ số khoảnh khắc mới, số cập nhật, số Không gian, Tag và Hộp Thời Gian trước khi người dùng chọn Gộp/Thay thế.
  - **Gộp (`Merge`)**: idempotent (chạy 2 lần = 0 trùng lặp) và **không bao giờ hạ cấp** một khoảnh khắc đang niêm phong trên máy về trạng thái mở.
  - **Thay thế (`Replace`)**: chụp snapshot khôi phục trước khi xóa; nếu có bất kỳ lỗi nào sẽ hoàn nguyên nguyên trạng.

---

## 5. Toán học Lịch Dân sự & Xếp số Thứ tự Đa Không gian

File nguồn: [jotlook_space.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/data/models/jotlook_space.dart), [space_repository.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/data/repositories/space_repository.dart)
- Mọi phép trừ ngày / tuổi thực hiện trên **ngày dân sự UTC chuẩn hóa (`DateTime.utc(y, m, d)`)**, miễn nhiễm 100% với sai lệch 23 giờ / 25 giờ khi chuyển giờ mùa hè (DST).
- **Quy ước ngày nhuận 29/02**: Trong năm không nhuận, mốc kỷ niệm sinh nhật 29/02 được quy về **28/02** (`resolveCivilAnniversary`).
- **Không số âm**: Ảnh chụp trước ngày sinh (Baby) hoặc trước ngày khởi hành (Travel) trả về `null`, không bao giờ hiển thị tuổi âm hay `Ngày -3`.
- **Thú cưng**: Phân tách rõ **Ngày sinh (`anchorDateYmd`)** và **Ngày về nhà / Gotcha Day (`secondaryDateYmd`)**.
- **Số thứ tự chuyến đi (`#01, #02...`)**: Sắp xếp ổn định theo `(localDate, createdAt, id)` nên chèn ảnh cũ hoặc ảnh trùng thời điểm vẫn cho thứ tự nhất quán giữa các thiết bị.

---

## 6. Mạng & Tính năng 2.0 (Bị khóa cờ OFF mặc định)

- **Bản đồ**: Mặc định chỉ tải tile OSM khi người dùng mở tab Bản đồ và có mạng; công tắc **`mapOfflineOnly`** cắt 100% kết nối mạng bản đồ, tự chuyển sang cache cục bộ và **Danh sách địa điểm ngoại tuyến**. Ghi rõ nguồn `© OpenStreetMap contributors` và nhãn *"Ước tính đường chim bay (Haversine)"*.
- **Hợp đồng 2.0 ([v2_contracts.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/core/extensions/v2_contracts.dart))**:
  - `AppConfig.enableSyncV2 = false` (`SyncConflictResolver`)
  - `AppConfig.enableFamilySpacesV2 = false` (`FamilySpacePolicy` RBAC + bảo vệ GPS trẻ em)
  - `AppConfig.enablePrintBookV2 = false` (`OfflineMapRegionSpec`, `PrintBookOrderPreview`)
  - Mọi cờ đều `false` trong bản 1.0, không kết nối máy chủ ngoài, đã có unit test xác minh tính đúng đắn của hợp đồng.
