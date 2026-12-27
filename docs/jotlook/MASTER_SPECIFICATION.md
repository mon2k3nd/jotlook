# JOTLOOK — UNIFIED MASTER SPECIFICATION (`MASTER_SPECIFICATION.md`)

> **Trạng thái:** Tài liệu Quy chuẩn Hợp nhất Chính thức (hợp nhất V1.0 + V2.0 + V3.0 theo **Jotlook Final Product Directive**).  
> **Quy tắc giải quyết mâu thuẫn:** Quyết định trong **Final Product Directive** có độ ưu tiên cao nhất, tiếp đến V3.0 → V2.0 → V1.0.

---

## 1. Bản sắc Sản phẩm Chính thức
- **Tên ứng dụng:** `Jotlook` (`com.phd.jotlook`)
- **Nhà phát triển:** `PHD Developer`
- **Danh mục:** Lifestyle / Photo & Video · **Định vị:** *Living Photo Journal*
- **Khẩu hiệu:** *"Every memory has its own shape."* / *"Mỗi ký ức đều có một hình dáng riêng."*
- **Ngôn ngữ thiết kế:** **Premium Organic Minimalism** (Obsidian Darkroom `#08090D` / Light Paper `#F6F7F9`, Brand Red `#FF2D22`, chữ rõ tiếng Việt/Anh, vùng chạm >= 48dp Android / 44pt iOS, WCAG 2.2 AA).
- **Nền tảng:** Android & iOS.
- **Kiến trúc bất biến:** `LOCAL-FIRST` · `ZERO BACKEND` · `0 VNĐ/THÁNG` · `NO MANDATORY ACCOUNT` · `NO ADS` · `NO TRACKING` · `ON-DEVICE PROCESSING` · `ORIGINAL MEDIA PRESERVATION`.

---

## 2. Tám Tính năng Chiến lược (8 Strategic Pillars)
1. **Memory DNA:** Dấu vân tay hình học hữu cơ xác định cho từng kỷ niệm (từ ID, màu chủ đạo, độ sáng, tương phản, bão hòa, RMS/centroid âm thanh, chuyển động, cảm xúc), đóng băng theo khung ngắm gốc và nhất quán trên mọi màn hình & bản sao lưu.
2. **Organic Camera:** Khung ngắm giọt nước sống, Photo, LIVE 3 giây, Audio 5 giây (giữ tương thích phát 4.5s cũ), Bubble Physics, Quick Notes, Time Window Ghost Overlay, Space Switcher.
3. **Memory Echo:** Hệ thống gợi nhớ cục bộ 6 chiều (Vị trí 150m kèm lọc sai số, Thời gian, Màu CIELAB, Âm thanh, Cảm xúc, Kỷ niệm/Mốc Space) kèm công tắc từng loại & ẩn/hiện lại.
4. **Jotlook Capsule (`.jotlook`):** Định dạng chia sẻ kỷ niệm chọn lọc Android ↔ iOS không cần server, tùy chọn mã hóa AES-GCM-256, mặc định gỡ sạch EXIF/GPS & loại ảnh niêm phong/vault.
5. **Cinematic Director:** Quy trình dựng phim tự động 15 bước trên thiết bị (10 mẫu, thời lượng `15s/30s/60s/90s/3m/5m/tùy chỉnh`, lọc trùng `dHash`, phân tích độ nét, nhịp âm thanh cục bộ, xem trước storyboard & xuất MP4/PDF).
6. **Memory Ocean:** Khám phá giọt ký ức 2D tương tác với zoom-out LOD clustering, đa chế độ lọc, kéo-thả hợp nhất giọt (Metaball Fusion) hoàn tác được.
7. **Memory Intelligence:** Tìm kiếm hai cấp hoàn toàn trên thiết bị — *Standard Mode* (tiếng Việt không dấu + tiếng Anh + phân tích truy vấn tự nhiên ngày/mùa/giờ/màu/địa điểm/media) và *Advanced Mode* (vector embedding 64 chiều + lập chỉ mục gia tăng có Resource Governor tự tạm dừng khi Camera/nhiệt/pin yếu).
8. **Memory Protection & Memory Vault:** Trung tâm bảo vệ dữ liệu P0 (sao lưu Full + Incremental mã hóa AES-GCM-256 `.jlbak`, xác minh SHA-256, khôi phục có rollback, kiểm tra chuỗi bản nền), Két Ký Ức ở cấp Space & từng kỷ niệm (quy tắc *chính sách chặt hơn thắng* khi dùng chung nhiều Space) và chuyển máy LAN ngoại tuyến.

---

## 3. Phân cấp Ưu tiên & Danh mục Tạm hoãn / Loại bỏ

| Mức độ | Phạm vi chính thức |
|---|---|
| **P0 — Nền tảng & Cốt lõi** | Toàn vẹn dữ liệu, SQLite Schema v8 phi phá hủy, lưu ảnh gốc nguyên vẹn, ghi nguyên tử, sao lưu mã hóa & khôi phục, Memory Protection, **Memory Vault**, Privacy Access Policy, Offline Compliance, Organic Camera, Memory DNA, Photo/LIVE 3s/Audio 5s, Bubble Physics, Persona Spaces, Notes/Mood/Tags, Calendar/Timeline/Library/Search, Time Capsule, Signature Card, Memory Echo, Memory Chains, Sound Before Sight, `.jotlook` Capsule, Basic Recap/Year in Real Color/Life Receipt, Basic Widgets, Dark/Light, VI/EN, Android/iOS. |
| **P1 — Nâng cao Chính thức** | Memory Ocean, Memory Fusion, Time Window, **Memory Intelligence**, **Cinematic Director**, **Memory Constellations**, **Memory Soundscape**, **Memory Fingerprint**, **Memory Evolution**, **Parallel Memories**, **Offline Device Transfer (LAN)**, Living Wallpaper, Memory Book PDF, Route Replay, Smart Recap, Advanced Widgets (+ Time Machine). |
| **P2 — Nghiên cứu & Tối ưu (có tắt + fallback)** | Living Depth Photos (2.5D parallax fallback), Semantic Image Search (fallback Standard Search), Studio Pro Document Editor (non-destructive layers + Undo/Redo + Autosave), Adaptive Resource Governor. |
| **DEFERRED (Tạm hoãn — không tiếp tục đầu tư)** | **Memory Galaxy 3D**, **Life Museum 3D**, **Memory Weather**, Full professional video editor, Complex 3D environments, Heavy particle simulations. *(Các bài test liên quan `T46–T47` được đánh dấu `DEFERRED`, tuyệt đối không đánh dấu `PASS`.)* |
| **EXCLUDED (Loại khỏi sản phẩm)** | Mandatory login, Jotlook backend, Paid AI API, Cloud DB/Storage của Jotlook, Internal social network, Real-time messaging, Ads, Mandatory subscription, User tracking. |

---

## 4. Kiến trúc Điều hướng 5 Đích Chính thức
1. **Today (Hôm nay):** Memory Echo, On This Day, nhắc Hộp Thời Gian, Daily Whisper, Kỷ niệm gần đây.
2. **Memories (Kỷ ức):** Calendar, Library (Desk), Timeline, Map, Favorites, Search.
3. **Camera (Chụp — Nút trung tâm & Màn hình mở mặc định):** Photo, LIVE 3s, Audio 5s, Memory DNA, Bubble Physics, Quick Notes, Time Window, Space Switcher.
4. **Explore (Khám phá):** Memory Ocean, Memory Chains, Memory Constellations, Intelligent Search, Soundscape, Memory Evolution, Parallel Memories, Time Machine.
5. **Studio (Sáng tạo):** Signature Card, Recap Studio (20 mẫu), Cinematic Director, Memory Book PDF, Living Wallpaper, Memory Fingerprint, Saved Projects.
- **Settings (Cài đặt):** Space Management, Memory Protection, Memory Vault, Backup & Restore, Offline LAN Transfer, Privacy, Security, Appearance, Language, Notifications, Storage, Performance, Jotlook Pro *(chỉ hiện khi bật IAP/debug)*, About (`PHD Developer`).

---

## 5. Mô hình Thương mại hóa Chính thức (2 Cấp)
- **Jotlook Free:** Luôn miễn phí và không bao giờ khóa: ảnh/video/âm thanh gốc, xuất ảnh gốc, sao lưu & khôi phục, quyền riêng tư & bảo mật cơ bản, Camera lõi, Nhật ký lõi, Memory DNA, Recap cơ bản.
- **Jotlook Pro Lifetime (Mua 1 lần trọn đời — KHÔNG ép thuê bao, KHÔNG quảng cáo, KHÔNG bán lẻ từng tính năng ở giai đoạn đầu):**
  - Giá giả định tham chiếu: Early Lifetime `199.000đ` / `\$9.99` · Standard Lifetime `399.000đ` / `\$19.99` · Future hypothesis `599.000đ` / `\$29.99`.
  - Trong bản phát hành thật, giá lấy trực tiếp từ Google Play Billing / Apple StoreKit (`AppConfig.enableIap` giữ `false` cho tới khi chủ dự án duyệt).
  - Mất/hết trạng thái Pro tuyệt đối không bao giờ khóa dữ liệu cá nhân của người dùng.
