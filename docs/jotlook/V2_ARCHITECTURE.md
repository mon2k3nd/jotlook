# JOTLOOK V2.0 — SYSTEM ARCHITECTURE (`V2_ARCHITECTURE.md`)

> **Kiến trúc bất biến:** `LOCAL-FIRST` · `ZERO BACKEND` · `0 VNĐ/THÁNG` · `ON-DEVICE PROCESSING` · `PRIVACY BY DESIGN`

## 1. Sơ đồ Lớp Kiến trúc V2.0

```mermaid
flowchart TD
    EXPERIENCE["V2 Experience Layer (Camera, Time Window, Memory Ocean, Life Museum, Chains/Fusion, Sound Before Sight, Living Wallpaper, Capsule Studio, Memory Protection, Recap Studio)"]
    DNA["Brand Signature Core (MemoryDnaEngine · CIELAB ΔE · OrganicBlobSpec)"]
    INTEL["On-Device Intelligence & Discovery (MemoryEchoService · LocalIntelligenceService · PerformanceProfileService)"]
    POLICY["Central Access Policy (MemoryAccessPolicy Default-Deny · ShareRedactionOptions)"]
    DATA["Persistence & Interop (SQLite v7 · MomentRepo · SpaceRepo · ChainFusionRepo · BackupService Full/Incremental · JotlookCapsuleService .jotlook)"]
    STORAGE["Atomic Private App Storage (images/ · thumbs/ · audio/ · videos/ · widgets/)"]

    EXPERIENCE --> DNA
    EXPERIENCE --> INTEL
    EXPERIENCE --> POLICY
    INTEL --> POLICY
    EXPERIENCE --> DATA
    DATA --> POLICY
    DATA --> STORAGE
```

## 2. Phân tách Ranh giới Tệp Chuyển Đổi (Backup vs Capsule)
| Thuộc tính | Full / Incremental Backup (`.jlbak` / `.zip`) | Jotlook Capsule (`.jotlook`) |
|---|---|---|
| Mục đích | Sao lưu & chuyển toàn bộ kho dữ liệu cá nhân của chính chủ sở hữu | Chia sẻ có chọn lọc 1 nhóm kỷ niệm với người khác hoặc máy khác (Android ↔ iOS) |
| Nội dung bao gồm | Toàn bộ DB v7 (`moments`, `spaces`, `chains`, `fusions`, `reflections`), media, DNA, trạng thái niêm phong | Chỉ các kỷ niệm được chọn (đã mở khóa), media liên quan, Memory DNA, ghi chú đã chọn |
| GPS & EXIF nhạy cảm | Giữ nguyên bên trong `.jlbak` mã hóa | **Gỡ sạch mặc định** (`includeLocation = false`) |
| Kỷ niệm đang niêm phong | Có trong `.jlbak` (mã hóa AES-GCM-256), loại khỏi `.zip` thường | **Loại trừ hoàn toàn** qua `MemoryAccessPolicy` |
| Nhận diện tệp nhị phân | Magic `JLBAK002` + Salt 16B + Nonce 12B + GCM Tag 16B | Magic `JLCAP001` (nếu đặt mật khẩu) hoặc ZIP chuẩn có `capsule_manifest.json` |
| Liên kết hệ điều hành | Mở qua trình chọn tệp trong Cài đặt | Đăng ký đuôi `.jotlook` trong `AndroidManifest.xml` & `Info.plist` (`com.phd.jotlook.capsule`) |

## 3. Chiến lược Đảm bảo Không God Class & Không Trùng Lặp Logic
- Mọi quy tắc lọc quyền xem/xuất/phát/gợi ý đi qua **duy nhất** `MemoryAccessPolicy`.
- Mọi tính toán lịch dân sự / năm nhuận 29-02 đi qua **duy nhất** `JotlookSpace`.
- Mọi tính toán dấu vân tay giọt nước & khoảng cách màu CIELAB đi qua **duy nhất** `MemoryDnaEngine`.
- Mọi tính toán phân bổ tài nguyên theo thiết bị đi qua **duy nhất** `PerformanceProfileService`.
