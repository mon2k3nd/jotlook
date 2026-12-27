# JOTLOOK V5.0 — COMPLETE ART DIRECTION & UI/UX REINVENTION

> **Cập nhật:** `2026-12-24 10:46 +07:00`
> **Định hướng chủ đạo:** **Soft Sky • Living Bubbles • Minimal Interaction** — giữ luồng tương tác 2 màn hình tinh gọn kiểu camera-first (`Camera ↔ Nhật ký`), khôi phục linh hồn bong bóng nước óng ánh sống động, loại bỏ hoàn toàn giao diện đen-đỏ, khung bao icon và thẻ cài đặt rườm rà, đồng thời **bảo toàn 100% cam kết an toàn dữ liệu P0 & kiến trúc Zero-Backend 0 VNĐ/tháng**.

---

## 1. Camera Home Screen & Chụp nhanh kèm Bong bóng nổi ([camera_home_screen.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/features/camera/camera_home_screen.dart))

- **Mở thẳng vào Camera** ở chế độ **Sky Morning (Sáng `#F5F9FC`) mặc định** (không onboarding chặn đầu, không splash giả; vẫn tôn trọng khóa PIN và deep link).
- **Top Bar không viền:** `Cài đặt` (glyph thuần) · `Jotlook` (giữa) · `Flash` (glyph thuần, đổi màu `#398BC8` khi bật).
- **Living Organic Viewfinder:** Khung máy ảnh hình giọt nước bất đối xứng với viền khúc xạ Fresnel Sky/Lavender/Mint mảnh, trung tâm ảnh giữ nguyên màu sắc thật không phủ lọc xanh; hỗ trợ `Pinch` zoom, `Tap` lấy nét, `Double tap` đổi camera, nghiêng điện thoại nhẹ theo con quay hồi chuyển.
- **Chụp nhanh Tự lưu mặc định (`Quick Capture Auto-Save`):**
  - Chạm **Bubble Shutter** để chụp tức thì — ảnh tự động lưu an toàn vào kho riêng qua `CapturePersistenceService` (`originals/`, `images/`, `thumbs/`, SQLite v8 `pending_writes` chống crash), đồng thời **tách-bật (metaball pinch-off)** một bong bóng ảnh hữu cơ lơ lửng ở vùng trời phía trên khung ngắm (tối đa 3 bong bóng mặc định, tùy chỉnh được trong Cài đặt).
  - Kéo thả hoặc hất nhẹ bong bóng (hoặc khi vượt giới hạn số bong bóng) sẽ **cất nhẹ vào Nhật ký — tuyệt đối KHÔNG xóa ảnh**. Nếu lưu nền lỗi, bong bóng hiển thị trạng thái thử lại trung thực ngay trên góc bong bóng.
  - Người dùng thích kiểm duyệt trước khi lưu có thể bật `Xem trước trước khi lưu` trong Cài đặt để dùng chế độ Capture Preview tại chỗ có staging chống crash.
- **Quick Note Composer tối giản ([bubble_note_composer_overlay.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/features/camera/bubble_note_composer_overlay.dart)):**
  - Chạm bất kỳ bong bóng nổi nào để mở lớp sương mờ Sky/Moonlight: bong bóng ảnh phóng to mượt (có lớp nền ảnh nhớ sẵn tức thì tránh nháy trống khi giải mã ảnh nét `images/<id>.jpg`), giờ chụp, ô `"Viết vài điều..."` không viền hộp, và đúng 1 hàng điều khiển dưới cùng: `Mic` (ghi âm 5s) · `⋯` (Nhãn, Xoay 90°, Niêm phong Thư thời gian, Xóa) · nút `Xong`.
- **Bottom Edge:** Biểu tượng `^ Nhật ký` gọn gàng (chạm hoặc vuốt lên mượt sang Nhật ký và tự giải phóng phần cứng CameraX ngay lập tức).

---

## 2. Nhật ký, Lịch, Chi tiết ảnh & Tìm kiếm ([calendar_hub_screen.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/features/calendar/calendar_hub_screen.dart), [memory_detail_screen.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/features/calendar/memory_detail_screen.dart))

- **Luồng Nhật ký (Feed):** Ảnh giọt nước lớn đặt thẳng trên nền Sky Morning / Moonlight kèm ánh viền Fresnel nhẹ, dòng thời gian thanh mảnh (`Hôm nay · 10:39`), không thẻ bọc, không bảng thống kê. Nút `Camera` nền `#E4F2FC` / `#20364C` gọn ở đáy màn hình.
- **Chế độ Lịch tinh sạch:**
  - Ngày trống chỉ hiển thị **con số thuần** (`1..31`) không hộp, không khung vuông, không viền lưới nặng.
  - Ngày có ảnh hiển thị **giọt nước hữu cơ thu nhỏ** chứa ảnh kỷ niệm; ngày hôm nay nổi bật nhẹ bằng sắc xanh trời.
- **Tìm kiếm gọn gàng:** Thanh nhập liệu không viền + 1 nút biểu tượng `Bộ lọc` mở Bottom Sheet lọc theo thời gian/nhãn/loại nội dung + `Hủy` — loại bỏ hoàn toàn hàng chip lọc cố định chiếm màn hình.
- **Chi tiết ảnh trực tiếp:** Chạm bất kỳ ảnh nào mở thẳng toàn màn hình; chạm 1 lần vào ảnh để ẩn/hiện mượt thanh trên & thanh dưới; 3 glyph không viền gọn gàng: `♡` · `Chia sẻ` · `⋯` (6 thao tác tập trung).

---

## 3. Cài đặt phẳng & Thư thời gian giấy kem ([settings_screen.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/features/settings/settings_screen.dart), [time_capsule_vault_screen.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/features/recap/time_capsule_vault_screen.dart))

- **Cài đặt danh sách phẳng tự nhiên:** Loại bỏ toàn bộ khối thẻ bo góc lồng nhau; chia 6 nhóm rõ ràng (`Camera`, `Nhật ký`, `Giao diện`, `Quyền riêng tư`, `Sao lưu và dữ liệu`, `Giới thiệu`) bằng tiêu đề màu xanh trời và đường kẻ mảnh nội bộ.
- Bổ sung nhóm điều khiển mới đúng nhu cầu V5.0: `Xem trước trước khi lưu`, `Bong bóng nổi tối đa` (`1–5`), và `Chuyển động & hiệu ứng` (Phản quang bong bóng, Bong bóng trôi, Con quay hồi chuyển, Rung phản hồi, Âm thanh chạm).
- **Thư thời gian (Time Capsule):** Chuyển sang phong bì giấy kem dịu (`#FBF8F1` Sáng / `#1A2939` Tối) niêm phong bằng dấu giọt nước Sky–Lavender, không sáp đỏ nặng nề, và luôn khóa kín ảnh gốc cho tới ngày mở khóa.

---

## 4. Cam kết kỹ thuật & Bảo vệ dữ liệu giữ nguyên 100%

- Ảnh gốc nguyên khung không cắt xén trong `originals/<id>.jpg`; xuất bản sao an toàn.
- Lưu tạm `pending_writes` chống mất ảnh khi OS đóng đột ngột; xóa track âm thanh MP4 khi tắt tiếng trong `.jotlook` Capsule; kiểm tra lại quyền `MemoryAccessPolicy` khi chia sẻ/Recap; đánh giá Sao lưu 3 mức trung thực (`Chưa sao lưu / Nên sao lưu / Đã kiểm tra`).
- **Local-First • Zero Backend • 0 VNĐ/tháng • Không tài khoản • Không quảng cáo • Không theo dõi.**
