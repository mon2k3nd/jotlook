# JOTLOOK — DESIGN SYSTEM & UX SPECIFICATION

> **Định hướng thẩm mỹ:** *Premium Minimalist Technology Interface* · **Cơ sở nhận diện:** Bộ logo chính thức `assets/branding/` (khối cong trắng + chấm tròn đỏ `#FF2D22` trên nền than đen `#08090D`).

---

## 1. Brand DNA & Quy tắc sử dụng Logo

- **Tài nguyên chính thức** (từ `Antigravity_AppIcon_Kit`, tuyệt đối không vẽ lại, không biến dạng, không đặt chữ trong icon):
  - `assets/branding/logo_master_transparent_4x.png` — dùng trong UI (Top Bar, Onboarding, Paywall, About, PDF Header).
  - Android Launcher + Adaptive (`mipmap-*/ic_launcher*.png`, `ic_launcher_foreground.png`, `ic_launcher_background.png`, `ic_launcher_monochrome.png`).
  - iOS App Store 1024×1024 opaque (`ios/Runner/Assets.xcassets/AppIcon.appiconset/`).
- **Tinh thần thị giác**: Khoảng thở rộng rãi, phân cấp thông tin sắc nét theo kiểu Swiss Typography, chuyển động có tiết chế lấy cảm hứng từ đường cong mượt của logo, **tuyệt đối không lạm dụng emoji làm icon chức năng**, không nhồi nhét gradient/neon/bóng đổ nặng.

---

## 2. Hệ thống màu Semantic & Tương phản WCAG 2.2 AA

File nguồn: [jotlook_tokens.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/core/design_system/jotlook_tokens.dart), [jotlook_theme.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/core/theme/jotlook_theme.dart)

| Semantic Token | Dark Theme (`Obsidian`) | Light Theme (`Paper`) | Mục đích & Chuẩn WCAG 2.2 AA |
|---|---|---|---|
| `background` | `#08090D` | `#F6F7F9` | Nền chính toàn ứng dụng |
| `surface` | `#14161C` | `#FFFFFF` | Card, thanh điều hướng, bottom sheet |
| `surfaceElevated` | `#1C1F27` | `#FFFFFF` | Trạng thái nổi / mục đang chọn |
| `surfaceSecondary` | `#242730` | `#F0F1F4` | Vùng phụ, icon badge, input nền |
| `hairline` / Border | `#30333D` | `#E2E5EA` | Đường phân cách 0.5–0.8dp |
| `textPrimary` | `#F8F9FA` | `#101218` | Tương phản > **16:1** trên nền chính |
| `textSecondary` | `#A8ADB7` | `#505764` | Tương phản > **6.5:1** (đạt AA >= 4.5:1) |
| `textMuted` | `#747B89` | `#697180` | Tương phản >= **4.5:1** trên nền chính |
| `brandAccent` | `#FF2D22` | `#FF2D22` | Điểm nhấn nhận diện, trạng thái active, chấm đỏ |
| `brandAccentAccessible` | `#D61F17` | `#D61F17` | Nền nút CTA chữ trắng `#FFFFFF` (**>= 5.2:1 AA**) |
| `success` / `warning` / `error` / `info` | `#22C55E` / `#F59E0B` / `#DC2626` / `#3B82F6` | Đồng bộ semantic | Không dùng màu đỏ thương hiệu thay toàn bộ màu trạng thái |

> Mọi cặp màu trên được kiểm thử tự động tỷ lệ độ chói (Relative Luminance) trong [design_system_test.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/test/design_system_test.dart).

---

## 3. Typography, Tiếng Việt & Dynamic Type (tới 200%)

- **Phông chữ**: Hệ thống font hiện đại ưu tiên hiển thị dấu tiếng Việt rõ nét không cắt xén, kèm `tabularFigures` (`JotlookTypography.numeric`) cho ngày giờ, tuổi, khoảng cách, dung lượng, số thứ tự chuyến đi `#01`.
- **Thang kích thước**: Display (40–48), H1 (32), H2 (24), H3 (20), Title (18), Body (14–16), Label (12–14), Caption (12).
- **Hỗ trợ cỡ chữ hệ thống (Dynamic Type / Font Scaling)**: `lib/main.dart` nới trần `textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 2.00)` (hỗ trợ đủ **200%** theo WCAG 2.2 & T19), không khóa cứng chiều cao hộp chữ gây tràn/mất dấu tiếng Việt.

---

## 4. Spacing, Radius, Iconography & Responsive Layout

- **Lưới cơ sở 4dp**: `4, 8, 12, 16, 20, 24, 32, 40, 48, 64, 80` (`JotlookSpacing`).
- **Bo góc nhất quán**: `XS=4`, `SM=8`, `MD=12`, `LG=16`, `XL=24`, `Full=999` (`JotlookRadius`).
- **Bộ icon thống nhất**: 100% `lucide_icons_flutter` cho toàn bộ icon chức năng; kích thước theo token (`sm=16`, `md=20`, `lg=24`).
- **Thích ứng đa màn hình (`JotlookLayoutInfo`)**:
  - **Phone (`< 600dp`)**: Bố cục 1 cột, điều hướng dưới / vuốt ngang, lưới 3 cột, padding ngang `16dp`.
  - **Tablet (`600–1023dp`, NavigationRail `>= 720dp`)**: Tự động chuyển thanh điều hướng sang `NavigationRail` bên trái, lưới 4 cột, giới hạn chiều rộng đọc tối đa `640dp` (`JotlookResponsiveBody`).
  - **Expanded / Desktop / Foldable (`>= 1024dp`)**: `NavigationRail`, lưới 5 cột, giới hạn chiều rộng nội dung `760dp`.

---

## 5. Motion, Haptics & Reduce Motion

- **Nhịp thời gian chuẩn (`JotlookMotion`)**:
  - Phản hồi tức thì: `90–120ms`
  - Vi tương tác: `120–180ms`
  - Chuyển đổi thành phần: `180–250ms`
  - Chuyển màn hình: `250–320ms`
- **Tôn trọng `Reduce Motion` (`MediaQuery.disableAnimationsOf`)**:
  - `JotlookMotion.resolve(context, duration)` tự rút về `Duration.zero` khi người dùng bật Giảm chuyển động.
  - Camera tự tắt hiệu ứng nghiêng con quay hồi chuyển (`_tiltNotifier` về `Offset.zero`) khi `Reduce Motion` bật.
  - Bản đồ Route Replay tự nhảy dứt khoát tới điểm dừng cuối khi `Reduce Motion` bật.
  - Hộp Thời Gian (Time Capsule) cung cấp **cả 2 cơ chế mở niêm phong**: nhấn giữ giàu cảm xúc (ritual) VÀ nút bấm 1 chạm **"Mở niêm phong ngay"** đạt chuẩn trợ năng thao tác 1 ngón/switch access!

---

## 6. Trải nghiệm người dùng cốt lõi (UX Journeys)

1. **Onboarding < 30 giây (`PersonaSetupScreen`)**:
   - Có ngay nút **"Bắt đầu ngay"** 1 chạm ở góc trên bên phải để vào thẳng Camera (không cưỡng ép điền form, không xin quyền vị trí/micro trước khi cần).
   - Hoặc chọn 1 trong 4 Không gian mẫu (Tâm hồn / Con nhỏ / Thú cưng / Du lịch) để tự thiết lập mốc thời gian & bộ Tag phù hợp.
2. **Camera Living Photo (`CameraHomeScreen`)**:
   - Chụp ảnh 1:1 hình giọt hữu cơ hoặc LIVE 3s; nhấn giữ để thu 4.5 giây âm thanh không gian; cấu hình tối đa `3` hoặc `5` bong bóng nổi.
3. **Thư viện, Dòng thời gian, Bản đồ & Studio (`CalendarHubScreen`, `DayTimelineScreen`, `RecapStudioView`)**:
   - Tìm kiếm tiếng Việt không dấu, lọc Yêu thích & 5 sắc thái Cảm xúc (`MomentMood`).
   - Chia sẻ thẻ kỷ niệm luôn hiển thị **Share Privacy Preview** với vị trí/GPS mặc định **TẮT**.
   - Công cụ chuyên sâu có logic thật 100%: **Then & Now** (kéo so sánh 2 thời điểm), **Sound of Life** (phát nối tiếp chuỗi âm thanh), **Time Capsule Letters Vault**, và xuất **Sách kỷ niệm PDF A4/A5 ngoại tuyến**.
