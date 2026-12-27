# JOTLOOK DEVELOPMENT PROGRESS

## Current Phase
**Jotlook V5.1 — 3 Emotional Product Pillars Inside Soft Sky Minimalism** — hoàn tất triển khai trọn vẹn 3 lý do cốt lõi khiến người dùng muốn tải và mở Jotlook mỗi ngày trong đúng vỏ tối giản sạch gọn (`Camera ↔ Nhật ký`):
1. **True 1-Tap Rolling Live Photo** (bấm 1 nhát ăn ngay, ghi đệm RAM ~1.4s trước + ~1.0s sau kèm âm thanh thật, chạm giữ vào giọt ảnh là ảnh sống dậy)
2. **4 Gu Màu Trong Trẻo Tức Thì** (*Gốc · Sáng trong · Nắng chiều · Phim mờ* — vuốt ngang trực tiếp trên khung giọt nước, vẫn lưu 100% ảnh gốc nguyên bản chưa áp màu trong `originals/`)
3. **Lọ Bong Bóng Tháng Này (`MemoryJarView`) + Xuất Story LIVE & Poster Lọ 9:16 1 chạm**

## Last Updated
`2026-12-24 23:49 +07:00`

## Completed Work (V5.1 — 3 Product Pillars)
- **Trụ cột 1 — True 1-Tap Rolling Live Photo ([RollingLivePhotoBuffer.kt](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/android/app/src/main/kotlin/com/phd/jotlook/RollingLivePhotoBuffer.kt), [JotlookNativeCameraView.kt](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/android/app/src/main/kotlin/com/phd/jotlook/JotlookNativeCameraView.kt), [JotlookLivePhotoBridge.swift](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/ios/Runner/JotlookLivePhotoBridge.swift), [live_memory_droplet.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/core/widgets/live_memory_droplet.dart)):**
  - Android: vòng đệm RAM H.264 (+ AAC audio khi đã có quyền mic, không ép xin quyền) song song với `CameraX Preview + ImageCapture + ImageAnalysis` (tự động hạ về ảnh tĩnh nếu thiết bị yếu/không hỗ trợ 3 UseCase, tắt hẳn ngay khi rời Camera nên 0% hao pin ngầm). Chạm chụp 1 nhát cho ảnh nét tức thì & ghép ngầm ~2.4s MP4 LIVE khớp đúng gu màu.
  - iOS: cầu nối `AVCapturePhotoOutput.isLivePhotoCaptureEnabled` sẵn sàng cho build macOS/Xcode.
  - Biểu tượng `LIVE` đồng tâm không khung gọn gàng trên góc phải Camera; chạm giữ vào giọt ảnh trong Feed, Lọ Bong Bóng hoặc Chi tiết ảnh để ảnh sống dậy kèm âm thanh thật.
- **Trụ cột 2 — 4 Gu Màu Trong Trẻo Tức Thì ([film_looks.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/core/utils/film_looks.dart), [camera_home_screen.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/features/camera/camera_home_screen.dart), [capture_persistence_service.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/services/capture_persistence_service.dart)):**
  - 4 gu màu tinh tuyển: `Gốc`, `Sáng trong`, `Nắng chiều`, `Phim mờ`; đổi bằng vuốt ngang trên khung ngắm hoặc chạm dải 4 chấm mảnh phía dưới; khớp đồng bộ giữa viewfinder, bong bóng nổi, ảnh lưu 1:1 và video Live Photo; `originals/<id>.jpg` luôn giữ 100% ảnh gốc nguyên khung chưa áp màu.
- **Trụ cột 3 — Lọ Bong Bóng Tháng Này & Xuất Story / Poster 1 Chạm ([memory_jar_view.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/features/calendar/memory_jar_view.dart), [story_share_service.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/services/story_share_service.dart), [LiveStoryExporter.kt](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/android/app/src/main/kotlin/com/phd/jotlook/LiveStoryExporter.kt), [calendar_hub_screen.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/features/calendar/calendar_hub_screen.dart), [memory_detail_screen.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/features/calendar/memory_detail_screen.dart)):**
  - Nút glyph `Lọ bong bóng` không khung ngay trên thanh trên Nhật ký; chiếc lọ thủy tinh viền Fresnel mô phỏng trọng lực thật qua cảm biến nghiêng (`EventChannel com.phd.jotlook/gravity_tilt`), va chạm đàn hồi, khuấy bằng tay, chạm giữ phát Live Photo và 1 chạm xuất **Poster Lọ Tháng 9:16 (1080×1920 PNG)**.
  - Nút Chia sẻ trên Chi tiết ảnh mở sheet 2 mục gọn: **Story Giọt Nước LIVE (9:16 MP4 có âm thanh gốc / PNG 1080×1920)** & **Chia sẻ ảnh trực tiếp**, luôn tuân thủ `MemoryAccessPolicy` không rò Thư hẹn giờ.
- **Chốt hoàn thiện V5.1 Polish (Mic 1 lần cho LIVE, Widget Soft Sky/Moonlight & Gợi ý 1 lần):**
  - Tự động xin quyền mic đúng 1 lần duy nhất (`_ensureLiveAudioPermissionOnceIfNeeded`) khi bật `LIVE` để ngay tấm ảnh Live đầu tiên có cả hình động lẫn âm thanh thật (từ chối vẫn chụp bình thường không hỏi lại).
  - Đồng bộ Widget màn hình chính Android ([widget_today.xml](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/android/app/src/main/res/layout/widget_today.xml), [widget_month.xml](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/android/app/src/main/res/layout/widget_month.xml), [widget_bg_sky.xml](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/android/app/src/main/res/drawable/widget_bg_sky.xml), [widget_sync_service.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/services/widget_sync_service.dart)) sang nền bo góc 24dp **Soft Sky `#F5F9FC` / Moonlight `#111D2B`** với viền Fresnel xanh trời nhẹ (bỏ nền đen `#0E0E10` & `MaskFilter.blur` cũ).
  - Thêm gợi ý mờ siêu nhẹ chỉ hiện 1 lần duy nhất cho *chạm giữ xem Live* và *nghiêng/kéo khuấy Lọ Bong Bóng* kèm vệt phản xạ thủy tinh mảnh trong lọ.
- **Verification:**
  - `flutter analyze`: **0 issues**.
  - `flutter test`: **`106 / 106` PASS (`0` Fail, `0` Skipped, `16s`)** — gồm bộ test [v5_1_pillars_test.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/test/v5_1_pillars_test.dart).
  - Xác minh trực quan bằng 9 ảnh thật mới trên giả lập `Pixel_9_Pro` tại `docs/jotlook/screenshots/v5_1_pillars/` (3/3 ảnh chụp 1 chạm đều sinh Rolling Live Photo thật: `3 kỷ niệm · 3 Live`).

- **Tích hợp bộ App Icon & Logo mới (`Jotlook-Original-Icon-1-1024x1024.zip`):**
  - Cập nhật đồng bộ toàn bộ `assets/branding/` (`icon_dark_1024.png`, `icon_light_1024.png`, `ios_app_store_1024.png`, `google_play_512.png`, `logo_master_transparent_4x.png`), toàn bộ Android Launcher Legacy + Adaptive Foreground/Background/Monochrome + Splash Marks (`mdpi`–`xxxhdpi`), toàn bộ 15 tệp iOS `AppIcon.appiconset` + `LaunchImage.imageset`, và đồng bộ màu nền màn hình chờ Android/iOS về `#08090D` khớp khít icon mới (giữ nguyên hình học chữ J trắng `#FFFFFF` & chấm cam san hô `#F57E76`, zero dark fringe).

## Build Status (Latest Split Release APKs — `2026-12-24 23:49:00`, Exit code `0`, `136.7s`)
- `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (`29.2 MB`)
- `build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk` (`28.4 MB`)
- `build/app/outputs/flutter-apk/app-x86_64-release.apk` (`30.6 MB`)
- **iOS Build:** Chưa biên dịch (máy host chạy Windows, không có macOS/Xcode).

## Blocked / Remaining Outside Host Environment
1. Biên dịch Xcode và kiểm thử native `JotlookLivePhotoBridge.swift` trên iPhone/iPad thật (cần macOS + Xcode).
2. Kiểm thử phần cứng trên điện thoại Android thật (âm thanh Live Photo từ mic thật, cảm biến nghiêng vật lý của Lọ Bong Bóng, xuất MP4 Story trên nhiều chip SoC, Widget Launcher).
3. Không tự ý bật thanh toán thật, ký phát hành hay đẩy lên Store/Git.
