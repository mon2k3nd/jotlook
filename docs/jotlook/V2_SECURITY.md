# JOTLOOK V2.0 — SECURITY & PRIVACY ARCHITECTURE (`V2_SECURITY.md`)

> **Nguyên tắc:** Default-Deny Access Policy · Zero-Backend · Authenticated Encryption (AES-GCM-256) · Standard Maintained Libraries Only (`cryptography: ^2.9.0`).

## 1. Lớp Chính sách Truy cập Trung tâm (`MemoryAccessPolicy`)
File nguồn: [memory_access_policy.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/core/security/memory_access_policy.dart)
- Mặc định từ chối (`false`) khi `isAppLocked == true`, `moment.isDeleted == true`, `moment.isSealed == true`, hoặc `storageState != 'committed'`.
- Áp dụng đồng nhất cho: Xem ảnh/video/âm thanh, Lịch, Timeline, Thư viện, **Memory Ocean**, **Memory Echo**, **Memory Chains/Fusion**, **Sound Before Sight**, **Life Museum**, **Living Wallpaper**, **Time Window**, **Recap/PDF**, **Widget màn hình chính**, **Deep Link** (`jotlook://open`), **ZIP Backup** và **`.jotlook` Capsule**.
- Tự động dừng âm thanh đang phát (`AudioBiteService.instance.stopPlayback()`) ngay khi app vào nền hoặc tự khóa sau 30 giây (`lib/main.dart`).

## 2. Xác thực & Mã hóa Chuẩn
- **Khóa ứng dụng (`SecurityService`):** `PBKDF2-HMAC-SHA256` (100.000 vòng, muối ngẫu nhiên CSPRNG 16 byte, so sánh constant-time). Hỗ trợ PIN 6 số mặc định, mật khẩu chữ-số, và tự động nâng cấp ngầm PIN 4 số SHA-256 cũ mà không mất dữ liệu. Giãn cách thử sai tăng dần (`15/30/60/300s`), tuyệt đối không tự xóa ảnh.
- **Sao lưu mã hóa (`.jlbak`, `JLBAK002`) & Chia sẻ có mật khẩu (`.jotlook`, `JLCAP001`):** `PBKDF2-HMAC-SHA256` (100.000 vòng) + **`AES-GCM-256`** có thẻ xác thực toàn vẹn 16 byte (phát hiện sai mật khẩu hoặc thay đổi dù chỉ 1 bit, tách bạch rõ giữa mã hóa xác thực và checksum `SHA-256` từng file).
- **Bảo vệ chống Path Traversal & Zip Bomb:** Kiểm tra từng mục nén (`..`, `/`, trần số tệp & trần tổng dung lượng giải nén) trong thư mục tạm biệt lập trước khi chạm tới SQLite sống.
- **Làm sạch dữ liệu khi chia sẻ (`ShareRedactionOptions`):** Mặc định gỡ bỏ GPS, nhãn địa điểm, tên chủ thể và loại trừ mọi kỷ niệm đang niêm phong; hiển thị cảnh báo rõ khi xuất hình nền hoặc bản sao ra ngoài phạm vi khóa của ứng dụng.
- **Không lưu bí mật vào sao lưu:** Không bao giờ xuất PIN dạng rõ, muối/hash khóa thiết bị, cache hoặc tệp tạm.
