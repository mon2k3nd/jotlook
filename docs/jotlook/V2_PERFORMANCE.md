# JOTLOOK V2.0 — PERFORMANCE & ADAPTIVE RESOURCE BUDGET (`V2_PERFORMANCE.md`)

> **Mục tiêu:** Mượt mà trên cả thiết bị Android phổ thông lẫn flagship mà không giữ toàn bộ ảnh gốc trong RAM hay chạy cảm biến thừa ở nền.

## 1. Hệ thống Hiệu năng Thích ứng (`PerformanceProfileService`)
File nguồn: [performance_profile_service.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/services/performance_profile_service.dart)

| Chế độ (`PerformanceTierMode`) | Bong bóng Camera tối đa | Giới hạn giọt hiển thị Ocean | Vật lý / Blur / Gyro | Độ rộng Cache Thumbnail | Phân tích nền | Xuất Video 4K |
|---|---:|---:|---|---:|---|---|
| **Battery Saver** | 1–2 | 24 | Tắt hết | `240px` | Tắt | Không |
| **Low (hoặc quá nhiệt / p95 > 28ms)** | 1–3 | 36 | Blur/Gyro Tắt | `320px` | Tắt | Không |
| **Balanced (hoặc Reduce Motion)** | 1–4 | 64 | Theo Reduce Motion | `420px` | Bật | Không |
| **High / Automatic (p95 <= 19ms)** | 1–5 (mặc định 3) | 96 | Bật đầy đủ | `540px` | Bật | Khi phần cứng hỗ trợ |

## 2. Cơ chế Tối ưu Hóa Thư Viện Lớn (10.000 – 50.000+ Kỷ niệm)
- **Memory Ocean LOD (Level of Detail):** Khi thu nhỏ (`scale < 0.72`) hoặc vượt ngưỡng `oceanVisibleDropCap`, màn hình tự gom cụm theo tháng với số lượng + màu đại diện thay vì dựng 10.000 widget ảnh cùng lúc.
- **SQLite Composite Index & Keyset Cursor Pagination:**
  - Bổ sung chỉ mục tổng hợp `idx_moments_active_created ON moments(deleted_at, created_at DESC)` cùng các chỉ mục trên `local_date`, `created_at`, `deleted_at`, `is_favorite`, `space_moments`, `memory_chain_items`, `memory_reflections`.
  - Nâng cấp `MomentRepository.getPage(limit, offset, beforeCreatedAt)` bỏ `DISTINCT` không cần thiết khi không lọc `spaceId` và hỗ trợ con trỏ keyset `beforeCreatedAt` đạt độ phức tạp `O(log N)` thay vì quét `OFFSET`.
- **Bounded Image Cache:** `PaintingBinding.instance.imageCache` giới hạn `1500` ảnh / `180 MB` và truyền `cacheWidth` theo ngân sách thiết bị.
- **Số liệu Benchmark Đã Đo Thực Tế (SQLite FFI v7 trên Windows Dart VM):**
  - **T18 — 10.000 bản ghi thật:**
    - Ghi lô 10.000 bản ghi: **`936 ms`**
    - Phân trang 50 mục tại offset 5000 (`getPage(limit: 50, offset: 5000)`): **`3 ms`** *(tối ưu từ `53 ms` xuống `3 ms` — nhanh hơn ~18×)*
    - Truy vấn 1 tháng (`getByMonth` trả về 360 mục): **`7 ms`**
    - Tìm kiếm tiếng Việt không dấu toàn bộ 10.000 ghi chú (40 kết quả): **`337 ms`**
  - **V2 Section 26 — 50.000 bản ghi metadata tổng hợp:**
    - Ghi lô 50.000 bản ghi: **`2235 ms`**
    - Phân trang sâu tại offset 49.900 (`getPage(limit: 50, offset: 49900)`): **`6 ms`** *(tối ưu từ `249 ms` xuống `6 ms` — nhanh hơn ~41×)*
    - Phân trang Keyset Cursor (`getPage(limit: 50, beforeCreatedAt: ...)`): **`1 ms`** *(nhanh hơn ~249× so với truy vấn chưa tối ưu)*
- **Hạng mục cần đo thêm trên máy thật:** FPS cuộn thực tế, nhiệt độ CPU/GPU khi quay LIVE 3s liên tục, RAM Peak khi giải mã ảnh thật trên thiết bị Android tầm trung & iPhone thật.
