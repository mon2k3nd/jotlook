# JOTLOOK V5.0 — SOFT SKY & LIVING BUBBLES DESIGN SYSTEM

> **Nguồn chân lý duy nhất (Single Source of Truth):**
> - Tokens: [jotlook_tokens.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/core/design_system/jotlook_tokens.dart)
> - Theme: [jotlook_theme.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/core/theme/jotlook_theme.dart)
> - Living Bubble Graphics: [living_bubble_painter.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/core/graphics/living_bubble_painter.dart)
> - Components: [jotlook_components.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/core/design_system/jotlook_components.dart), [jotlook_widgets.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/core/widgets/jotlook_widgets.dart), [tactile_artifacts.dart](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/lib/core/widgets/tactile_artifacts.dart)

---

## 1. Tính cách sản phẩm & Bản sắc thị giác

**Soft Sky • Living Bubbles • Minimal Interaction:**
- Nhẹ nhàng, trong trẻo như buổi sáng đầy ánh sáng xuyên qua lớp kính mỏng và những giọt bong bóng xà phòng chứa kỷ niệm lơ lửng.
- **Loại bỏ hoàn toàn** giao diện đen tuyệt đối + đỏ cảnh báo ở các vùng tương tác chính. Màu đỏ (`#C94444` / `#E05252`) chỉ dành riêng cho ngữ nghĩa xóa vĩnh viễn (`destructive`) và báo lỗi nghiêm trọng.
- **Giữ nguyên 100% tài sản thương hiệu gốc** trong `assets/branding/` (`logo_master_transparent_4x.png`, `icon_dark_1024.png`, `icon_light_1024.png`, launcher icons Android/iOS); chỉ bổ sung cách hiển thị hài hòa với nền Sáng/Tối trong app và nền Splash Moonlight (`#111D2B`).

---

## 2. Hệ thống màu ngữ nghĩa (Sky Morning Default & Moonlight Dark)

| Token | Light Mode — Sky Morning *(Mặc định)* | Dark Mode — Moonlight | Mục đích |
|---|---|---|---|
| `background` | `#F5F9FC` | `#111D2B` | Nền toàn màn hình (không dùng đen tuyệt đối `#000000`) |
| `surface` | `#FFFFFF` | `#192A3C` | Sheet, khối tóm tắt, bề mặt phẳng không viền nặng |
| `surfaceElevated` | `#FFFFFF` | `#1F3347` | Bề mặt nổi nhẹ (segment đang chọn, dialog) |
| `surfaceSecondary` | `#EDF5FA` | `#23394D` | Ô tìm kiếm, track công tắc, vùng nhập phụ |
| `selectedSurface` | `#E4F2FC` | `#20364C` | Nút phụ, trạng thái chọn nhẹ (nút Camera, Today) |
| `brandPrimary` | `#A8D8FA` | `#A4D8FF` | Xanh bầu trời pastel chủ đạo |
| `brandAccent` | `#398BC8` | `#A4D8FF` | Icon kích hoạt, tiêu đề nhóm, switch bật |
| `brandAccentAccessible` | `#256FA8` *(WCAG AA ≥ 5.36:1 với `#FFFFFF`)* | `#2D79B6` *(WCAG AA ≥ 4.8:1 với `#FFFFFF`)* | Nền nút hành động chính (`JotlookButton primary`) |
| `accentForeground` | `#FFFFFF` | `#0E1C2A` | Chữ/icon trên nút chính đạt chuẩn tương phản AA |
| `textPrimary` | `#253849` | `#EDF5FC` | Chữ tiêu đề & nội dung chính |
| `textSecondary` | `#617587` | `#A4B7C9` | Chữ phụ, mô tả, dấu thời gian |
| `textMuted` | `#5A6E80` | `#8399AE` | Chú thích nhẹ vẫn đảm bảo đọc rõ |
| `hairline` | `#DCE8F2` | `#263B50` | Đường kẻ mảnh nội bộ danh sách (`0.6–0.75dp`) |
| `bubbleSky` | `#A8D8FA` | `#A4D8FF` | Viền khúc xạ Fresnel xanh trời |
| `bubbleLavender` | `#DEDFF8` | `#BDBFEF` | Phản quang tím oải hương dịu ở mép bong bóng |
| `bubbleMint` | `#C8EEE5` | `#9EDCD1` | Phản quang bạc hà nhẹ ở cung đối diện |
| `error` | `#C94444` | `#E05252` | Chỉ dùng cho thao tác xóa/cảnh báo lỗi |
| `paperEnvelope` | `#FBF8F1` | `#1A2939` | Phong bì giấy kem cho Thư thời gian (bỏ sáp đỏ) |

---

## 3. Ngôn ngữ Icon không viền (Borderless Icon System)

- Mọi nút icon thông thường (`Cài đặt`, `Flash`, `Quay lại`, `Đóng`, `Lịch`, `Tìm kiếm`, `Bộ lọc`, `Yêu thích`, `Chia sẻ`, `Thêm ⋯`, `Đổi camera`, `Mic`) chỉ hiển thị **glyph thuần** không bọc hình tròn, không viền `Border.all`, không bóng đổ trang trí.
- Vùng chạm tối thiểu luôn đạt **`≥ 48×48dp` (Android) / `≥ 44×44pt` (iOS)** thông qua `StrokeIconButton` với padding trong suốt.
- Chỉ dùng nền/khối cho icon khi có lý do công năng rõ ràng: **Bubble Shutter**, trạng thái đang chọn, nút hành động chính, xác nhận xóa, hoặc nút nổi trên nền ảnh phức tạp.

---

## 4. Living Iridescent Bubble System (`living_bubble_painter.dart`)

- **Kiến trúc vector thuần tối ưu GPU:** Sử dụng các cung Fresnel phân lớp (`bubbleSky`, `bubbleLavender`, `bubbleMint`, ánh ngọc trai trên-trái) vẽ trực tiếp bằng vector không dùng `MaskFilter.blur` và không stroke gradient shader nặng — vừa giữ màu ảnh thật ở trung tâm **100% nguyên bản**, vừa mượt và ổn định trên cả GPU tầm trung lẫn OpenGLES/SwiftShader.
- **Bubble Shutter (`BubbleShutterPainter`):** Nút chụp hình bong bóng trong mờ đặc trưng — lõi trắng ngọc trai dịu ở Light Mode & ánh trăng phát sáng ở Dark Mode, bao quanh bởi viền khúc xạ 3 sắc nhẹ và vệt sáng nhỏ góc dưới-phải.
- **Phản ứng sống động:** 9 giai đoạn kéo-tách metaball hữu cơ khi chụp, dao động màng thở nhẹ, va chạm đàn hồi giữa các bong bóng nổi và nghiêng nhẹ theo con quay hồi chuyển (`enableGyroscope`).

---

## 5. Typography, Spacing & Accessibility

- **Typography:** Font hệ thống hỗ trợ đầy đủ dấu tiếng Việt, `tabularFigures` (`jotlookNumericStyle`) cho giờ/ngày/dung lượng; hỗ trợ phóng chữ hệ thống lên tới **200% (`TextScaler.linear(2.0)`)** không tràn bố cục.
- **Spacing Scale (bội số 4):** `4 / 8 / 12 / 16 / 20 / 24 / 32 / 40 / 48`.
- **Border Radius:** `sm: 8`, `md: 12`, `lg: 16`, `xl: 24`, `full: pill/circle`.
- **Reduce Motion & TalkBack/VoiceOver:** Tôn trọng `MediaQuery.disableAnimations`, tự giảm chuyển động và cung cấp công tắc riêng trong `Cài đặt → Chuyển động & hiệu ứng`.
