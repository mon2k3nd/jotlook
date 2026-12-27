# JOTLOOK — RELEASE, COMPLIANCE, STORE KIT & GTM PLAYBOOK

> **Phiên bản mục tiêu:** `1.0.0+1` · **Package / Bundle ID:** `com.phd.jotlook` · **Mục đích:** Tài liệu chuẩn bị phát hành thương mại đầy đủ cho Google Play Console & Apple App Store.
>
> **NGUYÊN TẮC BẮT BUỘC:** Tài liệu này KHÔNG tự ý phát hành ứng dụng, KHÔNG kích hoạt thanh toán thật (`AppConfig.enableIap = false`), KHÔNG bật quảng cáo (`enableAds = false`) hay thu thập dữ liệu người dùng. Mọi trường pháp lý còn thiếu được đánh dấu rõ `[CẦN CHỦ DỰ ÁN BỔ SUNG]`.

---

## 1. Kiểm toán Quyền Hệ Thống & Tuân thủ Cửa hàng (Permission Audit)

### 1.1 Android (`android/app/src/main/AndroidManifest.xml`)
- `android:allowBackup="false"` — Ngăn sao lưu tự động không kiểm soát ra Google Drive; người dùng kiểm soát hoàn toàn bằng `.jlbak` mã hóa AES-GCM-256 hoặc `.zip`.
- `CAMERA` (`required="false"`): Chụp khoảnh khắc 1:1 & LIVE 3s; chỉ xin khi mở Camera.
- `RECORD_AUDIO`: Thu 4.5s âm thanh không gian khi nhấn giữ hoặc ghi âm; chỉ xin theo yêu cầu người dùng.
- `ACCESS_COARSE_LOCATION` / `ACCESS_FINE_LOCATION`: Tùy chọn (`autoGpsTag = false` mặc định); chỉ xin khi bật gắn vị trí hoặc nhấn GPS.
- `READ_MEDIA_IMAGES` / `READ_EXTERNAL_STORAGE (maxSdkVersion=32)`: Chỉ dùng khi nhập ảnh cũ hoặc quét khôi phục `Pictures/Jotlook`.
- `INTERNET`: Chỉ dùng để tải tile bản đồ OpenStreetMap khi người dùng mở Bản đồ & không bật chế độ `mapOfflineOnly`. Không gửi bất kỳ dữ liệu cá nhân, ảnh, hay analytics nào ra mạng.
- `POST_NOTIFICATIONS` & `RECEIVE_BOOT_COMPLETED`: Nhắc chụp hằng ngày và thông báo mở niêm phong Hộp Thời Gian (tự khôi phục lịch sau khi khởi động lại máy).
- `USE_BIOMETRIC`: Mở khóa bằng vân tay / khuôn mặt khi bật Khóa ứng dụng.
- **Lưu ý Large Screen / Tablet Play Console:** `MainActivity` hiện đặt `android:screenOrientation="portrait"` để tối ưu khung ngắm Camera trên điện thoại; trước khi mở rộng chứng nhận Tablet/Foldable trên Play Store, cân nhắc chuyển `screenOrientation` về `unspecified` và khóa hướng theo khung ngắm trong màn Camera.

### 1.2 iOS (`ios/Runner/Info.plist` & `ios/Runner/PrivacyInfo.xcprivacy`)
- Đầy đủ 6 chuỗi giải thích quyền song ngữ VI/EN: `NSCameraUsageDescription`, `NSMicrophoneUsageDescription`, `NSPhotoLibraryUsageDescription`, `NSPhotoLibraryAddUsageDescription`, `NSLocationWhenInUseUsageDescription`, `NSFaceIDUsageDescription`.
- Deep Link URL Scheme: `jotlook://open` (`CFBundleURLTypes`).
- Hỗ trợ xoay đa hướng cho iPad (`UISupportedInterfaceOrientations~ipad`).
- **Apple Privacy Manifest (`PrivacyInfo.xcprivacy`)**:
  - `NSPrivacyTracking`: **`false`**
  - `NSPrivacyTrackingDomains`: **`[]`**
  - `NSPrivacyCollectedDataTypes`: **`[]`**
  - Required Reason APIs: `UserDefaults` (`CA92.1`), `FileTimestamp` (`C617.1`).
- **Trạng thái biên dịch iOS:** Toàn bộ cấu hình `Info.plist`, `PrivacyInfo.xcprivacy`, `AppDelegate.swift`, `JotlookAudioBridge.swift` đã viết trong repo, **chưa biên dịch Xcode** vì máy hiện tại là Windows (cần chạy trên macOS + Xcode trước khi nộp TestFlight).

---

## 2. Khai báo Data Safety (Google Play) & App Privacy (App Store)

| Hạng mục | Google Play Data Safety | Apple App Store Privacy Label |
|---|---|---|
| Thu thập dữ liệu cá nhân lên máy chủ? | **Không (No data collected)** | **Data Not Collected** |
| Chia sẻ dữ liệu với bên thứ ba? | **Không (No data shared)** | **Không** |
| Theo dõi xuyên ứng dụng (ATT)? | **Không** | **Không yêu cầu ATT prompt** |
| Quảng cáo / SDK phân tích bên thứ ba? | **Không có** | **Không có** |
| Dữ liệu nhạy cảm (ảnh, vị trí, micro) | Xử lý & lưu **100% cục bộ** trên máy; mã hóa sao lưu bằng **AES-GCM-256** (`.jlbak`) | Xử lý **100% on-device**; không gửi ra ngoài |
| Quyền xóa dữ liệu | Có trong ứng dụng: Thùng rác 30 ngày, Xóa vĩnh viễn, Xóa toàn bộ dữ liệu & Xóa bộ đếm chẩn đoán cục bộ | Đáp ứng đầy đủ yêu cầu quyền xóa của người dùng |

> **Lưu ý OpenStreetMap Tile:** Khi người dùng bật Bản đồ (và không bật chế độ Ngoại tuyến), thiết bị chỉ tải ảnh bản đồ tĩnh từ `tile.openstreetmap.org` (không đính kèm tài khoản hay tọa độ người dùng). Ứng dụng hiển thị ghi công bắt buộc `© OpenStreetMap contributors` và cho phép bật **Bản đồ ngoại tuyến (Tắt tải mạng)** 1 chạm.

---

## 3. Dự thảo Chính sách Quyền riêng tư (Privacy Policy Draft — VI & EN)

### Bản tiếng Việt (Dự thảo — Cần điền thông tin pháp nhân)
- **Đơn vị vận hành:** `[CẦN CHỦ DỰ ÁN BỔ SUNG: Tên cá nhân / Công ty]`
- **Email hỗ trợ & quyền riêng tư:** `[CẦN CHỦ DỰ ÁN BỔ SUNG: privacy@domain.com]`
- **URL Chính sách công khai:** `[CẦN CHỦ DỰ ÁN BỔ SUNG: https://domain.com/privacy]`
- **Ngày hiệu lực:** `[CẦN CHỦ DỰ ÁN BỔ SUNG]`
- **Cam kết cốt lõi:**
  1. Jotlook không yêu cầu tạo tài khoản và không vận hành máy chủ lưu trữ ảnh, video, âm thanh, ghi chú hay vị trí của bạn.
  2. Toàn bộ dữ liệu được lưu trong bộ nhớ riêng của ứng dụng trên thiết bị của bạn.
  3. Chẩn đoán chất lượng cục bộ (`LocalMetricsService`) chỉ lưu bộ đếm ẩn danh trên máy (không lưu ảnh, chữ, vị trí hay mã nhận diện) và có nút xóa bất kỳ lúc nào.
  4. Bạn có thể xuất toàn bộ dữ liệu dưới dạng tệp sao lưu mã hóa `.jlbak` (AES-GCM-256), `.zip`, PDF hoặc xóa vĩnh viễn toàn bộ dữ liệu trực tiếp trong Cài đặt.
  5. Khi bật chế độ xem Bản đồ trực tuyến, thiết bị tải mảnh bản đồ công khai từ OpenStreetMap; bạn có thể tắt hoàn toàn kết nối mạng bản đồ trong Cài đặt.

### English Version (Draft — Legal Placeholders Required)
- **Controller / Publisher:** `[OWNER TO FILL: Legal Name / Company]`
- **Support & Privacy Email:** `[OWNER TO FILL: privacy@domain.com]`
- **Public Privacy URL:** `[OWNER TO FILL: https://domain.com/privacy]`
- **Effective Date:** `[OWNER TO FILL]`
- **Core Commitments:** Jotlook operates 100% offline-first without user accounts, cloud photo ingestion, ads, or third-party tracking SDKs. All photos, 3s LIVE clips, ambient audio bites, captions, Time Capsules, and optional coordinates stay exclusively on your device unless you explicitly export or share them.

---

## 4. Bộ Tài sản Cửa hàng (Store Listing VI / EN + 2 Biến thể A/B)

### 4.1 Tiếng Việt (Google Play & App Store)
- **App Name (<= 30 ký tự):** `Jotlook: Nhật ký ảnh sống` *(25 ký tự)*
  - *Biến thể A/B 1:* `Jotlook — Ảnh & Hộp Thời Gian` *(29 ký tự)*
  - *Biến thể A/B 2:* `Jotlook: Nhật ký Ảnh & Âm thanh` *(31 -> rút gọn: `Jotlook: Ảnh, Tiếng & Ký ức`, 27 ký tự)*
- **Short Description / Subtitle (<= 80 ký tự Play / <= 30 ký tự iOS):**
  - *Play Short (76 ký tự):* `Lưu ảnh giọt hữu cơ, 4.5s âm thanh thật & Hộp Thời Gian. 100% ngoại tuyến.`
  - *iOS Subtitle (29 ký tự):* `Ảnh, Âm thanh & Hộp Thời Gian`
- **Full Description (Tóm tắt chuẩn Store):**
  - Nhấn mạnh 5 giá trị thật đã triển khai: (1) Ảnh giọt hữu cơ + LIVE 3s & 4.5 giây âm thanh không gian; (2) Đa Không gian độc lập (Góc lặng, Con nhỏ tính tuổi chuẩn từng tháng, Thú cưng phân biệt ngày sinh & Gotcha Day, Du lịch đánh số thứ tự); (3) Hộp Thời Gian khóa gửi tương lai & Kho thư riêng; (4) Then & Now, Sound of Life, Bản đồ ngoại tuyến & Sách kỷ niệm PDF A4/A5; (5) Quyền riêng tư tuyệt đối — không tài khoản, không quảng cáo, khóa PIN 6 số PBKDF2 & sao lưu mã hóa AES-GCM-256 (`.jlbak`).

### 4.2 English (International Store Listing)
- **App Name (<= 30 chars):** `Jotlook: Living Photo Journal` *(29 chars)*
  - *A/B Variant 1 (Master Spec Mục 15.4):* `Jotlook: Photo Diary` *(20 chars)* · Subtitle: `Capture Life, Keep Memories` *(27 chars)*
  - *A/B Variant 2:* `Jotlook — Photo & Time Capsule` *(30 chars)*
- **Short Description (Play <= 80 chars):** `Organic photos, 4.5s ambient sound & Time Capsules. 100% offline & private.` *(75 chars)*
- **iOS Subtitle (<= 30 chars):** `Photos, Sound & Time Capsules` *(29 chars)*
- **iOS Keywords (<= 100 chars):** `photo journal,private diary,time capsule,baby milestones,pet diary,offline journal,audio photo,recap` *(100 chars)*
- **App Review / Reviewer Notes:** Jotlook requires **no sign-in or demo account** — all data is created and stored 100% locally on device. Tap **"Bắt đầu ngay" / "Start Now"** on the initial screen to immediately capture or import a local photo, hold to capture 4.5s ambient sound, and inspect Calendar, Map, Recap, PDF export, and Settings. Store IAP is disabled (`enableIap = false`) in this build.

---

## 5. Kịch bản 6 Ảnh chụp màn hình Store & Video Preview 25 giây

### Storyboard 6 Screenshots (Dark Obsidian `#08090D` + Accent `#FF2D22`)
1. **Slide 1 — Living Photo Capture:** Khung ngắm giọt hữu cơ + nút chụp + bong bóng ảnh bay lên. Headline: *"Chụp 1 khoảnh khắc. Giữ lại cả âm thanh."* / *"Capture a frame. Keep the room's sound."*
2. **Slide 2 — Multi-Space Keepsake:** Chuyển đổi mượt giữa *Nhật ký của Sóc (1 tuổi 2 tháng)*, *Cún Mochi*, *Đà Lạt 2026*. Headline: *"Mỗi câu chuyện một không gian riêng."*
3. **Slide 3 — Time Capsule Letters Vault:** Thẻ niêm phong mờ sang trọng + ngày mở khóa + nút mở niêm phong. Headline: *"Gửi một lá thư cho chính mình 1 năm sau."*
4. **Slide 4 — Then & Now + Sound of Life:** Thanh trượt kéo so sánh ảnh cũ–mới & sóng âm thanh kỷ niệm. Headline: *"Nhìn thời gian lớn lên qua từng giọt ảnh."*
5. **Slide 5 — Calendar, Map & PDF Memory Book:** Bảng màu 365 ngày + Sách PDF A4 sẵn sàng in. Headline: *"Biến cả năm thành cuốn sách kỷ vật."*
6. **Slide 6 — Privacy & Offline Vault:** Khóa PIN 6 số + Sao lưu mã hóa `.jlbak` AES-256 + không tài khoản. Headline: *"100% ngoại tuyến. Chỉ thuộc về bạn."*

### Storyboard Video Preview (25 giây — Tỷ lệ 9:16)
- `0:00–0:04`: Mở app thẳng vào Camera giọt nước, chụp 1 bức ảnh cà phê sáng + giữ thu 4.5s tiếng mưa.
- `0:04–0:09`: Bong bóng ảnh tách mượt lên bầu trời, chạm thêm 1 dòng ghi chú ngắn + chọn cảm xúc *Bình yên*.
- `0:09–0:14`: Lật sang Không gian Bé yêu / Thú cưng, xem mốc tuổi chuẩn & kéo thanh trượt **Then & Now**.
- `0:14–0:19`: Mở **Hộp Thời Gian**, chạm mở niêm phong và nghe lại tiếng cười từ năm ngoái.
- `0:19–0:25`: Xuất **Sách kỷ niệm PDF**, chốt bằng logo trắng-đỏ Jotlook trên nền `#08090D` + dòng *"Private · Offline · Forever Yours."*

---

## 6. Lịch Nội dung 30 Ngày (TikTok / Reels / YouTube Shorts)

| Tuần | Mục tiêu | Chủ đề chi tiết (Ngắn gọn, thực chiến, không quảng cáo phản cảm) |
|---|---|---|
| **Tuần 1 (Ngày 1–7)** | Nhận diện & Tò mò (*Hook cảm xúc*) | N1: "Ảnh không có tiếng thì sau 5 năm bạn sẽ quên mất giọng nói hôm đó" · N2: Demo 4.5s âm thanh tiếng mưa trong ảnh · N3: Vì sao mình làm app nhật ký ảnh 0 tài khoản, 0 cloud · N4: Khung ảnh giọt hữu cơ vs lưới vuông nhàm chán · N5: Khóa 1 bức ảnh gửi chính mình năm sau · N6: Ghi lại tiếng cười đầu tiên của con không sợ mất · N7: Hỏi đáp về quyền riêng tư offline |
| **Tuần 2 (Ngày 8–14)** | Từng nhóm đối tượng (*Baby, Pet, Travel, Soul*) | N8: Không gian Bé yêu tự tính tuổi không lệch ngày nhuận · N9: Phân biệt Ngày sinh & Gotcha Day cho cún/mèo · N10: Kéo thanh trượt Then & Now mèo 2 tháng vs 2 tuổi · N11: Nhật ký chuyến đi đánh số #01 #02 + Bản đồ offline · N12: Góc Lặng cho người mệt mỏi với mạng xã hội · N13: Chụp 1 tấm mỗi ngày tạo Bảng Màu 365 ngày · N14: Sound of Life — nghe lại 1 tháng bằng âm thanh |
| **Tuần 3 (Ngày 15–21)** | Niềm tin & Kỹ thuật (*Privacy & Craft*) | N15: Chia sẻ ảnh nhưng tự động gỡ sạch GPS nhà riêng · N16: Sao lưu mã hóa `.jlbak` AES-256 giữ nguyên Hộp Thời Gian · N17: Xóa nhầm ảnh? Thùng rác 30 ngày cứu nguyên âm thanh · N18: Chế độ 100% tắt mạng vẫn xem danh sách địa điểm · N19: Xuất cuốn sách kỷ niệm PDF A4 tự in tặng gia đình · N20: Hỗ trợ chữ to 200% & Giảm chuyển động · N21: Khóa PIN 6 số không bao giờ tự xóa ảnh |
| **Tuần 4 (Ngày 22–30)** | Chuyển đổi & Cộng đồng (*Habit & Gift*) | N22: Thử thách 7 ngày 1 ảnh + 4.5s âm thanh · N23: Làm quà sinh nhật 1 tuổi bằng PDF Memory Book · N24: Một bức ảnh của con nhưng nằm gọn cả 2 Không gian không tốn gấp đôi bộ nhớ · N25: Màn hình mở niêm phong sau 30 ngày chờ đợi · N26: Tìm ảnh tiếng Việt không cần gõ dấu · N27: Chế độ Dark Obsidian vs Light Paper · N28: Behind-the-scenes xây dựng ứng dụng sống chậm · N29: Tổng hợp 30 ngày Bảng màu cuộc sống · N30: Lời mời tải bản trải nghiệm miễn phí trọn bộ tính năng lõi |

---

## 7. Bảng Giả định Doanh thu Minh bạch (Revenue Scenario Calculator)

> **CẢNH BÁO MINH BẠCH:** Bảng dưới đây là **công thức tính giả định (scenario model)** để chủ dự án tham chiếu đơn vị kinh tế, **KHÔNG PHẢI dự báo doanh thu cam kết**. Doanh thu thực tế phụ thuộc hoàn toàn vào lưu lượng tải, tỷ lệ chuyển đổi (CVR) và tỷ lệ giữ chân (retention).

### 7.1 Bảng kịch bản theo Công thức MAU (Mục 13)
Công thức: `Doanh thu quy đổi tháng (MRR net) = MAU × Tỷ lệ đang trả tiền × Giá quy đổi tháng × (1 − Phí cửa hàng)` — tách biệt hoàn toàn **Doanh thu định kỳ quy đổi tháng (Monthly + Annual/12)** và **Tiền thu một lần Lifetime** (không cộng trùng).

- **Giả định đơn giá quy đổi tháng:** Gói Năm `\$19.99 / 12 ≈ \$1.67/tháng` (tiền thu đầu kỳ `\$19.99`), Gói Tháng `\$2.99/tháng`, Gói Trọn đời `\$49.99` (ghi nhận 1 lần ở tháng mua).

| Kịch bản | MAU | Tỷ lệ đang trả định kỳ | Giá quy đổi tháng TB | MRR Net (phí **15%**) | MRR Net (phí **30%**) | Tiền thu Lifetime riêng (giả định 0.3% MAU mua mới/tháng, net 15%) |
|---|---:|---:|---:|---:|---:|---:|
| **Khởi đầu** | 2.000 | 2.0% (40 người) | \$2.00 | **\$68.00 / tháng** | **\$56.00 / tháng** | \$254.95 (6 giao dịch 1 lần) |
| **Ổn định** | 15.000 | 3.0% (450 người) | \$2.00 | **\$765.00 / tháng** | **\$630.00 / tháng** | \$1,912.12 (45 giao dịch 1 lần) |
| **Mở rộng** | 50.000 | 4.0% (2.000 người) | \$2.00 | **\$3,400.00 / tháng** | **\$2,800.00 / tháng** | \$6,373.73 (150 giao dịch 1 lần) |

### 7.2 Bảng kịch bản theo Phễu Cài mới hàng tháng (Install Funnel)
- **Đơn giá giả định tham chiếu (quốc tế / VN):** Monthly `\$2.99` (49k VND), Annual `\$19.99` (299k VND), Lifetime `\$49.99` (699k VND).
- **Cơ cấu giả định người mua trả phí:** 20% Monthly · 60% Annual · 20% Lifetime → **ARPPU năm 1 ước tính** = `0.20 × (2.99 × 4 tháng trung bình) + 0.60 × 19.99 + 0.20 × 49.99` ≈ **\$24.38 gross / người mua**.
- **Phí cửa hàng (App Store Small Business / Google Play 15% cho \$1M đầu tiên vs mức tiêu chuẩn 30%):**

| Kịch bản | Lượt cài mới / tháng | Tỷ lệ chuyển đổi Plus (CVR) | Khách trả phí mới / tháng | Gross / tháng (USD) | Net sau phí **15%** (USD) | Net sau phí **30%** (USD) |
|---|---:|---:|---:|---:|---:|---:|
| **Thận trọng (Indie khởi đầu)** | 1.000 | 1.5% | 15 | \$365.70 | **\$310.85** | **\$255.99** |
| **Cơ sở (Organic ổn định)** | 5.000 | 2.5% | 125 | \$3,047.50 | **\$2,590.38** | **\$2,133.25** |
| **Tăng trưởng (Viral Reels/TikTok)** | 20.000 | 3.5% | 700 | \$17,066.00 | **\$14,506.10** | **\$11,946.20** |

*Ghi chú: Chưa trừ thuế VAT/thuế thu nhập, tỷ lệ hoàn tiền (refund ~2–5%), hủy gói (churn) và chi phí marketing trả phí nếu có.*

---

## 8. Kịch bản Thử nghiệm Người dùng (5–8 người) & Thử nghiệm Cải tiến Tuần tự (Mục 14)

### 8.1 Kịch bản Usability Test (5–8 người/vòng — Không hướng dẫn trước thao tác)
- **Đối tượng ưu tiên:** Vòng 1: 18–30 tuổi thích nhật ký ảnh/sống chậm; Vòng 2: Phụ huynh trẻ, người nuôi thú cưng, người hay đi du lịch.
- **6 nhiệm vụ đo thời gian & điểm do dự (Think-aloud trên máy mẫu):**
  1. Mở app lần đầu và lưu 1 khoảnh khắc đầu tiên (mục tiêu nội bộ: trung vị `<= 30s`, tỷ lệ hoàn tất `>= 75%`).
  2. Chụp/nhập 1 ảnh kèm 4.5s âm thanh, sau đó tìm lại bằng từ khóa tiếng Việt không dấu và nghe lại tiếng.
  3. Chia sẻ Signature Card và kiểm tra xem vị trí/GPS có bị lộ không (mặc định phải TẮT).
  4. Niêm phong 1 khoảnh khắc thành Hộp Thời Gian, rồi mở Kho Thư để kiểm tra.
  5. Tạo bản sao lưu mã hóa `.jlbak` có mật khẩu, xóa 1 ảnh (kiểm tra Thùng rác 30 ngày), sau đó khôi phục từ `.jlbak`.
  6. Bật khóa PIN 6 số, khóa máy rồi mở lại qua sinh trắc học hoặc PIN.
- **Trạng thái chỉ số người dùng thực tế:** **Chưa đo được** (chưa triển khai nhóm thử nghiệm tự nguyện bên ngoài; không tự bịa số liệu D1/D7/D30 hay đánh giá sao).

### 8.2 Kế hoạch 3 Thử nghiệm A/B Tuần tự (Sequential Experiments)
| Thử nghiệm | Giả thuyết | Chỉ số chính | Điều kiện dừng (Guardrail) | Cách quay lui |
|---|---|---|---|---|
| **Exp 1 — Luồng mở đầu** | Vào thẳng Camera sau 1 chạm *"Bắt đầu ngay"* tăng tỷ lệ lưu ảnh đầu tiên trong 30s so với chọn Không gian đầy đủ | % người mới lưu ảnh đầu `<= 30s` | Crash tăng hoặc % lưu ảnh giảm `> 5%` | Đặt cờ `isInitialOnboarding` về luồng chọn Space |
| **Exp 2 — Gợi ý Recap sau 3 ảnh** | Gợi ý tạo Signature Card / Recap nhẹ nhàng đúng lúc đạt 3 ảnh tăng tỷ lệ quay lại ngày thứ 7 | Active Capture Days / 7 ngày | Tỷ lệ bỏ qua/đóng ngay `> 80%` | Tắt banner gợi ý Recap, giữ truy cập tự nhiên trong tab Recap |
| **Exp 3 — Thời điểm giới thiệu Plus** | Chỉ hiển thị giới thiệu Plus khi người dùng chạm tính năng nâng cao (Space thứ 2 / PDF Book), không hiện ở lần mở đầu | CVR tự nguyện & giữ nguyên D7 | D7 giảm `> 3%` hoặc khiếu nại UX | Giữ `AppConfig.enforcePlusGates = false` |

---

## 9. Quy trình Đóng gói & Phát hành Theo Giai đoạn (Staged Rollout Runbook)

### 8.1 Android (Play Console — Chỉ thực hiện khi chủ dự án cho phép)
1. Thiết lập `android/key.properties` và keystore release riêng (không commit lên git).
2. Chạy kiểm tra bắt buộc: `flutter analyze && flutter test`.
3. Đóng gói App Bundle: `flutter build appbundle --release` (hoặc APK kiểm thử nội bộ: `flutter build apk --release --split-per-abi`).
4. Triển khai từng bước: **Internal Testing** (3–5 ngày) → **Closed Beta** (nhóm phụ huynh/nuôi thú cưng/du lịch) → **Production Staged Rollout**: `5% → 20% → 50% → 100%`, theo dõi crash-free rate (`>= 99.5%`) & ANR (`< 0.3%`) qua Play Console Android Vitals.

### 8.2 iOS (macOS + Xcode — Chưa chạy trên máy Windows hiện tại)
1. Trên macOS: chạy `flutter pub get`, `cd ios && pod install`, mở `ios/Runner.xcworkspace`.
2. Xác minh Signing & Capabilities (`com.phd.jotlook`), thêm `JotlookAudioBridge.swift` vào target `Runner` nếu chưa liên kết trong `project.pbxproj`, kiểm tra `PrivacyInfo.xcprivacy` có trong *Copy Bundle Resources*.
3. Test vật lý trên iPhone & iPad thật (Camera, AVFoundation ghi/phát 4.5s, Face ID, App Switcher privacy blur, `jotlook://open` deep link, Dynamic Type 200%, Reduce Motion).
4. Archive → Upload **TestFlight** (Internal → External Beta) → Nộp App Review với tài khoản demo không cần đăng nhập (ghi chú rõ 100% offline-first) → bật **Phased Release (7 ngày)** trên App Store Connect.
