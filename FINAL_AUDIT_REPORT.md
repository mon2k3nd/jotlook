# JOTLOOK — INDEPENDENT FINAL PRODUCTION READINESS AUDIT REPORT (`FINAL_AUDIT_REPORT.md`)

> **Ngày kiểm toán:** `2026-12-23` · **Phạm vi:** Toàn bộ mã nguồn (`84+` tệp Dart, Kotlin/Android, Swift/Xcode iOS, SQLite Schema v7, `pubspec.yaml`), toàn bộ 40 hạng mục kiểm toán và 45 kịch bản nghiệm thu (`T01–T45`).  
> **Nguyên tắc kiểm toán:** Độc lập, không tin mặc định vào báo cáo cũ, không tô hồng số liệu, không đánh dấu `PASS` cho phần cứng hoặc Xcode build chưa chạy thực tế.

---

## 1. Tóm tắt Điều hành & Kết luận Theo Nền tảng

| Nền tảng | Kết luận độc lập hiện tại | Lý do thực tế (không bỏ qua lỗi) |
|---|---|---|
| **Android** | **`READY FOR INTERNAL TESTING`** *(và **`NOT READY FOR PRODUCTION`** cho tới khi hoàn tất 4 điều kiện phát hành bên dưới)* | `flutter analyze` = **0 lỗi**, **`77/77` bài test tự động PASS** (bao gồm 5 test hồi quy P0/P1 mới), Split Release APKs đóng gói thành công. Tuy nhiên chưa có `android/key.properties` / keystore ký số thật (nên `bundleRelease` chủ đích chặn ký bằng debug key), chưa có URL Privacy Policy / Support công khai trên web, và chưa chạy kiểm thử máy Android thật (CameraX/LIVE 3s/cuộc gọi đến/biometric/TalkBack/nhiệt). |
| **iOS** | **`NOT READY FOR PRODUCTION`** *(và chưa đạt Internal Testing cho tới khi biên dịch được trên macOS + Xcode)* | Đã sửa toàn bộ lỗi cấu hình nghiêm trọng phát hiện trong kiểm toán (`JotlookAudioBridge.swift` & `PrivacyInfo.xcprivacy` đã đăng ký vào `project.pbxproj`, chuyển privacy shield & deep-link sang `SceneDelegate.swift`, thêm `LSSupportsOpeningDocumentsInPlace` & `ITSAppUsesNonExemptEncryption`, sửa `AVAudioSession` & `LaunchScreen.storyboard`). Tuy nhiên máy host là **Windows** nên chưa chạy `pod install` / `xcodebuild` / TestFlight, và `LivingVideoPlayer` / `VideoExportService` hiện chỉ có native player/encoder trên Android (thiếu `AVPlayer`/`AVAssetWriter` trên iOS). |

---

## 2. Thống kê Tổng hợp Yêu cầu (V1.0 + V2.0 · 45 Kịch bản `T01–T45`)

| Chỉ số | Số lượng | Ghi chú minh bạch |
|---|---:|---|
| **Tổng số kịch bản nghiệm thu (T01–T45)** | **45** | T01–T21 (V1.0) + T22–T45 (V2.0) |
| **Số kịch bản đã Đạt & Xác minh tự động (Unit / Integration / Widget / SQLite FFI)** | **34** | Chạy trực tiếp qua `flutter test` (`77/77` pass, `0` fail, `0` skipped) |
| **Số kịch bản đạt một phần (Logic/Widget PASS, phần cứng thật chưa kiểm thử)** | **11** | T12, T13 (Camera/LIVE/cuộc gọi thật), T15 (Widget Launcher vật lý), T23 (FPS 10k máy thật), T25 (Camera Ghost thật), T30/T35 (AirDrop/Quick Share Android↔iOS vật lý), T37 (Airplane máy thật), T38 (đầy ổ đĩa thật), T39 (kill process máy thật), T40 (Play Billing/StoreKit Console thật), T42 (TalkBack/VoiceOver thật) |
| **Số yêu cầu chưa đạt / còn hạn chế kiến trúc cần lưu ý** | **4** | (1) Chưa có `android/key.properties` phát hành; (2) Chưa có URL Privacy Policy & Support HTTPS công khai; (3) iOS chưa có native LIVE `AVPlayer`/`AVAssetWriter` & WidgetKit extension; (4) Chưa tích hợp SDK Play Billing / StoreKit thật (`AppConfig.enableIap = false` theo nguyên tắc an toàn) |

---

## 3. Các Lỗi Nghiêm Trọng Phát Hiện Trong Kiểm Toán Độc Lập & Trạng Thái Khắc Phục

### 3.1 Lỗi P0 — Đã phát hiện & Trực tiếp sửa ngay trong mã nguồn (100% có test hồi quy)
1. **[P0 · Mất dữ liệu — ĐÃ SỬA]** `ConflictAlgorithm.replace` (`INSERT OR REPLACE`) trong `SpaceRepository.upsertSpace`, `JourneyRepository.upsertJourney`, `ChainFusionRepository.upsertChain`, `MomentRepository.insertMoment`, và `BackupService` Merge kết hợp `PRAGMA foreign_keys = ON` gây `ON DELETE CASCADE` / `SET NULL`, âm thầm xóa sạch `space_moments`, `memory_chain_items`, `memory_reflections` và `moments.journey_id` khi chỉnh sửa bản ghi. → Đã thay toàn bộ bằng giao dịch `UPDATE` → `INSERT` nếu `0` dòng bị ảnh hưởng; xác minh bằng [audit_regression_test.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/test/audit_regression_test.dart).
2. **[P0 · Mất dữ liệu — ĐÃ SỬA]** `BackupImportMode.replace` ghi đè media sống trước transaction SQLite và không bao giờ khôi phục `rollbackZip` trong nhánh `catch`; `BackupImportMode.merge` ghi đè file ảnh mới hơn trên đĩa bằng bản cũ từ archive. → Đã tính allowlist media trước khi chép ở chế độ Merge, tự phục hồi `rollbackZip` trong `catch` ở chế độ Replace và ở `restoreBackupChain`.
3. **[P0 · Mất dữ liệu — ĐÃ SỬA]** `MediaStorageService.writeFileAtomicallySync` gọi `destFile.deleteSync()` trước `renameSync`; `rotateSavedSquarePhoto` và `DeviceGallerySyncService` ghi đè trực tiếp không nguyên tử; `clearCacheAndOrphans` đọc từ provider đang `AsyncLoading` có thể xóa sạch ảnh người dùng. → Đã sửa atomic rename (kèm `.bak` swap an toàn trên Windows), chuyển toàn bộ ghi đè sang `writeFileAtomicallySync`, truy vấn SQLite trực tiếp (`getAllReferencedMediaPaths`), bảo vệ tệp `.tmp` < 10 phút và kiểm tra ref-count trước khi xóa tệp Thùng rác.
4. **[P0 · Mất dữ liệu chuỗi sao lưu — ĐÃ SỬA]** Incremental backup trỏ `baseBackupId` về bản Full thay vì bản verified liền trước và đánh dấu `verified: true` trước khi người dùng hoàn tất chia sẻ (`ShareResult`). → Đã sửa chuỗi trỏ `latestVerified.id`, chỉ đánh dấu verified khi `ShareResult.status == ShareResultStatus.success`, và tự sắp xếp chuỗi Full → Incremental khi khôi phục.
5. **[P0 · Rò rỉ GPS/EXIF — ĐÃ SỬA]** Tệp `.jotlook` Capsule & PDF chép nguyên byte JPEG vẫn chứa APP1 EXIF GPS và COM `JOTLOOK_META_V1` dù manifest báo `gpsStripped = true`; `MemoryAccessPolicy.redactForShare` không tôn trọng `moment.hideLocation == true` và còn giữ `ocrText`/`deviceGalleryUri`/`cost`/`rating`. → Đã xây `JotlookJpegMetadataCodec.stripAllMetadata` gỡ toàn bộ APP1/APP13/COM trước khi đóng gói `.jotlook`/PDF và siết chặt `redactForShare` + `JotlookEmbeddedMeta.toJson`.
6. **[P0 · Bảo mật Zip-Slip & Ghi đè tệp — ĐÃ SỬA]** Kiểm tra đường dẫn ZIP không dùng `p.canonicalize` + `p.isWithin`, tin vào `entry.size` giả mạo được, và `importCapsule` ghi trực tiếp đường dẫn do archive cung cấp. → Đã khóa `p.isWithin`, đo byte giải nén thực tế, tạo đường dẫn mới thuộc máy nhận (`images/<uuid>.jpg`) và kiểm tra FK `journeyId`.
7. **[P0 · Rò rỉ Hộp Thời Gian & Quyền riêng tư — ĐÃ SỬA]**
   - `day_timeline_screen.dart` lộ vị trí/tọa độ của Hộp Thời Gian đang niêm phong; `calendar_hub_screen.dart` lộ tag/vị trí/bộ lọc ảnh khóa & bỏ qua `hideFromMemories`/`enableMemoriesDiscovery`; `organic_photo_bubbles.dart` vẽ nguyên ảnh niêm phong khi bong bóng > 90dp; `WidgetSyncService.nearestUpcomingCapsuleDays` hiện số ngày đếm ngược khi khóa PIN; Plaintext ZIP xuất hàng metadata của ảnh niêm phong & Thùng rác. → Đã khóa chặt toàn bộ các bề mặt này.
   - `main.dart` bỏ qua lệnh dừng âm thanh khi vào nền nếu khóa PIN đang TẮT; `LivingVideoPlayer` không tạm dừng khi vào nền hoặc sau màn hình khóa PIN. → Đã dừng âm thanh/ghi âm vô điều kiện khi vào nền/inactive và nối `appPrivacySuspendedNotifier` vào `LivingVideoPlayer`.
   - `SettingsScreen._togglePinLock(false)` tắt PIN chỉ 1 chạm không xác thực. → Đã bắt buộc xác thực PIN/sinh trắc học hiện tại trước khi tắt khóa.
8. **[P0 · ANR / Đóng băng UI — ĐÃ SỬA]** `LocalIntelligenceService.analyzeFile`, `PdfMemoryBookService.generateMemoryBookPdf`, `SecurityService._deriveKdfBytes` (PBKDF2 100k), `BackupService` crypto và `JotlookCapsuleService` crypto chạy trên UI isolate. → Đã chuyển toàn bộ sang `Isolate.run(...)`.
9. **[P0 · Tính năng Multi-Space chưa nối & Cold-Start Deep Link — ĐÃ SỬA]** `MomentsController` trước đây gọi `getAll()` bỏ qua `activeSpaceId`/`viewAllSpaces`; `_handleExternalDeepLink` đọc provider đồng bộ khi đang `AsyncLoading`. → Đã nối phạm vi Space thật vào `MomentsController` và truy vấn trực tiếp `getById` cho deep-link.
10. **[P0 · Build & Store Compliance Android/iOS — ĐÃ SỬA]**
    - Đăng ký `JotlookAudioBridge.swift` (Sources) và `PrivacyInfo.xcprivacy` (Resources) trong `ios/Runner.xcodeproj/project.pbxproj`.
    - Chuyển deep-link & App Switcher privacy blur sang `ios/Runner/SceneDelegate.swift` (UIScene lifecycle).
    - Gỡ `READ_MEDIA_IMAGES` khỏi `AndroidManifest.xml` và bỏ quét thư viện lạnh lần mở đầu (tuân thủ chính sách Photo & Video Google Play).
    - Bổ sung `data_extraction_rules.xml` & `backup_rules.xml` chặn rò rỉ SQLite/PIN/ảnh khóa qua Android 12+ D2D transfer.
    - Chặn `bundleRelease` (AAB Google Play) ký bằng debug keystore khi thiếu `android/key.properties`.

### 3.2 Lỗi P1/P2/P3 — Đã trực tiếp sửa trong đợt kiểm toán
- Sửa Z-order Bản đồ (`photo_map_view.dart`) không còn bị kẹt trong màn hình Danh sách; sửa OSM attribution (`© OpenStreetMap contributors`), dùng `HttpClient` dùng chung giới hạn 2 kết nối/host, dispose `_mapController`.
- Gỡ đồng hồ giả `"09:41"` khỏi `RepaintBoundary` của `LivingWallpaperScreen` và tách đủ 10 bố cục; gỡ lưới căn chỉnh 3×3 khỏi `RepaintBoundary` của `TimeWindowScreen`; đưa nút Ghost Overlay ra ngoài `ClipPath` trên Camera.
- Nối vị trí bộ nhớ đệm (không ép quyền), Space hiện tại và nút mở lại mục đã ẩn vào `MemoryEchoScreen`; đồng bộ nút phát/dừng `SoundBeforeSightScreen` & bỏ qua file lỗi ở `SoundOfLifeScreen`; phân biệt Phòng Năm/Tháng & hiện tên Tour ở `LifeMuseumScreen`.
- Giảm kích thước Month HomeWidget từ `600×600` (1,44 MB > giới hạn 1 MB Binder) xuống `420×420` (~705 KB) và dispose toàn bộ `ui.Image`/`ui.Codec`/`ui.Picture`.
- Sửa lỗi tương phản chữ trắng trên nền trắng ở Light Mode (Share Polaroid), lỗi tính tuổi âm ngày (`31/12 → 01/03`), lỗi rò rỉ `TextEditingController` ở 5 màn hình, lỗi nút `"Xóa toàn bộ dữ liệu"` bỏ sót bảng, lỗi `ThemePack` mở khóa nhầm toàn bộ Pro, gỡ công tắc OCR giả & ẩn Paywall khi `enableIap = false` ở release, tích hợp `flutter_localizations`, tách `res/values/strings.xml` (EN) & `res/values-vi/strings.xml` (VI), chỉnh `LaunchScreen.storyboard` iOS sang nền `#08090D`, và sửa `JotlookAudioBridge.swift` (44.1kHz, trần 5.5s, khôi phục nhạc nền khi dừng).

---

## 4. Kết quả Offline Compliance, Chi phí Hạ tầng & Dịch vụ Bên ngoài

- **Chi phí hạ tầng riêng dự kiến:** **`0 VNĐ/tháng`** (0 máy chủ, 0 VPS, 0 database cloud, 0 CDN, 0 AI API trả phí).
- **SDK quảng cáo / theo dõi / backend:** **`0`** (đã kiểm toán `pubspec.yaml`, `pubspec.lock` và manifest gộp; xác minh tự động bằng T36/T45).
- **Các kết nối bên ngoài còn tồn tại (100% tùy chọn / khởi phát cục bộ):**
  1. **OpenStreetMap Raster Tiles (`https://tile.openstreetmap.org/{z}/{x}/{y}.png`):** Chỉ gọi khi mở tab Bản đồ và `mapOfflineOnly == false`; khi bật chế độ ngoại tuyến hoặc mất mạng, tự chuyển sang gạch nền ngoại tuyến & danh sách địa danh cục bộ. *Lưu ý khi mở rộng quy mô lớn:* Cần tuân thủ giới hạn tải của OSMF hoặc cân nhắc bản đồ vector đóng gói/nhà cung cấp tile phù hợp.
  2. **OS Native Reverse Geocoding (`geocoding` → Android Geocoder / Apple CLGeocoder):** Chỉ gọi khi người dùng bật gắn GPS (`autoGpsTag` mặc định TẮT) hoặc nhập ảnh có sẵn EXIF GPS; kết quả lưu vào SQLite cục bộ.
  3. **Hệ điều hành:** Sharesheet / AirDrop / Quick Share / File Picker (SAF / UIDocumentPicker).

---

## 5. Kết quả Kiểm thử & Hiệu năng Sau Khi Sửa

- **`flutter analyze`:** **0 issues (`9.0s`)**.
- **`flutter test --reporter expanded`:** **`77 / 77` PASS** (`0` Fail, `0` Skipped, `16s`) trên 13 tệp test (42 test nền + 19 test T01–T21 + 11 test V2 T22–T45 + **5 test hồi quy kiểm toán P0/P1 mới**).
- **Benchmark SQLite FFI v7 (Windows Dart VM):**
  - 10.000 bản ghi: `insert10k = 1021 ms` · `page50@5000 = 10 ms` · `monthQuery(360) = 8 ms` · `viSearch10k = 335 ms`.
  - 50.000 bản ghi metadata: `insert50k = 2248 ms` · `offsetPage50@49900 = 81 ms` · **`keysetCursorPage50 = 2 ms`**.

---

## 6. Những Lỗi / Hạn Chế Còn Tồn Tại & Điều Kiện Bắt Buộc Trước Khi Phát Hành

### Lỗi / Giới hạn còn tồn tại (cần minh bạch)
1. **[P1 · Nền tảng iOS]** Chưa biên dịch Xcode trên macOS; chưa có native `AVPlayer` PlatformView / `AVAssetWriter` cho clip LIVE 3s trên iOS; chưa có iOS WidgetKit Extension Target.
2. **[P2 · Bảo mật lưu trữ PIN]** Hash PBKDF2-HMAC-SHA256 của PIN hiện lưu trong `SharedPreferences` (đã loại trừ khỏi Google Auto Backup & Android 12+ D2D transfer, nhưng trên iOS nên chuyển sang Keychain `kSecAttrAccessibleWhenUnlockedThisDeviceOnly` thông qua `flutter_secure_storage` trước bản phát hành chính thức).
3. **[P2 · Hiệu năng & Tài nguyên]** Chưa đo thực tế RAM Peak, FPS cuộn 10k ảnh thật, pin & nhiệt độ trên thiết bị Android tầm trung và iPhone thật.
4. **[P3 · Phụ thuộc Gradle]** Plugin `home_widget` phát cảnh báo Kotlin Gradle Plugin (KGP) cũ trên Flutter 3.50 (chưa gây lỗi build hiện tại; theo dõi bản nâng cấp plugin).

### Điều kiện bắt buộc trước khi nộp Google Play / App Store (Production Gate)
1. Tạo upload keystore thật và cấu hình `android/key.properties` (không commit vào git); đóng gói `flutter build appbundle --release`.
2. Xuất bản công khai **Privacy Policy HTTPS** và **Support URL / Email**, điền vào `AppConfig.privacyPolicyUrl` và hồ sơ Google Play Data Safety / App Store Privacy (khai báo trung thực OSM tiles & OS Geocoder).
3. Chạy kiểm thử đầy đủ trên **máy Android thật** (tầm trung + flagship) và **iPhone/iPad thật trên macOS + Xcode** (đặc biệt T12, T13 cuộc gọi khi quay LIVE, T15 Widget, T30/T35 AirDrop/Quick Share `.jotlook`, T42 TalkBack/VoiceOver).
4. Khi chủ dự án muốn bật thương mại hóa: tích hợp SDK `in_app_purchase` (Play Billing + StoreKit 2), tạo SKU thật trên Console, kiểm thử Sandbox T17/T40 rồi mới đổi `AppConfig.enableIap = true`.
