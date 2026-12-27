# JOTLOOK V2.0 — RELEASE & MONETIZATION PLAYBOOK (`V2_RELEASE.md`)

> Kế thừa toàn bộ bộ kiểm toán quyền, Privacy Policy VI/EN, Data Safety, App Privacy, Storyboard và Lịch 30 ngày từ [RELEASE.md](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/RELEASE.md), đồng thời cập nhật theo định hướng **V2.0 Local-First • Zero Backend • Pro Lifetime**.

## 1. Điều chỉnh Thương mại hóa V2.0 (Ưu tiên Trọn Đời — Không Ép Thuê Bao)
- **Gói Miễn phí mãi mãi (`Jotlook Free`):** Không tài khoản, không quảng cáo, lưu không giới hạn theo dung lượng thiết bị, Photo + LIVE 3s + 5s âm thanh, Memory DNA, 1 Không gian mặc định, Time Capsule cơ bản, Memory Ocean/Echo cơ bản, Signature Card, Recap cơ bản, xuất ảnh gốc, **Memory Protection & Sao lưu mã hóa `.jlbak`**, khóa PIN/sinh trắc học, nhận tệp `.jotlook`.
- **Gói Trả phí 1 lần (`Jotlook Pro Lifetime`):**
  - `jotlook_pro_lifetime_early`: **199.000 VNĐ** / **\$9.99** *(Ưu đãi sớm — giả định thử nghiệm)*
  - `jotlook_pro_lifetime`: **399.000 VNĐ** / **\$19.99** *(Tiêu chuẩn — giả định thử nghiệm)*
  - `jotlook_theme_pack_1`: **29.000 VNĐ** / **\$1.99** *(Gói giao diện tùy chọn)*
- **Bảo vệ người dùng & Giới hạn xác minh không Backend:**
  - Giá hiển thị thực tế khi phát hành bắt buộc lấy từ Google Play Billing / Apple StoreKit theo locale.
  - Vì kiến trúc 0 server, quyền mua gắn với tài khoản Google Play / Apple ID trên từng hệ điều hành (không hứa đồng bộ chéo Android ↔ iOS nếu chưa có hệ thống xác thực riêng).
  - Trong bản Release hiện tại (`AppConfig.enableIap = false`), nút mua **không bao giờ mở khóa Pro giả** (đã chứng minh qua T21 & T40).
  - Kỷ niệm đã tạo, sao lưu, khôi phục và xuất dữ liệu gốc **không bao giờ bị khóa** trong mọi trạng thái hoàn tiền hay hủy gói.

## 2. Cấu hình Liên kết Đuôi Tệp `.jotlook` Cho Phát Hành
- **Android (`AndroidManifest.xml`):** Đã thêm `intent-filter` nhận `*.jotlook` (`content://` và `file://`).
- **iOS (`Info.plist`):** Đã thêm `CFBundleDocumentTypes` và `UTExportedTypeDeclarations` (`com.phd.jotlook.capsule` → đuôi `.jotlook`) sẵn sàng cho AirDrop & iOS Files khi biên dịch trên macOS/Xcode.

## 3. Hạng mục Chờ Chủ Dự Án Phê Duyệt Trước Khi Xuất Bản (Không Tự Phát Hành)
1. Bổ sung thông tin pháp nhân, email hỗ trợ và URL Chính sách Quyền riêng tư công khai vào [RELEASE.md](file:///c:/Users/mon2k/OneDrive/Desktop/jotlook/docs/jotlook/RELEASE.md).
2. Cấu hình `android/key.properties` với keystore release riêng để đóng gói AAB (`flutter build appbundle --release`).
3. Biên dịch trên macOS + Xcode: thêm `JotlookAudioBridge.swift` vào *Compile Sources* và `PrivacyInfo.xcprivacy` vào *Copy Bundle Resources*, test trên iPhone & iPad thật.
4. Tạo Product IDs thật trên Play Console & App Store Connect khi quyết định bật `AppConfig.enableIap = true`.
