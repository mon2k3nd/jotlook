# JOTLOOK V4.0 — BUG TRACKER & RESOLUTION LOG

> Ghi nhận toàn bộ lỗi P0/P1/P2 đã phát hiện từ *Jotlook-Antigravity-UX.md*, kiểm toán mã nguồn V4.0 và ma trận kiểm thử tự động — kèm bằng chứng tái hiện và xác minh sau khi sửa.

---

## 1. Lỗi P0 — Dữ liệu, Bảo mật & Phạm vi chia sẻ (ĐÃ SỬA & XÁC MINH)

| ID | Mức độ | Mô tả lỗi gốc | Cách khắc phục | Trạng thái & Bằng chứng |
|---|---|---|---|---|
| **BUG-V4-A1** | P0 | `_spawnPinchBubble` chạy trước `_processAndPersistCapture`, có `catch (_) {}` nuốt lỗi im lặng; `addMoment` đọc `activeSpaceId` tại thời điểm ghi nên chuyển sổ giữa lúc lưu gây ghi nhầm sổ; tệp tạm quá 10 phút không được khôi phục. | Tạo `CapturePersistenceService` tách khỏi vòng đời Widget, ghi `pending_writes` trước xử lý ảnh, cố định `momentId / targetSpaceId / localDate / journeyId / cameraConfig` lúc bấm chụp/nhập, lưu kho riêng trước khi đồng bộ Gallery, báo trạng thái lỗi thật + thử lại idempotent không nhân bản, và khôi phục cả tệp >10 phút trong `main.dart`. | **FIXED & VERIFIED** (`v4_section_a_repro_test.dart`: A1a, A1b, A1c PASS) |
| **BUG-V4-A2** | P0 | `MediaStorageService` cắt vuông `1:1` và mã hóa lại ảnh gốc khi lưu, làm mất vĩnh viễn 4 góc khung hình 4:3/ảnh ngang. | Nâng cấp SQLite phi phá hủy `v7 → v8` thêm cột `original_image_path`; lưu riêng `originals/$id.jpg` nguyên khung (giữ nguyên 4 góc, ảnh ngang, selfie gương, baked EXIF, reject file hỏng không để rác); ảnh cũ không tự gán có bản gốc (`hasUncroppedOriginal == false`); cập nhật xoay, xóa, dung lượng, backup/restore và xuất ảnh gốc. | **FIXED & VERIFIED** (`v4_section_a_repro_test.dart`: A2a, A2b, A2c PASS — pre-fix test FAIL, post-fix PASS) |
| **BUG-V4-A3** | P0 | Khi xuất `.jotlook` với `includeAudio == false`, chỉ bỏ file âm thanh rời nhưng giữ nguyên track `soun` bên trong tệp video MP4; thiếu media bị bỏ qua im lặng. | Xây dựng `Mp4AudioSanitizer` (ISO-BMFF parser thuần Dart) xóa zero-fill sample âm thanh trong `mdat` và thay thế `trak` (`soun`) thành `free` box mà không sửa file nguồn; chặn MP4 phân mảnh (`moof/mvex`) hoặc cho người dùng chọn hạ về ảnh tĩnh; ném `CapsuleMissingMediaException` thay vì bỏ qua im lặng. | **FIXED & VERIFIED** (`v4_section_a_repro_test.dart`: A3a, A3b PASS — pre-fix test FAIL, post-fix PASS) |
| **BUG-V4-A4** | P0 | `V2RecapTemplatesScreen` đọc lại toàn bộ `momentsControllerProvider` thay vì danh sách ID đã chọn; không tái kiểm tra quyền nếu ảnh bị khóa giữa lúc đang render/chia sẻ. | Tạo `RecapScopeGuard` truyền tường minh `selectedMomentIds` từ `RecapStudioView` → `V2RecapTemplatesScreen` / PDF / Chia sẻ, và truy vấn lại SQLite tươi ngay trước khi render và ngay trước khi mở Share Sheet. | **FIXED & VERIFIED** (`v4_section_a_repro_test.dart`: A4 PASS) |
| **BUG-V4-A5** | P0 | `MemoryProtectionScreen` coi kết quả `ShareResultStatus.success` của OS Share Sheet là bản sao lưu đã sẵn sàng khôi phục, và đếm theo Space đang mở khiến phạm vi sao lưu bị sai lệch. | Tách 3 giai đoạn `BackupVerificationStage` (`created`, `transferred`, `verifiedReadable`); chỉ khi người dùng chạy **Kiểm tra bản lưu** đọc lại tệp ngoài & khớp SHA-256 mới đạt `verifiedReadable`; tính thống kê trên toàn bộ kho (`getAll()`) kèm hiển thị song song số ảnh của sổ đang xem. | **FIXED & VERIFIED** (`v4_section_a_repro_test.dart`: A5 PASS) |

---

## 2. Lỗi P1/P2 — Điều hướng, Giao diện & Responsive (ĐÃ SỬA & XÁC MINH)

| ID | Mức độ | Mô tả lỗi phát hiện | Cách khắc phục | Trạng thái |
|---|---|---|---|---|
| **BUG-V4-B1** | P1 | Nhiều tầng điều hướng lồng nhau, Camera sống ngầm trong `IndexedStack`, `Navigator.pop()` giả định Camera ở dưới, bộ lọc `mood`/`favorite` không được xóa khi chuyển tab và xung đột với `Thư hẹn giờ`. | Xây dựng `JotlookRootShell` 3 tab + `NavigationRail` trên tablet; gating vòng đời Camera qua `isActiveTab`; tách `MemoriesFilterCriteria` loại trừ lẫn nhau với `Thư hẹn giờ` và tự dọn sạch khi đóng tìm kiếm hoặc chuyển tab. | **FIXED & VERIFIED** (`v4_ux_navigation_responsive_test.dart`: B1–B4 PASS) |
| **BUG-V4-C1** | P1 | `PersonaSetupScreen` có 2 nút `_commitSelection` trùng nhau và ép thiết lập Persona. | Tái thiết kế màn khởi động tối giản chỉ còn `Chụp ảnh` và `Chọn ảnh từ máy`. | **FIXED & VERIFIED** |
| **BUG-V4-C2** | P1 | `ThenAndNowScreen` mặc định ghép cùng 1 ảnh vào cả 2 phía Trước/Sau khi chỉ có 1 ảnh; `RecapStudioCatalog` quảng cáo 20 mẫu nhưng 11 ID rơi vào cùng nhánh mặc định; xuất `DNA v1 · SEED` lên tác phẩm. | Gộp `ThenAndNow` + `TimeWindow` (1 ảnh mở Camera Ghost chụp lại, 2 ảnh khác ID mới So sánh); tinh gọn thành 8 bố cục thật (`distinctLayouts`); gỡ `DNA v1 · SEED` khỏi ảnh xuất. | **FIXED & VERIFIED** |
| **BUG-V4-D1** | P2 | `RenderFlex overflow` ở `v2_recap_templates_screen.dart` (`1.6x`), `tiktok_tag_shutter.dart` (`92px` slot), `recap_studio_view.dart:540` (`Create` + scope chip @ `2.0x`), `calendar_hub_screen.dart` (tiêu đề tháng & ô ngày lịch), `persona_setup_screen.dart` (`320×640 @ 2.0x`), `memory_protection_screen.dart` (`_statRow` @ `2.0x`), `jotlook_root_shell.dart` (Rail ở `844×390` & Bottom Bar ở `2.0x`), `jotlook_components.dart` (`JotlookEmptyState` ở `320×640 @ 2.0x`). | Đã xử lý toàn bộ bằng `Expanded/Flexible`, `FittedBox`, `SingleChildScrollView`, `ConstrainedBox(minHeight)` và `TextOverflow.ellipsis`. | **FIXED & VERIFIED** (`0` overflow trên toàn bộ ma trận `320–768dp + 844×390 + 100/150/200%`) |

---

## 3. Hạng mục còn mở / Chưa thể kiểm chứng trên máy host Windows

| ID | Mức độ | Mô tả | Lý do chặn |
|---|---|---|---|
| **OPEN-HW-01** | Verification | Kiểm thử phần cứng CameraX thực tế, quay LIVE 3s, micro khi có cuộc gọi đến, TalkBack/VoiceOver thật, Widget Launcher và Quick Share `.jotlook` trên máy vật lý. | Không có thiết bị Android/iOS vật lý gắn với máy host. |
| **OPEN-IOS-01** | Blocked (Host) | Biên dịch Xcode (`pod install`, `xcodebuild`), gắn `JotlookAudioBridge.swift` & `PrivacyInfo.xcprivacy` vào target `Runner`, kiểm thử trên iPhone/iPad thật. | Máy host chạy Windows (không có macOS / Xcode). |
| **OPEN-REL-01** | Governance | Bật thanh toán thật (`enableIap = true`), ký số release keystore, điền thông tin pháp nhân/Privacy Policy công khai. | Theo chỉ thị: không tự ý bật thanh toán, ký phát hành hoặc push/upload. |
