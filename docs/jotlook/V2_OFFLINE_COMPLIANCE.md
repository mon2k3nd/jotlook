# JOTLOOK V2.0 — OFFLINE & ZERO-BACKEND COMPLIANCE (`V2_OFFLINE_COMPLIANCE.md`)

> **Chi phí hạ tầng máy chủ riêng:** **`0 VNĐ / tháng`** · **Backend server riêng:** **KHÔNG CÓ** · **Tài khoản người dùng:** **KHÔNG BẮT BUỘC / KHÔNG TỒN TẠI**

## 1. Kiểm toán Toàn bộ Dependency (`pubspec.yaml`)
- Đã kiểm tra tự động qua test **T36** (`test/acceptance_v2_t22_t45_test.dart`):
  - **0** Firebase (`firebase_*`)
  - **0** Supabase / AWS Amplify / Cloudinary
  - **0** Google Mobile Ads / quảng cáo
  - **0** Sentry / Mixpanel / Amplitude / OneSignal / analytics server
  - **0** OpenAI / Gemini / paid AI API
- Tất cả xử lý ảnh (`image`), mã hóa (`cryptography`), nén lưu trữ (`archive`), PDF (`pdf`), phân tích độ nét/trùng lặp (`LocalIntelligenceService`), gợi nhớ (`MemoryEchoService`), dấu vân tay (`MemoryDnaEngine`) đều chạy **100% cục bộ trên thiết bị**.

## 2. Bản đồ Kết nối Mạng Phát sinh Thực tế (T36)
| Hostname / Nguồn | Mục đích | Điều kiện kích hoạt | Hành vi khi Chế độ Máy bay / Tắt mạng |
|---|---|---|---|
| `tile.openstreetmap.org` | Tải ảnh bản đồ nền (ghi công `© OpenStreetMap contributors`) | **Chỉ** khi người dùng mở tab Bản đồ VÀ không bật `mapOfflineOnly` | Tự chuyển sang cache cục bộ + **Danh sách địa điểm ngoại tuyến** (không treo, không lỗi) |
| Geocoding của OS (`geocoding`) | Đổi tọa độ sang tên khu vực ngắn gọn | **Chỉ** khi người dùng chủ động bật gắn vị trí hoặc nhấn nút GPS | Bỏ qua êm dịu, cho phép nhập tên địa danh thủ công |
| Google Play Billing / Apple StoreKit | Mua gói Jotlook Pro Lifetime & Khôi phục giao dịch | Hiện đang **TẮT** (`AppConfig.enableIap = false`) cho tới khi chủ dự án duyệt | Không kết nối mạng; mọi tính năng lõi hoạt động đầy đủ |
| Trình chia sẻ / Chọn tệp của OS | Chia sẻ `.jotlook`, `.jlbak`, PDF, PNG, MP4 | Chỉ khi người dùng chủ động nhấn Chia sẻ / Lưu tệp | Hoạt động cục bộ (AirDrop, Quick Share, USB, Tệp cục bộ) |

## 3. Khả năng Hoạt động Khi Bật Chế độ Máy bay (T37)
Chụp ảnh, quay LIVE 3s, ghi âm 5s, tạo Memory DNA, viết ghi chú/cảm xúc/Reflection, quản lý nhiều Space, Lịch, Thư viện, tìm kiếm tiếng Việt không dấu, Memory Ocean, Memory Echo, Time Window, Memory Chains, Memory Fusion, Sound Before Sight, Life Museum, Living Wallpaper, xuất PDF Memory Book, xuất/nhập `.jotlook` Capsule, sao lưu đầy đủ & gia tăng `.jlbak` và khóa PIN/sinh trắc học đều chạy **100% không cần Internet**.
