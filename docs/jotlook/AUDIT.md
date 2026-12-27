# Jotlook — Báo cáo Khảo sát Kỹ thuật Có Bằng Chứng (`AUDIT.md`)

**Ngày khảo sát:** 2026-12-23  
**Đường dẫn dự án:** `c:\Users\mon2k\OneDrive\Desktop\jotlook`  
**Trạng thái Git:** Không có thư mục `.git` trong repo.

---

## 1. Ngăn xếp Công nghệ & Cấu hình Thực tế

| Thành phần | Giá trị thực tế | Đường dẫn nguồn |
|---|---|---|
| Framework / SDK | Flutter `3.50.0` (stable), Dart `3.14.0` | `pubspec.yaml` |
| UI Package | `material_ui: ^1.1.0`, `lucide_icons_flutter: ^4.0.5` | `pubspec.yaml` |
| State Management | `flutter_riverpod: ^3.5.0` (`Notifier` / `AsyncNotifier`) | `lib/state/app_providers.dart` |
| Database | `sqflite: ^2.4.8` — SQLite schema v5 (`journeys`, `moments`) | `lib/data/db/jotlook_database.dart` |
| Media & Camera | Android: Kotlin CameraX `1.5.3` (`camera-view`, `camera-camera2`, `camera-lifecycle`, `camera-video`) + `JotlookNativeVideoView.kt`; iOS: Flutter `camera: ^0.12.2` | `android/app/build.gradle.kts`, `android/app/src/main/kotlin/com/phd/jotlook/` |
| Android SDK | `namespace = "com.phd.jotlook"`, `compileSdk = 37`, `minSdk = 23`, Java/Kotlin 17, R8 minify + shrink enabled | `android/app/build.gradle.kts` |
| iOS Target | `ios/Runner/` (`AppDelegate.swift`, `SceneDelegate.swift`, `Info.plist`, 15-file `AppIcon.appiconset`) | `ios/Runner/` |
| Bản đồ & Vị trí | `flutter_map: ^8.4.0`, `latlong2`, `geolocator: ^14.2.0`, `geocoding: ^5.1.0` (OpenStreetMap tiles + cache cục bộ 40 MB LRU) | `lib/features/map/photo_map_view.dart`, `lib/services/location_service.dart` |
| Thông báo & Widget | `flutter_local_notifications: ^23.2.0`, `home_widget: ^0.11.0`, Android `JotlookTodayWidgetProvider`, `JotlookMonthWidgetProvider`, `JotlookQuickTileService` | `lib/services/notification_service.dart`, `lib/services/widget_sync_service.dart`, `android/app/src/main/AndroidManifest.xml` |
| Bảo mật & Sao lưu | `local_auth: ^3.0.4`, `crypto: ^3.0.8`, `archive: ^4.7.1`, `FLAG_SECURE` via `com.phd.jotlook/security` | `lib/services/security_service.dart`, `lib/services/backup_service.dart` |
| Thanh toán / Mạng | `AppConfig.enableAds = false`, `enableIap = false`, `enableGoogleDriveSync = false`. Không có SDK tracking/analytics/quảng cáo | `lib/core/config/app_config.dart`, `lib/services/monetization_service.dart` |
| Nhận diện thương hiệu | Logo gốc `Antigravity_AppIcon_Kit` (`#08090D`, `#FFFFFF`, `#FF2D22`), 5 file master tại `assets/branding/`, Adaptive+Monochrome Android, 15 file iOS | `assets/branding/`, `docs/BRAND_GUIDELINES.md` |
| Bản dịch | Song ngữ VI / EN trong `AppL10n` | `lib/core/l10n/app_l10n.dart` |

## 2. Kết quả Baseline Trước Khi Sửa (2026-12-23)

| Lệnh chạy | Mã thoát | Kết quả |
|---|---:|---|
| `flutter --version` | `0` | Flutter `3.50.0`, Dart `3.14.0` |
| `flutter analyze` | `0` | `No issues found! (ran in 8.5s)` |
| `flutter test` | `0` | `42/42 All tests passed!` |

> **Giới hạn đo hiệu năng máy thật:** Môi trường host là Windows không gắn thiết bị Android/iOS thật và không có macOS/Xcode. Do đó, thời gian mở camera, RAM máy thật và biên dịch iOS được ghi nhận rõ là **chưa đo được trên máy thật**; các chỉ số truy vấn/lọc/sao lưu/benchmark 10.000 bản ghi được đo thực tế trên Dart VM + SQLite FFI trong `QA.md`.

## 3. Kiểm kê Code Đang Dùng & Code Bị Bỏ Quên / Bất Nhất

1. **`lib/features/settings/paywall_screen.dart`:** Đã tồn tại và được thiết kế lại nhưng hiện không có điểm truy cập trực tiếp từ `SettingsScreen` và `LocalProPreviewService` cho phép bật Pro ngay cả trong bản release khi `enableIap == false` (vi phạm mục 13: không cấp Plus từ nút bấm ở bản release!).
2. **`lib/core/utils/film_looks.dart`:** Vẫn được tham chiếu trong `MediaStorageService.processAndSaveSquarePhoto` và `test/organic_blob_test.dart`, mặc định `JotlookFilmLook.original` — giữ nguyên để không phá vỡ tương thích test.
3. **`lib/services/audio_bite_service.dart` & `tactile_sfx_service.dart` & `video_export_service.dart`:** Đều hardcode `Platform.isAndroid` (`isSupported => Platform.isAndroid`). Cần mở rộng hỗ trợ `Platform.isIOS` cho audio/SFX/security channel song song với Swift bridges trên iOS.
4. **`ios/Runner/Info.plist`:** Thiếu `NSMicrophoneUsageDescription`, thiếu `CFBundleURLTypes` cho `jotlook://`, và chưa có `ios/Runner/PrivacyInfo.xcprivacy`.
5. **Quyền mặc định & dữ liệu riêng tư:**
   - `AppSettingsState.saveCopyToGallery` đang mặc định `true` (Mục 05.5 yêu cầu mặc định lưu riêng trong app, xuất công khai là lựa chọn rõ ràng).
   - `WidgetSyncService` không nhận cờ `isAppLocked` nên vẫn hiển thị ảnh trên Widget khi bật Khóa PIN.
   - `Moments` chưa có thùng rác 30 ngày (`deleted_at`), chưa có bảng `spaces` / `space_moments` (M:N), chưa có `pending_writes`, chưa có `mood_level` và `is_favorite`.
   - `BackupService` chưa mã hóa có xác thực (`.jlbak` AES-GCM-256), chưa loại trừ media niêm phong khỏi ZIP thường, chưa có zip-bomb guard và chưa có cơ chế quay lui (rollback) nếu Replace thất bại.
   - `PersonaProfile.formatMilestoneForDate` chưa dùng lịch dân sự UTC (nguy cơ lệch ngày qua DST) và chưa có quy tắc tường minh cho ngày sinh 29/2 ở năm không nhuận hoặc phân biệt ngày sinh vs ngày đón về của thú cưng.
