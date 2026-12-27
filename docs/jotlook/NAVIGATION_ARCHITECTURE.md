# JOTLOOK — 2-SCREEN VERTICAL NAVIGATION ARCHITECTURE

> **Kiến trúc chốt (Complete Simplification):** 1 Root Shell duy nhất ([jotlook_root_shell.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/features/shell/jotlook_root_shell.dart)) với **đúng 2 màn hình chính** nối tiếp theo trục dọc: **CAMERA (0 — mặc định)** và **NHẬT KÝ (1)**; **Cài đặt** là màn hình phụ.
> Đã loại bỏ hoàn toàn Bottom Navigation Bar, Navigation Rail, Floating Dock, Today/Explore/Studio Dashboards và màn hình Onboarding ép buộc.

```mermaid
flowchart TD
  Launch["Khởi động (main.dart)"] --> Pin{"Đang bật PIN?"}
  Pin -->|Có| PinUI["PinLockScreen"]
  Pin -->|Không| Root["JotlookRootShell (Vertical PageView 2 trang)"]
  PinUI -->|Mở khóa + chạy deep link đúng 1 lần| Root

  Root --> P0["Trang 0: CAMERA (mặc định · CameraX chỉ chạy ở trang này)"]
  P0 -->|Chạm nút chụp| Preview["Capture Preview tại chỗ (cùng khung giọt nước + draft pending_writes)"]
  Preview -->|Lưu| Fly["Giọt nước thu nhỏ bay về thumbnail -> về Camera"]
  Preview -->|X / Chụp lại| Discard["Xóa nháp tạm -> về Camera"]
  P0 -->|Top-left Settings| Settings["SettingsScreen (6 nhóm native)"]

  P0 <-->|Vuốt lên / Chạm thumbnail / Chạm Nhật ký ↔ Kéo xuống đầu trang / Chạm Camera| P1["Trang 1: NHẬT KÝ (Feed ↔ Lịch tại chỗ)"]
  P1 -->|Chạm ảnh| Detail["MemoryDetailScreen (Favorite / Share / More 6 mục)"]
  P1 -->|More menu| Extra["Tìm kiếm / Yêu thích / Recap / Bản đồ / Thư hẹn giờ / Sổ / Tệp Jotlook"]
```

- **Quản lý phần cứng CameraX/iOS:** `CameraHomeScreen(isActiveTab: activePage == JotlookRootPage.camera)` giải phóng ngay Camera, micro và trình phát âm thanh khi chuyển sang trang `Nhật ký` hoặc đẩy màn hình phụ (`SettingsScreen`). Đã xác minh trên giả lập Android 37: biểu tượng chấm xanh Camera của hệ điều hành bật ở trang Camera (`09_camera_light_mode.png`) và tắt ngay khi sang trang Nhật ký (`10_memories_light_mode.png`).
- **Tách bạch cử chỉ:** Pinch zoom dùng `pointerCount >= 2`; vuốt lên mở Nhật ký chỉ kích hoạt với 1 ngón không ở Capture Preview; kéo xuống quay về Camera chỉ kích hoạt khi cuộn ở đỉnh danh sách (`pixels <= 0`) với ngưỡng kéo có chủ đích (`>= 54dp`).
- **Tự dọn bộ lọc tạm:** Khi rời Nhật ký về Camera hoặc đóng Tìm kiếm, tự động xóa bộ lọc tìm kiếm/yêu thích tạm thời.
