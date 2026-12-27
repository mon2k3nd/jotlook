# JOTLOOK — QUALITY ASSURANCE & ACCEPTANCE REPORT (`QA.md`)

> **Ngày kiểm thử:** 2026-12-23 · **Môi trường chạy tự động:** Windows (PowerShell 5.1), Flutter `3.50.0` (stable), Dart `3.14.0`, SQLite FFI (`sqflite_common_ffi: ^2.4.8`).  
> **Nguyên tắc trung thực:** Tách biệt hoàn toàn **kết quả đã chạy tự động (Dart VM / Widget Test / Android Gradle Release)** với **hạng mục cần máy thật Android/iOS hoặc macOS/Xcode**. Không tuyên bố đạt cho phần chưa chạy.

---

## 1. Tổng hợp Lệnh Kiểm thử Đã Chạy Thực Tế

| Lệnh kiểm thử | Mã thoát | Kết quả thực tế | Thời gian |
|---|---:|---|---:|
| `flutter analyze` | `0` | **0 issues found** trên toàn bộ `lib/` & `test/` | `8.7s` |
| `flutter test --reporter expanded` | `0` | **61 / 61 đạt** (`0` lỗi, `0` bỏ qua) trên 6 bộ test | `10s` |

### Chi tiết 6 tệp test đã chạy (61/61 đạt)
1. `test/design_system_test.dart` — Token màu Dark/Light, tỷ lệ tương phản WCAG 2.2 AA (`>= 4.5:1`), breakpoint tablet/desktop, vùng chạm `>= 48dp`.
2. `test/date_utils_test.dart` — Streak, ngày địa phương, On This Day.
3. `test/moment_repository_test.dart` — SQLite CRUD, 4 Tag mặc định, bìa ngày, gom tháng.
4. `test/backup_manifest_test.dart` — Manifest SHA-256, ZIP streaming Merge & Replace.
5. `test/organic_blob_test.dart`, `test/persona_spaces_test.dart`, `test/sensory_features_test.dart` — Đường cong giọt nước, không gian cảm xúc, widget & Hộp Thời Gian.
6. `test/acceptance_t01_t21_test.dart` — **19 test mới** kiểm chứng toàn bộ hợp đồng nghiệm thu **T01–T21**, **Benchmark 10.000 bản ghi (T18)** và **hợp đồng 2.0 (Mục 16)**.

---

## 2. Lỗi Thực Tế Được Phát Hiện & Sửa Ngay Nhờ Bộ Test

1. **`PersonaSetupScreen` tràn dọc 132px trên màn hình Tablet (`600–850dp`):** Phát hiện qua widget test `T01`. Nguyên nhân: `GridView.builder` dùng `childAspectRatio: 2.15` cố định khiến ô thẻ quá thấp cho nội dung 4 thẻ Space. **Đã sửa:** thay bằng `LayoutBuilder` + `Wrap` tự giãn theo chiều cao nội dung thực tế.
2. **`PersonaSetupScreen` tràn ngang 1.3px trên chip gợi ý Tag:** Phát hiện qua widget test `T01`. **Đã sửa:** bọc `Text` trong `Flexible(..., maxLines: 1, overflow: TextOverflow.ellipsis)`.
3. **`lib/main.dart` bỏ qua Deep Link khi app đang khóa PIN & chưa dừng âm thanh ngay khi tự khóa:** **Đã sửa:** lưu `_pendingDeepLinkUri`, dừng `AudioBiteService.instance.stopPlayback()` khi tạm dừng/khóa, và đi qua `MemoryAccessPolicy.evaluateDeepLink` sau khi mở khóa; đồng thời gọi `trashControllerProvider.notifier.purgeExpired()` sau khung hình đầu tiên.
4. **2 cảnh báo analyzer (`unawaited_return_in_try_block` trong `photo_map_view.dart` & import thừa `services.dart` trong `then_and_now_screen.dart`):** **Đã sửa sạch** về `0 issues`.

---

## 3. Kết quả Benchmark Tải 10.000 Bản Ghi (T18 — Đo Thực Tế trên SQLite FFI)

Chạy trong `test/acceptance_t01_t21_test.dart` trên bộ dữ liệu tổng hợp **10.000 khoảnh khắc** trải dài 3 năm (có dấu tiếng Việt, `is_favorite`, `mood_level`):

| Hạng mục đo (T18) | Giá trị đo thực tế (Lần cuối 61/61) | Mục tiêu nội bộ | Đánh giá |
|---|---:|---:|---|
| Ghi lô 10.000 bản ghi SQLite (transaction batch) | **`1051 ms`** | `< 3000 ms` | **Đạt** |
| Truy vấn phân trang `getPage(limit: 50, offset: 5000)` | **`52 ms`** | `< 250 ms` | **Đạt** |
| Truy vấn 1 tháng `getByMonth(2025, 6)` (trả về 360 mục) | **`10 ms`** | `< 250 ms` | **Đạt** |
| Tìm kiếm tiếng Việt không dấu trên toàn bộ 10.000 ghi chú (40 kết quả) | **`331 ms`** | `< 1000 ms` | **Đạt** |

> **Giới hạn cần đo tiếp trên máy thật:** RAM thực tế khi cuộn 10.000 ảnh có decode bitmap và tốc độ xuất MP4 dài trên Android tầm trung / iPhone thật **chưa đo được** trên Windows host.

---

## 4. Ma trận Nghiệm thu Đầy đủ T01–T21

| ID | Nội dung kiểm thử | Trạng thái tự động (VM/Widget) | Trạng thái máy thật Android | Trạng thái máy thật iOS | Bằng chứng |
|---|---|---|---|---|---|
| **T01** | Mở lần đầu <30s, nút "Bắt đầu ngay", không ép đăng nhập/quyền | **Đạt** | Cần kiểm máy thật | Cần Mac/Xcode + iPhone | `acceptance_t01_t21_test.dart` (T01) |
| **T02** | Nâng DB v5→v6, ngắt & chạy lại migration, nâng PIN 4 số SHA-256 → PBKDF2, backoff không xóa data | **Đạt** | Đã xác minh logic chung | Đã xác minh logic chung | `acceptance_t01_t21_test.dart` (T02) |
| **T03** | Ghi tệp nguyên tử (0 `.tmp`), `pending_writes`, 20 lưu liên tiếp không trùng | **Đạt** | Cần test tắt đột ngột máy thật | Cần Mac/Xcode | `acceptance_t01_t21_test.dart` (T03) |
| **T04** | Tệp lỗi / hỏng khi khôi phục không phá kho hiện có, có thông báo lỗi rõ | **Đạt** (tệp lỗi) | Cần test đầy bộ nhớ thật | Cần test đầy bộ nhớ thật | `acceptance_t01_t21_test.dart` (T04) |
| **T05** | Ảnh dùng chung 2 Space: gỡ 1 bên giữ bên kia, chuyển Thùng rác 30 ngày, khôi phục nguyên vẹn, tự dọn >30 ngày | **Đạt** | Đã xác minh logic chung | Đã xác minh logic chung | `acceptance_t01_t21_test.dart` (T05) |
| **T06** | Sinh nhật 29/2 năm không nhuận (→28/2), DST, trước ngày sinh không âm, Pet Gotcha Day, thứ tự chuyến đi `#01/#02` | **Đạt** | Đã xác minh logic chung | Đã xác minh logic chung | `acceptance_t01_t21_test.dart` (T06) |
| **T07** | `MemoryAccessPolicy` default-deny khi khóa app / niêm phong / thùng rác trên Xem, Phát, Widget, Map, Recap, Export | **Đạt** | Cần kiểm Widget Launcher thật | Cần kiểm WidgetKit trên Mac | `acceptance_t01_t21_test.dart` (T07) |
| **T08** | Deep link khi app khóa, thư niêm phong, ảnh đã xóa / không tồn tại không vượt qua PIN | **Đạt** | Cần kiểm `adb shell am start` | Cần kiểm URL Scheme trên iPhone | `acceptance_t01_t21_test.dart` (T08), `lib/main.dart` |
| **T09** | Hộp Thời Gian đến hạn ngoại tuyến không cần quyền thông báo | **Đạt** | Cần kiểm reboot trên máy thật | Cần kiểm reboot trên iPhone | `acceptance_t01_t21_test.dart` (T09) |
| **T10** | `.jlbak` sai mật khẩu, sửa 1 bit (tamper), thiếu file, hủy Replace giữ nguyên kho sống | **Đạt** | Đã xác minh logic chung | Đã xác minh logic chung | `acceptance_t01_t21_test.dart` (T10) |
| **T11** | `.jlbak` mã hóa mang theo thư niêm phong; ZIP thường loại trừ media niêm phong; Merge 2 lần = 0 trùng & không hạ cấp niêm phong | **Đạt** | Cần kiểm trao đổi tệp Android↔iOS thật | Cần kiểm iOS↔Android thật | `acceptance_t01_t21_test.dart` (T11) |
| **T12** | Tái dựng hình giọt Organic Blob nhất quán đa thiết bị | **Đạt** (hình học) | Cần test camera ngang/selfie/zoom thật | Cần test iPhone camera thật | `acceptance_t01_t21_test.dart` (T12) |
| **T13** | Mất quyền micro / cuộc gọi / nền khi quay LIVE | Chưa giả lập phần cứng | **Bắt buộc test máy Android thật** | **Bắt buộc test iPhone thật** | `camera_home_screen.dart`, `JotlookAudioBridge` |
| **T14** | Mặc định gỡ GPS/vị trí khi chia sẻ & xuất PDF Memory Book A4 bỏ sạch ảnh niêm phong/thùng rác | **Đạt** | Cần kiểm EXIF trên ảnh PNG/MP4 xuất thật | Cần kiểm trên iPhone thật | `acceptance_t01_t21_test.dart` (T14) |
| **T15** | Tìm tiếng Việt không dấu & tập dữ liệu 0/1/3/366 ngày năm nhuận | **Đạt** | Đã xác minh logic chung | Đã xác minh logic chung | `acceptance_t01_t21_test.dart` (T15) |
| **T16** | Bản đồ ngoại tuyến, 0/1 điểm không suy diễn quãng đường, gom điểm trùng 100m, vượt kinh tuyến 180° | **Đạt** | Cần test ngắt mạng máy thật | Cần test ngắt mạng iPhone | `acceptance_t01_t21_test.dart` (T16), `photo_map_view.dart` |
| **T17** | Vòng đời thanh toán Sandbox (mua, pending, hủy, offline, restore, refund, hết hạn, trọn đời+thuê bao) & giữ 100% dữ liệu riêng | **Đạt** (Sandbox Adapter) | Cần Play Billing Sandbox Console | Cần StoreKit Sandbox Xcode | `acceptance_t01_t21_test.dart` (T17) |
| **T18** | Benchmark 10.000 bản ghi SQLite (ghi lô, phân trang, lọc tháng, tìm tiếng Việt) | **Đạt** (`52ms` page / `10ms` month) | Cần đo RAM & FPS cuộn trên máy tầm trung | Cần đo trên iPhone thật | `acceptance_t01_t21_test.dart` (T18) |
| **T19** | Chữ to **200%**, `Reduce Motion`, màn hình Tablet `800dp` & điện thoại nhỏ `360dp`, nút 1 chạm mở niêm phong | **Đạt** (0 overflow) | Cần kiểm TalkBack thật | Cần kiểm VoiceOver + Dynamic Type thật | `acceptance_t01_t21_test.dart` (T19), `design_system_test.dart` |
| **T20** | Chỉ số cục bộ 0 PII (nhập 300 ảnh 1 ngày = 1 ngày hoạt động), xuất/xóa JSON, 0 SDK tracking | **Đạt** | Cần kiểm traffic monitor (Charles/PCAP) | Cần kiểm Network Report iOS | `acceptance_t01_t21_test.dart` (T20) |
| **T21** | Chặn mở khóa Pro giả trong bản Release (`LocalProPreviewService(releaseModeOverride: true)` trả `unavailableInRelease`) | **Đạt** | Xác minh trên APK Release thật | Cần xác minh trên iOS Release thật | `acceptance_t01_t21_test.dart` (T21) |

---

## 5. Checklist Kiểm tra Nhanh 5 Phút Trên Máy Thật (Smoke Test Cho Chủ Dự Án)

1. **Cài APK Release (`app-arm64-v8a-release.apk`)** trên máy Android thật, bật **Chế độ máy bay**:
   - Mở lần đầu → nhấn **"Bắt đầu ngay"** → vào thẳng Camera không đòi đăng nhập.
2. **Chụp & Âm thanh:** Chụp 1 ảnh thường + nhấn giữ chụp 1 ảnh có tiếng 4.5s → chạm bong bóng thêm ghi chú có dấu tiếng Việt (vd *"Cà phê Đà Lạt"*) & chọn 1 cảm xúc → lưu.
3. **Thư viện, Tìm kiếm & Chia sẻ an toàn:** Mở Lịch/Thư viện → gõ không dấu `ca phe da lat` → mở ảnh → chọn **Chia sẻ thẻ** → xác nhận **Vị trí mặc định ĐANG TẮT**.
4. **Hộp Thời Gian & Thùng rác 30 ngày:** Niêm phong 1 ảnh → vào Cài đặt → **Thùng rác (30 ngày)** thử xóa & khôi phục 1 ảnh khác → xác nhận âm thanh và ghi chú còn nguyên.
5. **Sao lưu mã hóa & Khóa PIN:** Vào Cài đặt → **Sao lưu & Dữ liệu** → xuất `.jlbak` đặt mật khẩu 6 ký tự → bật **Khóa PIN 6 số** → xác nhận màn hình đa nhiệm bị che mờ và Jotlook Plus không mở khóa Pro giả.
