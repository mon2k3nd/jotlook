# Jotlook V5 — Tiến Độ Triển Khai & Kiểm Thử (PROGRESS.md)

- **Dự án:** Jotlook (`applicationId = com.phd.jotlook`, giữ nguyên tên ứng dụng và dữ liệu hiện có)
- **Định hướng áp dụng:** `Jetlook-V5-Antigravity.md` — Minimalist Camera-First, Charcoal Dark mặc định (`#121314`) + Warm Paper Light (`#F8F8F6`), 100% Local-First, Zero Backend, Không Tài Khoản, Không Quảng Cáo, Không Theo Dõi.
- **Ngày hoàn tất đợt kiểm thử hiện tại:** 2026-12-26 (Đợt nâng cấp thẩm mỹ & chiều sâu UI/UX V5.5)
- **Môi trường kiểm thử:** Windows host + Flutter SDK + Android Emulator `Pixel_9_Pro` (API 37, `x86_64`, `1280×2856` @ `480 dpi` / `3.0×`, `swiftshader_indirect`).

---

## 1. Tóm Tắt Thay Đổi Theo Module

### 1.1 Hệ Màu, Typography & Thành Phần Tối Giản
- `lib/core/design_system/jotlook_tokens.dart`: Chốt thang chữ tiếng Việt chuẩn V5 (`wordmark 23 sp w600`, `title 20 sp w600`, `body 16 sp` line-height `1.45`, `label 15 sp w500`), bỏ toàn bộ `letterSpacing` âm, không in nghiêng, không `FittedBox` bóp chữ; bổ sung `JotlookMotion.appReduceMotion`.
- `lib/core/theme/jotlook_theme.dart`: Chuyển mặc định sang **Charcoal Dark** (`#121314` / `#FBFBFA`) và **Warm Paper Light** (`#F8F8F6` / `#1D1E1E`, `textMuted: #6B6D70` đạt tương phản WCAG AA `4.95:1`); bỏ hoàn toàn tông xanh pastel, viền cầu vồng, nền kính mờ và đổ bóng trang trí.
- `lib/core/graphics/living_bubble_painter.dart`, `lib/core/design_system/jotlook_components.dart`, `lib/core/widgets/jotlook_widgets.dart`: Loại bỏ toàn bộ khung viền quanh icon, dựng lại `BubbleShutterPainter` đúng chuẩn V5 (`82 dp`, viền trắng + khe hở `5 dp` + tâm trắng đặc), mở rộng vùng chạm tối thiểu `48 dp` cho `JotlookTopBar`.
- `android/app/src/main/res/values/colors.xml`, `values-night/colors.xml`, `drawable/widget_bg_sky.xml`, `drawable-night/widget_bg_sky.xml`, `lib/services/widget_sync_service.dart`: Đồng bộ widget Android sang bảng màu trung tính Charcoal / Warm Paper.

### 1.2 Camera Một Tay, Khung Giọt 8 Điểm & Hiệu Ứng Tách Giọt 540ms
- `lib/core/utils/organic_blob.dart`: Thiết kế hình học 8 điểm cong Bézier liên tục (`OrganicBlobSpec.fromSeed`) từ tổ hợp sóng điều hòa tần số 2 + 3, dao động bán kính `5–12%`, chuẩn hóa bán kính tối đa `≤ 0.96`, lưu `seed` vào `blob_spec_json`, bổ sung `OrganicBlobSpec.nextDistinct`.
- `lib/features/camera/v5_pinch_drop_overlay.dart`: Tạo lớp `RepaintBoundary` độc lập chạy hiệu ứng tách giọt 4 giai đoạn `540 ms` (`0–65 ms` nén nút `92%` & khung mẹ tối đa `2.5%` → `65–180 ms` dãn eo cổ giọt cong → `180–320 ms` đứt cổ & bay cong Bézier `34%` → `320–540 ms` hợp vào ảnh `29 dp` với nhịp nảy `+8%` và biến hình khung mẹ); chế độ **Giảm chuyển động** chuyển thành hòa mờ `100 ms`; chụp liên tiếp tự rút gọn đường bay cũ, không khóa nút chụp.
- `lib/features/camera/camera_home_screen.dart`: Dựng lại gọn 1 tay:
  - Thanh trên: Icon **Lịch** hiện đúng ngày hôm nay (trái) | `Jotlook` (giữa) | **Cài đặt** (phải).
  - Giữa: Khung giọt hữu cơ (ngang `≤ 92%`, cao `≤ 60%`), chạm lấy nét, chạm đúp lật camera, chụm 2 ngón zoom (chặn xung đột kéo lên), hỗ trợ lớp phủ mờ `35–40%` khi chụp **Ngày ấy và bây giờ**.
  - Thanh chụp: Flash (kiểm tra `hasFlash` phần cứng, chuyển rõ sang Flash màn hình khi dùng camera trước/không có đèn) | Nút chụp `82 dp` | Lật camera.
  - Đáy màn hình: Duy nhất 1 thanh `Kỷ niệm` gồm ảnh thu nhỏ `29 dp` + mũi tên đi lên; hỗ trợ vuốt lên mượt trên toàn màn hình (đã bọc `IgnorePointer` quanh `AndroidView` để không nuốt cử chỉ chạm).
  - Loại bỏ hoàn toàn chấm lọc màu, bong bóng nổi, bảng xác nhận sau chụp, và không bao giờ xin quyền micro trên Camera.

### 1.3 Chuyển Cảnh Camera ↔ Kỷ Niệm, Ảnh Live Im Lặng & Lưu Nguyên Tử
- `lib/features/shell/jotlook_root_shell.dart`: Xây dựng điều hướng 2 lớp theo ngón tay: Camera lùi nhẹ `1.0 → 0.95`, Kỷ niệm trồi lên với bo góc trên `32 dp`, mở khi vượt `25%` chiều cao hoặc tốc độ `≥ 700 dp/s`; đã sửa lỗi `AnimationController.animateTo(0.0)` phát `AnimationStatus.completed` bằng `animateBack(0.0)` và kiểm tra `_sheetCtrl.value >= 0.5`.
- `android/app/src/main/kotlin/com/phd/jotlook/RollingLivePhotoBuffer.kt` & `JotlookNativeCameraView.kt`: Chuyển Live sang **mặc định im lặng** (`withAudio = false`, không mở `AudioRecord` trên Camera), bộ đệm vòng giới hạn RAM (`360×360`, `18 fps`, `~1.1 s` trước + `~0.9 s` sau, trần `2.6 s`, mốc thời gian đơn điệu `triggerMonotonicUs`).
- `lib/services/capture_persistence_service.dart`: Khóa `spaceId`, `localDate`, `tzOffsetMinutes`, `blobSpec` tại thời điểm bấm chụp; ghi nguyên tử `.tmp → rename`; bảo vệ chống hồi sinh ảnh vừa xóa (`markDeleted` / `isMarkedDeleted`); tự phục hồi sau khi app bị tắt giữa chừng.

### 1.4 Kỷ Niệm, Lưới 3 Cột, Lịch Tháng/Năm & 4 Công Cụ V5
- `lib/features/calendar/calendar_hub_screen.dart` & `lib/state/root_nav_provider.dart`:
  - **Xem ảnh Kỷ niệm (mặc định khi vuốt lên):** Giữ nguyên dáng giọt lúc chụp, chạm 1 lần để xem toàn bộ ảnh gốc không cắt, giữ `200 ms` phát Live (kéo tay hủy ngay), 2 nút gọn `Tải về` và `⋯`, dải ảnh thu nhỏ cùng phạm vi, 4 công cụ đáy `Vũ trụ · Phim · Album · Hộp thư`.
  - **Lưới 3 cột:** Gom nhóm theo ngày, giữ nguyên vị trí cuộn.
  - **Lịch Tháng & Năm:** Bắt đầu từ Thứ 2 (`T2..CN`), chạm ngày mở khay ảnh ngay phía dưới, khối `Ngày này năm xưa` chỉ hiện khi có dữ liệu năm trước, chạm tiêu đề tháng/chụm ngón mở lưới 12 tháng trong năm và vuốt ngang đổi năm.
- `lib/features/calendar/v5_photo_actions_sheet.dart`: Menu `⋯` gồm đúng 6 mục (`Ghi chú & cảm xúc` chỉ xin quyền micro khi bấm `Ghi âm`, `Ngày ấy và bây giờ`, `Hộp thời gian` giữ nguyên ảnh gốc trong thư viện, `Xuất bản gốc`, `Chia sẻ` mặc định không kèm âm thanh riêng tư, `Xóa` kèm `Hoàn tác`).
- `lib/features/calendar/photo_universe_screen.dart`: Vũ trụ ảnh tối giản (1 ảnh lớn trọng tâm + vòng tròn đa kích thước, không phát sáng/bong bóng xà phòng, kéo/zoom/va chạm đẩy nhẹ, tạm dừng vật lý khi ẩn, hỗ trợ chế độ tĩnh & chuyển nhanh sang Lưới).
- `lib/features/recap/memory_movie_screen.dart`, `android/app/src/main/kotlin/com/phd/jotlook/SlideshowVideoExporter.kt`, `MainActivity.kt`, `lib/services/video_export_service.dart`: Phim kỷ niệm theo Ngày/Tháng/Năm, `10/30/60s` tự rút ngắn khi ít ảnh, ưu tiên Live, loại ảnh trực tiếp, mặc định tắt tiếng, xuất MP4 có nút **Hủy** (`cancelSlideshowExport`), dọn file tạm khi hủy/lỗi, kiểm tra tệp đầu ra `> 2048 B` trước khi chia sẻ.
- `lib/features/chains/v5_albums_screen.dart`: Album tự tạo + 4 bộ lọc tự động (`Ảnh Live`, `Ảnh có ghi chú`, `Ảnh có lời nhắn`, `Ảnh chụp lại`), đổi tên/gỡ ảnh/xóa album không làm mất ảnh gốc.
- `lib/features/recap/time_capsule_vault_screen.dart`, `lib/features/recap/then_and_now_screen.dart`, `lib/features/settings/settings_screen.dart`, `lib/features/settings/memory_protection_screen.dart`: Nâng cấp gọn sạch theo V5; Cài đặt có `Chuyển động khi chụp`, `Giảm chuyển động`, `Dung lượng`, `Sao lưu & khôi phục cục bộ`, `Giao diện (Tối / Sáng / Hệ thống)`, `Ngôn ngữ`, và nhóm `Nâng cao` thu gọn.

### 1.5 Đợt Nâng Cấp Thẩm Mỹ & Chiều Sâu UI/UX (2026-12-26)
- `lib/core/graphics/living_bubble_painter.dart`: Thêm `PhotoAmbientAura` (ánh sáng phòng tối tán xạ cực dịu chiết xuất 100% từ màu chủ đạo `dominantColor` của ảnh thật, chuyển sắc mượt 480ms khi vuốt), `OrganicBlobShadowPainter` (đổ bóng mềm bám sát đường cong 8 điểm), cạnh quang học 1px mảnh cho `LivingBubbleOverlayPainter` và độ sâu nút chụp cơ học cho `BubbleShutterPainter`.
- `lib/core/utils/organic_blob.dart`: Nâng cấp `OrganicBlobSpec.fromSeed` chuẩn hóa tuyến tính biên độ sóng 2+3 đạt đúng `7.5–11.0%` trong vùng an toàn `[0.84, 0.955]` để khung giọt có hình khối hữu cơ rõ nét thay vì méo tròn nhẹ.
- `lib/features/camera/v5_pinch_drop_overlay.dart` & `camera_home_screen.dart`: Nối `MetaballPinchPathBuilder.build` (ảnh vừa chụp chảy liền mạch qua cổ giọt cong C1) và `DeformablePreviewClipper` + `PreviewPinchImpulse` (khung camera mẹ phồng nhẹ hướng về `Kỷ niệm` trong `65–180 ms`), thêm chấm tiêu điểm san hô `#F57E76` tinh tế cạnh wordmark `Jotlook`, xếp lớp thumbnail hữu cơ đôi ở đáy kèm số lượng kỷ niệm.
- `lib/features/calendar/calendar_hub_screen.dart` & `jotlook_root_shell.dart`:
  - Kỷ niệm: Nền ánh sáng phòng tối theo ảnh thật, gỡ hai nút tròn đen đè lên ảnh, đưa nhãn thời gian thân thiện (`Hôm nay · 12:27`) + lời nhắc 1 chạm `Thêm ghi chú hoặc cảm xúc...` và nút `Tải xuống`/`⋯` ra hàng biên tập gọn gàng bên dưới, bổ sung nhãn `LIVE` cho ảnh có chuyển động, dải thumbnail thu phóng kiểu iOS Photos, đế nổi cho 4 công cụ (`Vũ trụ · Phim · Album · Hộp thư`); sửa vuốt lên từ Camera luôn mở đúng `MemoriesViewMode.feed` kể cả sau khi vừa xem Lịch.
  - Lịch Tháng & Năm: Xóa triệt để lỗi lặp đôi tiêu đề tháng và năm; thay bằng 1 dòng thống kê gọn + mũi tên chuyển; thêm lớp scrim đáy sắc nét cho số ngày trên ô ảnh, vòng chọn 2 lớp có khe hở tinh tế, chấm ngày hôm nay, thẻ Lịch Năm dạng chấm biên tập tối giản và thẻ ảnh bìa toàn khung cho tháng có ảnh.
- `lib/features/calendar/photo_universe_screen.dart`, `memory_movie_screen.dart`, `v5_albums_screen.dart`, `settings_screen.dart`: Nâng phân cấp kích thước ảnh trọng tâm Vũ trụ (`86 dp`) + trôi thở cực nhẹ + thanh ngữ cảnh + nút `Về tâm`; thay các nút rời ở Phim kỷ niệm bằng thanh trượt `JotlookSlidingSegment` thống nhất; chuyển 4 bộ lọc tự động Album sang lưới thẻ ảnh bìa 2×2 trực quan; bổ sung thẻ nhận diện cục bộ thật (`Jotlook • · N kỷ niệm · 100% lưu cục bộ trên máy`) và nhóm thẻ nổi tinh tế trong Cài đặt.

---

## 2. Di Trú Cơ Sở Dữ Liệu & Khả Năng Hoàn Tác

- **Phiên bản DB:** nâng cấp an toàn từ **v8 → v9** trong `lib/data/db/jotlook_database.dart` (`_upgradeToV9`).
- **Bảng mới bổ sung (idempotent `CREATE TABLE IF NOT EXISTS`):**
  1. `time_capsules` (`id`, `moment_id`, `letter`, `unlock_at_utc_ms`, `notify_enabled`, `opened_at_utc_ms`, `created_at`) — lưu lời nhắn Hộp thời gian tách biệt mà **không khóa hay xóa ảnh gốc** khỏi thư viện.
  2. `then_now_pairs` (`id`, `then_moment_id`, `now_moment_id`, `created_at`) — lưu liên kết cặp `Ngày ấy và bây giờ`, **không cascade delete** để xóa 1 ảnh không xóa ảnh còn lại.
- **Khả năng tương thích & Sao lưu (`lib/services/backup_service.dart`):** Dữ liệu cũ v8 tự nâng cấp mượt khi mở app; gói sao lưu JSON/ZIP xuất & nhập đầy đủ `timeCapsules` + `thenNowPairs` và chống trùng lặp khi nhập lại 2 lần (`BackupPreviewDiff.duplicateMoments`).
- **Cách hoàn tác (nếu cần):** Các bảng cũ (`moments`, `spaces`, `journeys`, `moment_chains`, `fusions`, `trash`) không bị thay đổi cột hay xóa dữ liệu; chỉ cần khôi phục gói sao lưu `.zip` cũ hoặc giữ bản APK trước sửa tại scratch nếu quay lui bản dựng.

---

## 3. Lệnh Đã Chạy & Kết Quả Thực Tế

| Lệnh kiểm thử / Build | Kết quả thực tế |
|---|---|
| `flutter analyze` | **0 issues found** |
| `flutter test` | **116/116 PASS** (gồm toàn bộ bộ cũ + `test/jetlook_v5_acceptance_test.dart` kiểm thử token/contrast AA, 8-point blob, giao thừa 23:59 & năm nhuận 29/02, chụp nhanh 10 ảnh đổi không gian + chặn hồi sinh ảnh xóa, phục hồi crash giữa chừng, DB v9, sao lưu nhập 2 lần + tệp hỏng, ma trận màn hình `320/390/430/768 @ 200% font` và chuyển cảnh `JotlookRootShell`) |
| `flutter build apk --release --split-per-abi` | **THÀNH CÔNG (Exit code 0)** |
| Cài đè `app-x86_64-release.apk` lên bản V5.1 trên `Pixel_9_Pro` (API 37) | **THÀNH CÔNG** — bảo toàn dữ liệu, không crash |
| `adb shell dumpsys meminfo com.phd.jotlook` (sau chụp 12 ảnh + mở Kỷ niệm/Lưới/Vũ trụ/Phim/Album/Cài đặt/Lịch) | `TOTAL PSS: 120,365 KB (~120.4 MB)`, `Native Heap: 35.6 MB`, `Dalvik Heap: 4.4 MB` |
| `adb logcat -d -s AndroidRuntime:E` | **0 crash / 0 fatal exception** |
| Kiểm tra quyền Camera & Micro trên Android | Chỉ hiện chấm xanh **Camera** khi mở máy ảnh; **0 lần** xin hoặc mở Micro trên màn hình Camera; `6` ảnh Live im lặng được tạo tự động trong bộ lọc `Ảnh Live` |

### Tệp APK Thử Nghiệm Đã Dựng
- `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (**28.3 MB** — dùng cho hầu hết điện thoại Android 64-bit như Samsung/Pixel)
- `build/app/outputs/flutter-apk/app-armeabi-v7a-release.apk` (**27.4 MB**)
- `build/app/outputs/flutter-apk/app-x86_64-release.apk` (**29.7 MB** — dùng cho Android Emulator x86_64)

### Ảnh Chụp & Video Kiểm Chứng (`docs/jetlook/screenshots/`)
- Trước sửa: `v5_before_camera.png`
- Ảnh ghép 3 màn hình (`Lịch sáng – Camera tối – Vũ trụ tối`): `v5_overview_3screens.png`
- Sau sửa: `v5_after_camera_dark.png`, `v5_after_memories.png`, `v5_after_grid.png`, `v5_after_grid_light.png`, `v5_after_calendar_light.png`, `v5_after_year_light.png`, `v5_after_universe_dark.png`, `v5_after_movie.png`, `v5_after_albums.png`, `v5_after_settings.png`, `v5_after_settings_light.png`
- Video thao tác 12 giây: `v5_demo.mp4`

---

## 4. Hạng Mục Chưa Kiểm Thử / Bị Chặn Do Môi Trường

1. **iOS (macOS / Xcode / iOS Simulator / iPhone thật):** **Bị chặn** — máy chủ hiện tại chạy Windows, không có macOS/Xcode nên chưa thể biên dịch iOS `.ipa`, kiểm thử native `JotlookLivePhotoBridge.swift` / `AVFoundation` xuất MP4, hay dựng WidgetKit trên iOS. Phần giao diện và nghiệp vụ Dart dùng chung đã tương thích đa nền tảng.
2. **Đo độ trễ p50/p95 & FPS / pin trên thiết bị vật lý (iPhone 13/15, Samsung Galaxy A54/S23):** **Chưa chạy** — mới kiểm chứng trên Android Emulator `Pixel_9_Pro` (`swiftshader_indirect`, chỉ phản ánh chức năng/bố cục/RAM và tính ổn định, không thay thế số đo phần cứng thật).
3. **Ký phát hành (Release Signing) & Đưa lên Store:** Không thực hiện theo yêu cầu; bản APK hiện dùng debug signing config cho mục đích cài thử nghiệm cục bộ.
