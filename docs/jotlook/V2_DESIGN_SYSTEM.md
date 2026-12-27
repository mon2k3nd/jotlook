# JOTLOOK V2.0 — DESIGN SYSTEM & BRAND DNA (`V2_DESIGN_SYSTEM.md`)

> **Brand Slogan:** *"Every memory has its own shape."* · *"Mỗi ký ức đều có một hình dáng riêng."*

## 1. Phân tích Logo Gốc & Ngôn ngữ Thị giác
- **Tài nguyên chính thức (`assets/branding/logo_master_transparent_4x.png`):** Dải cong hình học trắng `#FFFFFF` tạo cảm giác dòng chảy mềm mại ôm lấy điểm nhấn chấm tròn đỏ `#FF2D22` trên nền than đen sâu `#08090D`.
- **Chuyển hóa thành ngôn ngữ V2:**
  - *Organic Droplet + Memory DNA*: Mỗi kỷ niệm mang một đường viền hữu cơ ổn định được tạo từ dữ liệu thật (ánh sáng, màu sắc, âm thanh, chuyển động) nhưng luôn nằm trong biên an toàn không cắt chủ thể.
  - *Photography-First Calm Editorial*: Ưu tiên ảnh thật, nền than sâu Dark `#08090D` và giấy sáng Light `#F6F7F9`, đường phân cách mảnh `0.75dp`, loại bỏ hoàn toàn emoji làm icon chức năng, dùng đồng nhất `lucide_icons_flutter`.

## 2. Token Semantic & Tiêu chuẩn Tiếp cận (WCAG 2.2 AA)
- **Dark:** `background=#08090D`, `surface=#14161C`, `surfaceElevated=#1C1F27`, `border=#30333D`, `textPrimary=#F8F9FA`, `textSecondary=#A8ADB7`, `textMuted=#747B89`, `brandAccent=#FF2D22`, `brandAccentAccessible=#D61F17` (tương phản chữ trắng `>= 5.2:1`).
- **Light:** `background=#F6F7F9`, `surface=#FFFFFF`, `surfaceSecondary=#F0F1F4`, `border=#E2E5EA`, `textPrimary=#101218`, `textSecondary=#505764`, `textMuted=#697180`.
- **Vùng chạm:** `>= 48dp` Android / `>= 44pt` iOS (`JotlookButton`, `StrokeIconButton`).
- **Dynamic Type:** Nới đến **200%** (`maxScaleFactor: 2.00` trong `lib/main.dart`).
- **Reduce Motion:** `JotlookMotion.resolve` tự rút chuyển động về tức thời, tắt con quay hồi chuyển Camera, tắt vật lý nặng trong Memory Ocean và cung cấp nút bấm 1 chạm thay mọi thao tác kéo/nhấn giữ (Mở niêm phong, Hợp nhất Memory Fusion).
