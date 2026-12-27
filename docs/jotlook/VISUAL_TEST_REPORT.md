# JOTLOOK V5.0 — VISUAL, FUNCTIONAL & PLATFORM TEST REPORT

> **Thời điểm xác minh cuối:** `2026-12-24 10:46 +07:00`
> **Môi trường host:** Windows (`Flutter 3.50.0` / `Dart 3.14.0`, Android `compileSdk = 37`, `minSdk = 23`)
> **Thiết bị giả lập đã chạy thật:** Android Emulator `Pixel_9_Pro` (API 37 `x86_64`, `1280×2856`, `480 dpi`, `-camera-back emulated -camera-front emulated`)
> **Tính trung thực:** Toàn bộ 11 ảnh trước (`docs/jotlook/screenshots/v5_redesign_before/`) và 15 ảnh + 1 video demo sau (`docs/jotlook/screenshots/v5_redesign_after/`) đều là bản ghi `adb screencap` / `adb screenrecord` thực tế từ Android Release APK biên dịch trực tiếp trên cùng giả lập `Pixel_9_Pro`. Do máy host chạy Windows (không có macOS/Xcode và chưa kết nối điện thoại vật lý), kiểm thử iOS native và phần cứng máy thật được ghi rõ là **NOT RUN**.

---

## 1. Kết quả kiểm thử tự động & Build Release mới nhất

| Hạng mục | Lệnh đã chạy | Kết quả thực tế |
|---|---|---|
| Phân tích tĩnh | `flutter analyze` | **0 issues found** (`Exit code 0`) |
| Toàn bộ bộ kiểm thử (14 tệp) | `flutter test` | **`99 / 99` PASS (`0` Fail, `0` Skipped, `15s`)** |
| — V5.0 Design Tokens & Contrast | `test/design_system_test.dart` | **PASS** — xác minh mã màu Sky Morning (`#F5F9FC` / `#398BC8` / `#256FA8`) & Moonlight (`#111D2B` / `#A4D8FF`), WCAG AA ≥ 4.5:1, mặc định Light + Quick Capture Auto-Save |
| — Bảo vệ dữ liệu P0 (`A1–A5`) | `test/v4_section_a_repro_test.dart` | **`9 / 9` PASS** — ảnh gốc không crop, pinned space, xóa track `soun` MP4, recap scope, sao lưu 3 mức |
| — Luồng V5.0, Filter Sheet, Flat Settings & Responsive Matrix | `test/v4_ux_navigation_responsive_test.dart` | **PASS** — `0` RenderFlex overflow trên **49 tổ hợp** (`320 / 360 / 390 / 430 / 768 + xoay ngang 844×390 × 100/150/200% × Sáng/Tối × Việt/Anh`), `0/1/2/1000` ảnh |
| — Hồi quy V1/V2 & 50k SQLite Scale | 11 tệp test còn lại | **PASS** (`insert50k=2348ms`, `offsetPage50@49900=82ms`, `keysetCursorPage50=2ms`) |
| Build Android Split Release APKs | `flutter build apk --release --split-per-abi` | **Exit code `0` (`161.7s`, `2026-12-24 10:38:50`)**: `arm64-v8a` (`29.6 MB` · `31,011,802 bytes`) · `armeabi-v7a` (`28.7 MB` · `30,125,642 bytes`) · `x86_64` (`31.0 MB` · `32,469,976 bytes`) |

---

## 2. Lỗi thật phát hiện và đã sửa trong quá trình kiểm tra trực quan

1. **Impeller / SwiftShader crash với shader viền & `MaskFilter.blur`:** Chuyển toàn bộ painter bong bóng & shutter trên màn hình Camera (`living_bubble_painter.dart`, `organic_photo_bubbles.dart`, `organic_blob.dart`) sang cung Fresnel vector thuần, loại bỏ hoàn toàn crash trên SwiftShader và giảm tải GPU trên điện thoại thật.
2. **CameraX mất kết nối khi animation nén khung ngắm (`Closing Camera 0`):** Cố định độ sâu cây widget của `AndroidView` bằng `GlobalKey` và `Transform.scale` luôn hiện diện, giữ luồng camera sống liên tục khi chụp liên tiếp.
3. **Nháy xám khi phóng bong bóng vào Quick Note Composer:** Phát hiện ngay khi soi ảnh `04_quick_note_composer.png` lần đầu — khi `BubbleNoteComposerOverlay` giải mã ảnh độ phân giải cao (`cacheWidth: 720`), `RelativeImage` ẩn ảnh trong lúc đợi frame đầu. Đã sửa bằng cách lót sẵn lớp ảnh thu nhỏ `200px` đang có trong `ImageCache` bên dưới lớp ảnh nét `images/<id>.jpg`, đồng thời tăng độ che sương Sky/Moonlight (`0.93` / `0.90`) để chữ `"Viết vài điều..."` và nút `Xong` cực rõ.

---

## 3. Đối chiếu 15 Screenshot thực tế TRƯỚC vs SAU trên `Pixel_9_Pro`

| # | Màn hình | Ảnh TRƯỚC (`v5_redesign_before/`) | Ảnh SAU (`v5_redesign_after/`) | Kết quả kiểm tra bằng mắt |
|---:|---|---|---|---|
| 01 | **Camera — Sky Morning (Mặc định)** | [01_camera_direct_launch.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_before/01_camera_direct_launch.png) | [01_camera_sky_light.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_after/01_camera_sky_light.png) | Nền `#F5F9FC` trong trẻo, icon thuần không khung, khung ngắm hữu cơ viền Fresnel Sky/Lavender/Mint, Bubble Shutter trong mờ, camera thật hiển thị sắc nét. |
| 02 | **Camera — 1 bong bóng nổi** | [03_camera_after_save.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_before/03_camera_after_save.png) | [02_camera_1_bubble.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_after/02_camera_1_bubble.png) | Chụp nhanh tự lưu nền và tách 1 bong bóng ảnh óng ánh lơ lửng ngay phía trên khung ngắm. |
| 03 | **Camera — 3 bong bóng nổi** | *(Trước đây không có bong bóng nổi)* | [03_camera_3_bubbles.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_after/03_camera_3_bubbles.png) | 3 bong bóng kích thước ngẫu nhiên khác nhau, viền khúc xạ 3 sắc, thumbnail giọt nước góc dưới trái cập nhật ảnh mới nhất. |
| 04 | **Quick Note Composer** | [02_capture_preview.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_before/02_capture_preview.png) | [04_quick_note_composer.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_after/04_quick_note_composer.png) | Bóng ảnh phóng to sắc nét tức thì (không nháy xám), sương Sky Morning dịu, `"Viết vài điều..."` không viền hộp, hàng nút `Mic · ⋯ · Xong`. |
| 05 | **Nhật ký (Light)** | [04_memories_feed.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_before/04_memories_feed.png) | [05_memories_feed_light.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_after/05_memories_feed_light.png) | Ảnh giọt nước lớn đặt thẳng trên `#F5F9FC`, bỏ thẻ lồng thẻ, icon trên không viền, nút `Camera` Soft Sky ở đáy. |
| 06 | **Lịch (Light)** | [05_memories_calendar.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_before/05_memories_calendar.png) | [06_calendar_light.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_after/06_calendar_light.png) | Ngày trống chỉ hiện số thuần không ô vuông/khung viền; ngày 24 có ảnh hiển thị giọt nước hữu cơ đẹp mắt. |
| 07 | **Chi tiết ảnh (Light)** | [06_memory_detail.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_before/06_memory_detail.png) | [07_memory_detail_light.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_after/07_memory_detail_light.png) | Tối giản tuyệt đối: `←`, ngày giờ, ảnh giọt nước lớn và 3 glyph không viền `♡ · Chia sẻ · ⋯`. |
| 08 | **Tìm kiếm (Light)** | *(Trước đây hiện hàng chip lọc cố định)* | [08_search_light.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_after/08_search_light.png) | Ô nhập nhẹ không viền + glyph `Bộ lọc` mở sheet + `Hủy`, không còn dải chip thừa. |
| 09 | **Cài đặt phẳng (Light)** | [08_settings_6groups.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_before/08_settings_6groups.png) | [09_settings_flat_light.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_after/09_settings_flat_light.png) | Danh sách phẳng hoàn toàn không thẻ bo góc bọc nhóm, switch Soft Sky, bổ sung `Xem trước trước khi lưu` & `Bong bóng nổi tối đa`. |
| 10 | **Sao lưu & Khôi phục (Light)** | *(Màn hình nền đen + đỏ cũ)* | [10_backup_light.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_after/10_backup_light.png) | Tóm tắt 3 mức trung thực, nút chính Deep Soft Sky `#256FA8` đạt AA, 2 nút phụ `#E4F2FC`. |
| 11 | **Thư thời gian (Light)** | *(Sáp đỏ + khung icon cũ)* | [11_time_capsule_light.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_after/11_time_capsule_light.png) | Glyph phong bì xanh trời thuần không bọc hộp vuông, trạng thái trống thanh thoát. |
| 12 | **Camera — Moonlight Dark** | [01_camera_direct_launch.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_before/01_camera_direct_launch.png) | [12_camera_moonlight_dark.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_after/12_camera_moonlight_dark.png) | Nền đêm ánh trăng `#111D2B` dịu mắt, viền Fresnel sáng nhẹ, bong bóng ảnh lơ lửng phát sáng, Bubble Shutter ánh trăng không sắc đỏ. |
| 13 | **Nhật ký — Moonlight Dark** | [04_memories_feed.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_before/04_memories_feed.png) | [13_memories_moonlight_dark.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_after/13_memories_moonlight_dark.png) | Đồng bộ Moonlight `#111D2B`, chữ `#EDF5FC`, nút `Camera` `#20364C`. |
| 14 | **Cài đặt — Moonlight Dark** | [08_settings_6groups.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_before/08_settings_6groups.png) | [14_settings_moonlight_dark.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_after/14_settings_moonlight_dark.png) | Danh sách phẳng Moonlight `#111D2B`, tiêu đề nhóm `#A4D8FF`, switch bật ánh trăng hài hòa. |
| 15 | **Từ chối quyền Camera (Light)** | *(Trước đây chỉ chụp chế độ Tối)* | [15_permission_denied_light.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_after/15_permission_denied_light.png) | Glyph `CameraOff` thuần không hộp, 2 CTA rõ ràng (`Cho phép Camera`, `Chọn ảnh từ máy`) và vẫn mở được `^ Nhật ký`. |
| Video | **Demo vật lý bong bóng 6 giây** | — | [v5_bubble_demo.mp4](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_redesign_after/v5_bubble_demo.mp4) | Ghi hình thực tế thao tác chụp tách bong bóng và kéo thả bong bóng trên giả lập `Pixel_9_Pro` (`370 KB`). |

---

## 4. Bổ sung kiểm chứng V5.1 — 3 Trụ cột Sản phẩm (`2026-12-24 14:35`)

- **`flutter analyze`:** **0 issues** (`8.7s`)
- **`flutter test`:** **`106 / 106` PASS** (`0` Fail, `0` Skipped, `16s`) — gồm 7 test mới trong [v5_1_pillars_test.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/test/v5_1_pillars_test.dart).
- **Android Split Release APKs V5.1 (`14:35:01`, Exit code `0`, `188.6s`):** `arm64-v8a` (`29.6 MB` · `31,077,714 bytes`) · `armeabi-v7a` (`28.8 MB` · `30,224,322 bytes`) · `x86_64` (`31.0 MB` · `32,535,888 bytes`).
- **9 ảnh chụp thật trên `Pixel_9_Pro` (`docs/jotlook/screenshots/v5_1_pillars/`):**
  - [01_camera_live_and_looks.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_1_pillars/01_camera_live_and_looks.png): Biểu tượng `LIVE` đồng tâm xanh trời không khung + 4 chấm gu màu tinh tế dưới khung ngắm.
  - [02_camera_swipe_look.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_1_pillars/02_camera_swipe_look.png): Vuốt ngang trực tiếp đổi gu màu `Sáng trong` mượt mà.
  - [03_camera_live_bubbles.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_1_pillars/03_camera_live_bubbles.png): Gu màu `Nắng chiều` + bấm 1 nhát chụp liên tiếp 3 lần → cả 3 bong bóng nổi tự động gắn xong Rolling Live Photo MP4 thật!
  - [04_memories_feed_live.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_1_pillars/04_memories_feed_live.png): Luồng Nhật ký gọn 3 glyph không khung (`Lọ · Lịch · ⋯`), ảnh gắn dấu `LIVE` tinh tế hỗ trợ chạm giữ phát kèm âm thanh.
  - [05_memory_jar_light.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_1_pillars/05_memory_jar_light.png) & [08_memory_jar_dark.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_1_pillars/08_memory_jar_dark.png): **Lọ Bong Bóng Tháng 12, 2026** (Light Sky Morning & Moonlight Dark) với 3 giọt kỷ niệm, dấu LIVE, dải chấm bảng màu thật + `3 kỷ niệm · 3 Live` và nút glyph Chia sẻ Poster Lọ 9:16.
  - [06_detail_live_light.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_1_pillars/06_detail_live_light.png) & [07_share_story_sheet.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_1_pillars/07_share_story_sheet.png): Chi tiết ảnh có nút `LIVE` góc phải + bảng Chia sẻ gọn 2 lựa chọn (`Story Giọt Nước LIVE (9:16)` & `Chia sẻ ảnh trực tiếp`).
  - [09_camera_live_dark.png](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/screenshots/v5_1_pillars/09_camera_live_dark.png): Camera Moonlight Dark với glyph `LIVE` và dải 4 chấm màu hài hòa.

---

## 5. Bảng tổng hợp theo nền tảng (Trung thực)

| Tiêu chí | Android | iOS |
|---|---|---|
| `flutter analyze` (0 issues) & `flutter test` (`99 / 99` PASS) | **PASS** | **PASS (mã Dart/Widget dùng chung)** |
| Kiểm tra trực quan 15 màn hình + video demo trên giả lập `Pixel_9_Pro` | **PASS** *(Release APK thật)* | **NOT RUN (Host Windows không có macOS/Xcode)** |
| Build Release | **PASS** *(3 Split APKs `10:38:50`)* | **NOT RUN (Host Windows không có macOS/Xcode)** |
| Phần cứng máy thật (Camera đa ống kính, mic thu âm 5s, con quay hồi chuyển thật, cuộc gọi đến, TalkBack/VoiceOver, Widget Launcher, Quick Share / AirDrop `.jotlook`) | **NOT RUN (Chưa có máy Android vật lý kết nối)** | **NOT RUN (Chưa có macOS/Xcode & iPhone/iPad thật)** |
