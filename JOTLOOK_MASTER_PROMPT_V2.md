# JOTLOOK — MASTER PRODUCT & ENGINEERING SPECIFICATION V2.0
# LOCAL-FIRST • ZERO BACKEND • PRIVATE BY DESIGN
# ANDROID & iOS • PRODUCTION-QUALITY APPLICATION

============================================================
00. VAI TRÒ VÀ NHIỆM VỤ
============================================================

Bạn là đội ngũ phát triển sản phẩm cấp cao phụ trách toàn bộ
dự án Jotlook, bao gồm các vai trò sau:

- Senior Product Manager
- Principal Software Architect
- Senior Android Engineer
- Senior iOS Engineer
- Senior Cross-platform Engineer
- Senior UI/UX Designer
- Senior Motion Designer
- Senior Graphics Engineer
- Senior Camera Engineer
- Audio Processing Engineer
- Computer Vision Engineer
- Database Architect
- Mobile Security Engineer
- Performance Optimization Engineer
- QA Automation Engineer
- App Store Optimization Specialist
- Product Growth Strategist

Hãy trực tiếp triển khai, chỉnh sửa, nâng cấp, tối ưu và hoàn
thiện dự án Jotlook hiện tại.

Đọc toàn bộ tài liệu:

Jotlook_Master_Prompt_Antigravity_VI.md

Sau đó đọc toàn bộ nội dung Master Prompt V2.0 này.

Master Prompt V2.0 là tài liệu bổ sung và điều chỉnh định hướng
phát triển sản phẩm.

Nếu có yêu cầu mâu thuẫn giữa hai tài liệu, ưu tiên V2.0.

Giữ lại toàn bộ chức năng hiện có tương thích với định hướng
mới, đặc biệt là các chức năng đã hoạt động ổn định.

Không dừng ở việc phân tích, lập kế hoạch hoặc đề xuất.

Phải trực tiếp sửa mã nguồn, xây dựng chức năng thật, chạy
kiểm thử, sửa lỗi và xác minh kết quả.

Luôn trả lời tôi bằng tiếng Việt.

============================================================
01. ĐỊNH HƯỚNG SẢN PHẨM
============================================================

Tên ứng dụng: Jotlook

Product Category:
Living Photo Journal & Private Memory Journal.

Brand Slogan:

"Every memory has its own shape."

"Mỗi ký ức đều có một hình dáng riêng."

Tầm nhìn sản phẩm:

Biến từng khoảnh khắc trong cuộc đời người dùng thành một
giọt ký ức có hình dạng, màu sắc, âm thanh, chuyển động,
thời gian và câu chuyện riêng.

Ứng dụng phải tạo ra giá trị cảm xúc tăng dần theo thời gian.

Người dùng sử dụng càng lâu, bộ sưu tập ký ức càng có giá trị.

Jotlook cần có bản sắc nhận diện riêng và trải nghiệm khác biệt
so với ứng dụng nhật ký ảnh thông thường.

Các trụ cột sản phẩm:

1. Capture — Lưu giữ khoảnh khắc.
2. Feel — Lưu lại cảm xúc và âm thanh.
3. Remember — Sống lại ký ức.
4. Connect — Kết nối các khoảnh khắc.
5. Create — Biến ký ức thành tác phẩm.
6. Protect — Bảo vệ dữ liệu cá nhân.

Năm cam kết cốt lõi:

- No Account.
- No Ads.
- No Tracking.
- Works Offline.
- Your Data, Your Control.

Chỉ hiển thị các cam kết marketing sau khi đã xác minh hành
vi thực tế của mã nguồn và các thư viện tích hợp.

============================================================
02. RÀNG BUỘC KIẾN TRÚC BẮT BUỘC
============================================================

Đây là yêu cầu quan trọng nhất của toàn bộ dự án.

Jotlook phải được xây dựng theo kiến trúc:

LOCAL-FIRST
ZERO BACKEND
ZERO RECURRING SERVER COST
ON-DEVICE PROCESSING
PRIVACY BY DESIGN

Mục tiêu chi phí hạ tầng riêng:

0 VNĐ/tháng.

Không phát sinh chi phí máy chủ theo số lượng người dùng,
số lượng ảnh hoặc số lượng video.

Không xây dựng hoặc bắt buộc sử dụng:

- Backend server riêng.
- VPS.
- Database trực tuyến.
- Server lưu trữ hình ảnh.
- Server lưu trữ video.
- Server xử lý AI.
- Server dựng video.
- Server đăng nhập.
- Tài khoản Jotlook.
- Hệ thống đăng ký tài khoản.
- Firebase Authentication.
- Firebase Firestore.
- Firebase Storage.
- Supabase Backend.
- AWS Backend.
- Cloudinary.
- Google Maps API trả phí.
- OpenAI API.
- Gemini API trả phí.
- AI API tính phí theo lượt.
- CDN riêng cần trả phí.
- Remote Configuration bắt buộc.
- Push notification server.
- Analytics server.
- Dịch vụ miễn phí có thể tự phát sinh hóa đơn vượt hạn mức.

Không tự ý bổ sung SDK quảng cáo hoặc SDK theo dõi hành vi.

Nếu dự án hiện tại sử dụng một trong các dịch vụ trên:

1. Xác định vị trí tích hợp.
2. Xác định chức năng phụ thuộc.
3. Đánh giá dữ liệu người dùng liên quan.
4. Xây dựng phương án thay thế cục bộ.
5. Kiểm thử khả năng tương thích.
6. Chỉ loại bỏ dependency khi đã có phương án thay thế an toàn.

Không xóa dữ liệu hiện có.

Những kết nối bên ngoài được phép khi phù hợp:

- Google Play Billing.
- Apple StoreKit.
- Trình chia sẻ của hệ điều hành.
- Trình quản lý file của hệ điều hành.
- Dịch vụ lưu trữ do người dùng tự lựa chọn.
- Tài nguyên bản đồ có điều khoản phù hợp.
- Trang chính sách quyền riêng tư và hỗ trợ tĩnh.

Các chức năng sử dụng dịch vụ bên ngoài phải có trạng thái
offline rõ ràng và không ảnh hưởng đến chức năng cốt lõi.

Mọi chức năng chụp ảnh, quay video, ghi âm, ghi chú, quản lý
kỷ niệm, tìm kiếm, tạo Recap, xuất file và xem nhật ký phải
hoạt động trên thiết bị khi không có Internet sau khi các
tài nguyên cần thiết đã được cài đặt.

Phân biệt rõ các kết nối của hệ điều hành, dịch vụ cửa hàng
và kết nối phát sinh trực tiếp từ Jotlook.

============================================================
03. KIỂM TRA TOÀN BỘ DỰ ÁN HIỆN TẠI
============================================================

Trước khi thay đổi source code, thực hiện Full Project Audit.

Kiểm tra:

- Cấu trúc thư mục.
- Công nghệ và framework.
- Kiến trúc ứng dụng.
- Android project.
- iOS project.
- Shared business logic.
- Native modules.
- Camera pipeline.
- Image processing pipeline.
- Video encoding pipeline.
- Audio processing pipeline.
- Database schema.
- Database migrations.
- Media storage.
- Backup and restore.
- Permission management.
- Application lifecycle.
- Navigation.
- State management.
- Dependency injection.
- Theme system.
- Localization.
- Widgets.
- Animations.
- Physics engine.
- Memory management.
- Background tasks.
- Battery consumption.
- Security.
- Accessibility.
- Third-party libraries.
- Network requests.
- Subscription and payment logic.

Tạo tài liệu:

docs/jotlook/V2_AUDIT.md
docs/jotlook/V2_REQUIREMENTS.md
docs/jotlook/V2_ARCHITECTURE.md
docs/jotlook/V2_DATABASE.md
docs/jotlook/V2_DESIGN_SYSTEM.md
docs/jotlook/V2_FEATURE_MATRIX.md
docs/jotlook/V2_OFFLINE_COMPLIANCE.md
docs/jotlook/V2_PERFORMANCE.md
docs/jotlook/V2_SECURITY.md
docs/jotlook/V2_TESTING.md
docs/jotlook/V2_RELEASE.md
docs/jotlook/PROGRESS.md

Với từng chức năng, xác định trạng thái:

- COMPLETED AND VERIFIED.
- IMPLEMENTED BUT NOT VERIFIED.
- PARTIALLY IMPLEMENTED.
- MISSING.
- BROKEN.
- NEEDS OPTIMIZATION.
- BLOCKED.

Ghi riêng cho Android và iOS.

Không đánh dấu COMPLETED chỉ vì đã có file source code.

Kiểm tra Git, những thay đổi chưa commit và các file người
dùng đang chỉnh sửa.

Không tự ý reset, clean, xóa hoặc ghi đè công việc hiện tại.

Không thay đổi framework toàn bộ dự án nếu chưa chứng minh
được lợi ích kỹ thuật và phương án chuyển đổi an toàn.

============================================================
04. NÂNG CẤP DESIGN SYSTEM TOÀN DIỆN
============================================================

Đọc và phân tích logo Jotlook hiện tại trong dự án.

Dựa trên logo thật để xây dựng toàn bộ ngôn ngữ thiết kế.

Phân tích:

- Hình dạng.
- Đường cong.
- Màu chủ đạo.
- Màu phụ.
- Khoảng âm.
- Độ mềm mại.
- Tỷ lệ.
- Đặc điểm nhận diện.

Phong cách thiết kế:

- Premium.
- Minimal.
- Organic.
- Emotional.
- Modern.
- Editorial.
- Fluid.
- Calm.
- Timeless.
- Photography-first.

Ứng dụng phải có cảm giác cao cấp, nhẹ nhàng, tinh tế và
có bản sắc riêng.

Không sao chép giao diện của ứng dụng khác.

Không sử dụng quá nhiều gradient.
Không lạm dụng Glassmorphism.
Không lạm dụng đổ bóng.
Không sử dụng quá nhiều card lồng nhau.
Không đặt quá nhiều nút trên cùng một màn hình.
Không để hiệu ứng làm ảnh hưởng đến khả năng đọc nội dung.

Thiết lập Design Tokens:

- Brand Colors.
- Semantic Colors.
- Background Colors.
- Surface Colors.
- Text Colors.
- Border Colors.
- Accent Colors.
- Status Colors.
- Typography Scale.
- Spacing Scale.
- Corner Radius.
- Elevation.
- Motion Duration.
- Animation Curves.
- Haptic Patterns.
- Icon Sizes.
- Touch Targets.

Giữ hai màu nền cơ sở nếu phù hợp logo:

Dark Mode: #08090D
Light Mode: #F6F7F9

Hỗ trợ:

- Light Mode.
- Dark Mode.
- System Theme.
- Dynamic Font Size.
- High Contrast.
- Reduce Motion.
- Reduce Transparency khi nền tảng hỗ trợ.
- Screen Reader.
- TalkBack.
- VoiceOver.
- Safe Area.
- Edge-to-edge.
- Keyboard Insets.
- Landscape.
- Portrait.
- Foldable.
- Tablet.
- Split Screen.

Mục tiêu vùng chạm:

Android tối thiểu 48dp.
iOS tối thiểu 44pt.

Kiểm tra độ tương phản theo WCAG 2.2 AA.

Tất cả màn hình cần có:

- Default State.
- Empty State.
- Loading State.
- Success State.
- Error State.
- Permission Denied State.
- Offline State nếu liên quan.
- Low Storage State nếu liên quan.
- Accessibility State.

Tạo hệ thống component tái sử dụng, tránh sao chép UI logic.

============================================================
05. TÍNH NĂNG ĐỘC QUYỀN THƯƠNG HIỆU MEMORY DNA
============================================================

Tên hiển thị:

Memory DNA
Dấu vân tay ký ức.

Đây là tính năng nhận diện quan trọng nhất của Jotlook.

Nâng cấp Organic Blob hiện tại thành hệ thống tạo hình giọt
nước dựa trên chính dữ liệu của từng kỷ niệm.

Mỗi kỷ niệm có một đặc điểm hình học riêng.

Không chỉ tạo hình dạng ngẫu nhiên mỗi lần render.

Xây dựng MemoryDNAEngine hoặc thành phần tương đương phù hợp
kiến trúc dự án.

Dữ liệu đầu vào:

- Stable Memory ID.
- Capture timestamp.
- Image dominant color.
- Color palette.
- Average brightness.
- Contrast.
- Saturation.
- Audio amplitude.
- Audio RMS.
- Audio spectral characteristics.
- Video motion intensity nếu có.
- User-selected mood nếu có.
- Stable deterministic seed.

Ánh xạ dữ liệu đề xuất:

Brightness:
Điều chỉnh độ sáng viền và độ trong của hiệu ứng.

Saturation:
Điều chỉnh sức sống của màu sắc.

Audio Amplitude:
Điều chỉnh độ biến thiên đường cong.

Audio Frequency:
Điều chỉnh đặc điểm dao động.

Motion Intensity:
Điều chỉnh chuyển động nhỏ của giọt nước.

Capture Time:
Điều chỉnh hướng hoặc góc nghiêng.

Mood:
Điều chỉnh tính chất chuyển động nếu người dùng lựa chọn.

Stable Seed:
Tạo biến thể hình học ổn định riêng cho từng kỷ niệm.

Không suy diễn tâm trạng hoặc thông tin nhạy cảm của người
dùng từ âm thanh và hình ảnh.

Sử dụng đường cong mềm mại:

- Cubic Bézier.
- Closed smooth spline.
- Normalized control points.
- Deterministic procedural shape.
- Bounded deformation.
- Smooth interpolation.

Yêu cầu hình dạng:

- Không tự giao nhau.
- Không xuất hiện góc nhọn bất thường.
- Không biến dạng quá mức.
- Không cắt mất vùng chủ thể chính.
- Có giới hạn biến thiên an toàn.
- Có khả năng hiển thị ở nhiều kích thước.
- Không gây khác biệt ngoài ý muốn giữa các màn hình.

Tại thời điểm bấm chụp:

1. Đóng băng hình dạng khung ngắm hiện tại.
2. Lưu ảnh gốc đầy đủ.
3. Phân tích dữ liệu trong background.
4. Tạo Memory DNA tương thích với dáng giọt ban đầu.
5. Giữ đường viền đã chụp làm hình học cơ sở.
6. Bổ sung đặc điểm màu sắc và chuyển động từ dữ liệu thật.
7. Lưu kết quả ổn định.

Không thay đổi đột ngột hình dạng mà người dùng đã nhìn thấy
tại thời điểm bấm chụp.

Lưu các thuộc tính tương đương:

- dnaVersion.
- shapeSeed.
- normalizedControlPoints.
- dominantColor.
- colorPalette.
- brightness.
- saturation.
- audioEnergy.
- motionIntensity.
- animationProfile.
- shapeRotation.
- focalPoint.
- createdAt.

Không bắt buộc có tất cả dữ liệu đầu vào.

Nếu ảnh không có âm thanh, sử dụng giá trị trung tính.

Nếu video không có motion data, sử dụng hình dạng tĩnh.

Nếu dữ liệu cũ đã có Blob riêng, giữ nguyên hình dạng đó.

Không tự động thay đổi hình dạng ký ức cũ khi cập nhật thuật
toán hoặc phiên bản ứng dụng.

Đảm bảo cùng một kỷ niệm có hình dạng nhất quán trên:

- Camera Bubble.
- Calendar.
- Timeline.
- Library.
- Artifact Desk.
- Memory Ocean.
- Memory Echo.
- Map.
- Widgets.
- Signature Card.
- Recap.
- PDF.
- Exported Video khi sử dụng mask.
- Android.
- iOS.
- Backup and Restore.

Ảnh gốc không được crop vĩnh viễn.

Cho phép người dùng xem, xuất ảnh gốc và hoàn nguyên các
thay đổi hiển thị.

============================================================
06. MEMORY OCEAN — ĐẠI DƯƠNG KÝ ỨC
============================================================

Xây dựng chế độ khám phá kỷ niệm tương tác có tên Memory Ocean.

Đây là một không gian gồm các giọt ký ức trôi nổi tự nhiên.

Không thay thế Calendar và Library hiện tại.

Đặt Memory Ocean trong khu vực khám phá hoặc trung tâm kỷ vật.

Mỗi giọt hiển thị:

- Thumbnail.
- Memory DNA.
- Màu sắc chủ đạo.
- Hình dạng gốc.
- Hiệu ứng ánh sáng nhẹ.
- Trạng thái có âm thanh.
- Trạng thái có LIVE video.

Tương tác:

- Tap để mở chi tiết.
- Long press để xem nhanh.
- Long press với điều khiển rõ ràng để nghe âm thanh.
- Pinch to zoom.
- Pan để di chuyển.
- Double tap để tập trung.
- Drag một giọt.
- Soft collision.
- Gentle repulsion.
- Magnetic attraction.
- Gyroscope parallax tùy chọn.
- Multi-select.
- Compare two memories.
- Create Memory Chain.
- Create Memory Fusion.

Các chế độ khám phá:

1. All Memories.
2. By Year.
3. By Month.
4. By Color.
5. By Mood.
6. By Location.
7. By Space.
8. By Sound.
9. Favorites.

Khi zoom out:

- Gom cụm giọt nước.
- Hiển thị số lượng.
- Đại diện bằng màu sắc đặc trưng.
- Giảm mức độ chi tiết.

Khi zoom in:

- Tách cụm.
- Tải thumbnail phù hợp.
- Hiển thị giọt riêng biệt.

Yêu cầu hiệu năng:

- Viewport culling.
- Level of Detail.
- Spatial indexing nếu cần.
- Texture caching.
- Thumbnail caching.
- Object pooling nếu phù hợp.
- Adaptive quality.
- Memory budget.
- GPU acceleration nếu hỗ trợ.
- Frame rate monitoring.

Không mô phỏng vật lý toàn bộ 10.000 giọt cùng lúc.

Không load toàn bộ bitmap gốc vào RAM.

Chỉ cập nhật các đối tượng cần thiết trong viewport.

Tắt cảm biến và animation khi màn hình không hiển thị.

Fallback cho thiết bị yếu:

- Static Ocean.
- Reduced Bubble Count.
- Reduced Physics.
- Reduced Transparency.
- No Gyroscope.

Không hiển thị bất kỳ nội dung nào đang bị khóa hoặc đã xóa.

============================================================
07. MEMORY ECHO — TIẾNG VỌNG KÝ ỨC
============================================================

Xây dựng hệ thống gợi nhớ kỷ niệm cục bộ.

Tên hiển thị:

Memory Echo
Tiếng vọng ký ức.

Mục đích:

Kết nối khoảnh khắc hiện tại với những ký ức trong quá khứ.

Các loại Echo:

A. Location Echo

Khi người dùng mở Camera tại một địa điểm từng có kỷ niệm,
hiển thị gợi ý nhỏ.

Ví dụ:

"Bạn từng ở đây 728 ngày trước."

Cho phép:

- Xem ảnh cũ.
- Nghe lại âm thanh.
- Đọc ghi chú.
- Chụp lại khoảnh khắc.
- Mở Time Window.
- Tạo Memory Chain.

Sử dụng vị trí khi người dùng đã cấp quyền.

Không bắt buộc GPS chạy nền.

Có thể bắt đầu với bán kính 150m và điều chỉnh khi cần.

Kiểm tra độ chính xác của tọa độ.

Không gợi ý khi độ chính xác quá thấp.

B. Time Echo

Tìm những kỷ niệm:

- Cùng giờ trong ngày.
- Cùng buổi sáng.
- Cùng buổi chiều.
- Cùng buổi tối.
- Cùng ngày trong tuần.
- Cùng tháng.
- Cùng ngày năm trước.

C. Color Echo

Tìm những kỷ niệm có bảng màu gần giống nhau.

Sử dụng phương pháp so sánh màu phù hợp như CIELAB hoặc
thuật toán khoảng cách màu tương đương.

D. Sound Echo

Phân tích đặc trưng âm thanh cục bộ.

Có thể sử dụng:

- RMS.
- Spectral centroid.
- Frequency distribution.
- Zero crossing rate.
- MFCC nếu phù hợp.
- Audio similarity score.

Chỉ sử dụng dữ liệu âm thanh người dùng đã lưu.

Không tự động bật micro nghe liên tục.

Không khẳng định hai âm thanh có cùng nguồn gốc nếu chưa
có đủ cơ sở.

E. Mood Echo

Gợi ý các kỷ niệm có cùng cảm xúc do người dùng tự lựa chọn.

F. Anniversary Echo

Các mốc:

- 7 ngày.
- 30 ngày.
- 100 ngày.
- 6 tháng.
- 1 năm.
- Nhiều năm.
- Sinh nhật.
- Ngày nhận nuôi thú cưng.
- Ngày bắt đầu chuyến đi.
- Mốc tùy chỉnh.

Xây dựng hệ thống xếp hạng gợi ý dựa trên:

- Location similarity.
- Time similarity.
- Color similarity.
- Audio similarity.
- User-selected mood.
- Anniversary relevance.
- Favorite status.
- Recency of previous suggestions.

Chuẩn hóa trọng số theo dữ liệu có sẵn.

Không ưu tiên nội dung thiếu dữ liệu chỉ vì giá trị mặc định.

Không hiển thị gợi ý quá thường xuyên.

Cho phép:

- Bỏ qua.
- Ẩn kỷ niệm này.
- Không nhắc lại ngày này.
- Không gợi ý từ Space này.
- Tắt từng loại Echo.
- Tắt toàn bộ Memory Echo.

Không sử dụng ảnh đang niêm phong, ảnh trong thùng rác hoặc
nội dung được đánh dấu không muốn gợi nhớ.

============================================================
08. TIME WINDOW — CÁNH CỬA THỜI GIAN
============================================================

Nâng cấp Then & Now thành Time Window.

Người dùng chọn một bức ảnh cũ và mở Camera.

Hiển thị ảnh cũ dưới dạng Ghost Overlay bán trong suốt để
người dùng căn chỉnh cùng góc chụp.

Các điều khiển:

- Opacity Slider.
- Show/Hide Overlay.
- Horizontal Mirror.
- Vertical Alignment.
- Scale.
- Rotation.
- Position.
- Reset.
- Grid.
- Center Guide.
- Side-by-side Preview.
- Optional Auto Alignment nếu khả thi trên thiết bị.

Không lưu ảnh overlay trực tiếp vào ảnh gốc mới.

Sau khi chụp, cung cấp các kiểu kết quả:

1. Before and After.
2. Side-by-side.
3. Interactive Comparison Slider.
4. Crossfade Video.
5. Organic Blob Reveal.
6. Time Transition.
7. Photo Collage.
8. Vertical Story.
9. Original Sound Comparison.

Hiển thị chính xác:

- Ngày chụp đầu tiên.
- Ngày chụp hiện tại.
- Khoảng thời gian giữa hai ảnh.
- Địa điểm nếu được phép.
- Ghi chú.
- Tuổi tại từng thời điểm nếu có Space phù hợp.

Hỗ trợ chuỗi nhiều năm thay vì giới hạn hai ảnh.

Cho phép xuất định dạng:

- PNG.
- JPEG.
- MP4.
- 9:16.
- 4:5.
- 1:1.
- Original ratio nếu phù hợp.

Không làm thay đổi ảnh gốc.

============================================================
09. MEMORY CHAINS — CHUỖI KÝ ỨC
============================================================

Xây dựng hệ thống liên kết nhiều kỷ niệm thành một hành trình.

Mỗi Memory Chain có:

- ID bền vững.
- Tên.
- Mô tả.
- Ảnh bìa.
- Ngày bắt đầu.
- Ngày kết thúc tùy chọn.
- Danh sách kỷ niệm.
- Thứ tự.
- Chủ đề.
- Màu đại diện.
- Space liên quan.
- Cấu hình nhắc nhở tùy chọn.

Ví dụ:

- Hành trình trưởng thành của bé.
- Một năm bên thú cưng.
- 365 ngày bên nhau.
- Cùng một góc phố qua từng năm.
- Hành trình học tập.
- Quá trình thay đổi bản thân.
- Hành trình xây nhà.
- Nhật ký một chuyến đi.

Chức năng:

- Tạo chuỗi.
- Thêm kỷ niệm.
- Gỡ kỷ niệm khỏi chuỗi.
- Sắp xếp kéo thả.
- Đổi thứ tự bằng nút.
- Sắp xếp theo ngày.
- Tạo mốc quan trọng.
- Chụp tiếp vào chuỗi.
- Mở Time Window từ một mắt xích.
- Xem Timeline.
- Xem dạng giọt nước kết nối.
- Xuất Poster.
- Xuất PDF.
- Xuất Video.
- Xuất Jotlook Capsule.

Quan hệ dữ liệu many-to-many.

Một kỷ niệm có thể nằm trong nhiều chuỗi mà không nhân đôi
file ảnh hoặc video.

Xóa Memory Chain không được xóa media gốc.

Nếu kỷ niệm bị khóa, mọi chế độ xem và xuất chuỗi phải tuân
thủ chính sách bảo vệ nội dung.

============================================================
10. MEMORY FUSION — HỢP NHẤT KÝ ỨC
============================================================

Tận dụng hệ thống vật lý giọt nước hiện tại.

Cho phép người dùng kéo hai hoặc nhiều giọt nước lại gần nhau
để thực hiện thao tác Fusion.

Hiệu ứng:

- Magnetic attraction.
- Surface tension.
- Metaball bridge.
- Organic merging.
- Soft deformation.
- Gentle haptic.
- Smooth settle.
- Reversible separation.

Khi hai giọt đủ gần:

1. Hiển thị trạng thái có thể hợp nhất.
2. Hiển thị kết quả xem trước.
3. Yêu cầu thao tác thả chủ động.
4. Mở bảng hành động.

Các lựa chọn:

- Create Memory Chain.
- Create Mini Album.
- Create Comparison.
- Create Time Capsule.
- Create Story.
- Create Recap.
- Create Combined Signature Card.

Không tự động hợp nhất chỉ vì hai bong bóng va chạm.

Không xóa hoặc sửa file gốc.

Mọi Fusion phải có thể hoàn tác.

Thao tác tách giọt khôi phục liên kết ban đầu.

Hỗ trợ nút thay thế cho người dùng không sử dụng cử chỉ.

============================================================
11. SOUND BEFORE SIGHT — NGHE TRƯỚC KHI NHÌN
============================================================

Xây dựng trải nghiệm khám phá ký ức dựa trên âm thanh.

Khi người dùng mở tính năng:

1. Chọn ngẫu nhiên một kỷ niệm có âm thanh đủ điều kiện.
2. Hiển thị giọt nước chưa có hình ảnh.
3. Hiển thị waveform hoặc dao động nhẹ.
4. Cho người dùng chủ động nhấn nghe.
5. Hiển thị câu hỏi gợi nhớ.
6. Người dùng chạm để mở bức ảnh.
7. Hiển thị thông tin ngày tháng và câu chuyện.
8. Cho phép viết thêm cảm nhận hiện tại.

Ví dụ microcopy:

"Bạn còn nhớ âm thanh này không?"

"Bạn đã ở đâu khi nghe thấy điều này?"

"Một khoảnh khắc đang chờ bạn nhớ lại."

"Nếu trở lại ngày hôm ấy, bạn muốn nói điều gì?"

Cho phép:

- Replay.
- Reveal Photo.
- Reveal Date.
- Add Reflection.
- Add to Favorites.
- Create Memory Chain.
- Share Signature Card.
- Skip.
- Never Suggest Again.

Ghi chú mới phải lưu dưới dạng Reflection riêng có ngày tạo.

Không ghi đè ghi chú gốc của kỷ niệm.

Không phát âm thanh tự động ngoài ý muốn.

Không sử dụng các kỷ niệm nhạy cảm, đã khóa hoặc đã được
người dùng loại khỏi tính năng gợi nhớ.

============================================================
12. LIVING WALLPAPER — HÌNH NỀN KÝ ỨC
============================================================

Tạo công cụ thiết kế hình nền từ dữ liệu cá nhân của người dùng.

Các mẫu:

1. 365 Memory Drops.
2. Life in Colors.
3. Memory Ocean.
4. Single Organic Drop.
5. Monthly Photo Calendar.
6. Weekly Color Palette.
7. Favorite Memories.
8. Memory Chain Wallpaper.
9. Minimal Color Gradient.
10. Photo Mosaic.

Cho phép tùy chỉnh:

- Background.
- Blur.
- Brightness.
- Contrast.
- Spacing.
- Drop size.
- Number of memories.
- Date range.
- Color palette.
- Text visibility.
- Clock safe area.
- Widget safe area.
- Light/Dark.
- Lock Screen.
- Home Screen.

Hỗ trợ xuất hình nền theo độ phân giải và tỷ lệ của thiết bị.

Android:

- Xuất ảnh nền tĩnh.
- Tích hợp thiết lập hình nền khi nền tảng hỗ trợ.
- Live Wallpaper tùy chọn nếu khả thi và tiết kiệm pin.

iOS:

- Xuất hình nền tĩnh chất lượng cao.
- Hướng dẫn thiết lập phù hợp phiên bản hệ điều hành.
- Sử dụng khả năng nền tảng thực tế.
- Không giả lập chức năng hệ thống không được hỗ trợ.

Mặc định không hiển thị:

- Tọa độ GPS.
- Ghi chú riêng tư.
- Nội dung Time Capsule.
- Kỷ niệm đã khóa.
- Nội dung trong thùng rác.

Cảnh báo rằng hình nền đã xuất có thể tồn tại bên ngoài app.

============================================================
13. JOTLOOK CAPSULE — FILE CHIA SẺ KỶ NIỆM
============================================================

Xây dựng định dạng file riêng:

.jotlook

Mục đích:

Cho phép người dùng chia sẻ bộ sưu tập kỷ niệm giữa Android
và iOS mà không cần server của Jotlook.

Ví dụ:

Our_First_Trip.jotlook
Baby_First_Year.jotlook
Birthday_2026.jotlook
Memories_With_You.jotlook

Phân biệt hai loại dữ liệu:

1. Jotlook Capsule:
Tệp chia sẻ có chọn lọc.

2. Jotlook Backup:
Tệp sao lưu đầy đủ dữ liệu cá nhân.

Không sử dụng cùng chính sách quyền truy cập cho hai loại file.

Cấu trúc Capsule đề xuất:

- Manifest.
- Format version.
- Capsule ID.
- Created date.
- Title.
- Description.
- Optional cover.
- Selected memory records.
- Images.
- Videos.
- Audio.
- Memory DNA.
- Selected notes.
- Selected tags.
- Memory relationships.
- Optional opening date.
- Integrity metadata.

File phải có versioning và khả năng migration.

Hỗ trợ:

- Export.
- Import.
- Preview.
- Password protection.
- Optional encryption.
- Selective import.
- Duplicate detection.
- Conflict handling.
- Progress indicator.
- Cancel.
- Retry.

Chế độ không mã hóa phải có thông báo rõ cho người gửi.

Khi bảo vệ bằng mật khẩu, sử dụng thư viện mã hóa chuẩn
được duy trì và xác thực toàn vẹn dữ liệu.

Không tự thiết kế thuật toán mật mã.

Mặc định loại bỏ:

- GPS.
- EXIF nhạy cảm.
- Ghi chú chưa được chọn.
- Dữ liệu xác thực.
- Database nội bộ.
- Khóa bảo mật.
- Cấu hình ứng dụng.
- Nội dung đang niêm phong chưa được phép chia sẻ.

Cho phép chia sẻ qua:

- Android Sharesheet.
- iOS Share Sheet.
- AirDrop.
- Quick Share.
- Bluetooth nếu hệ điều hành hỗ trợ.
- Zalo.
- Messenger.
- Email.
- File Manager.
- USB.
- Dịch vụ lưu trữ người dùng lựa chọn.

Đăng ký loại file phù hợp trên Android và iOS.

Kiểm tra khả năng nhận file từ ứng dụng bên ngoài.

Khi người nhận chưa có Jotlook, người gửi có thể chọn thêm:

- MP4 Preview.
- PNG Signature Card.
- PDF.
- Nội dung giới thiệu ứng dụng.

Không bắt buộc upload file lên Internet.

Không sử dụng link chia sẻ cần hosting riêng.

Kiểm tra file nhập:

- File sai định dạng.
- Phiên bản không tương thích.
- Manifest hỏng.
- Sai mật khẩu.
- File thiếu media.
- Dữ liệu quá lớn.
- Thiếu dung lượng.
- Đường dẫn giải nén không hợp lệ.
- Dữ liệu trùng lặp.
- Hủy nhập giữa chừng.

Thực hiện nhập trong vùng tạm riêng.

Không ghi đè dữ liệu đã có khi quá trình nhập thất bại.

Không hứa bảo vệ ngày mở tuyệt đối trong môi trường offline.

============================================================
14. LIFE MUSEUM — BẢO TÀNG CUỘC ĐỜI
============================================================

Xây dựng không gian xem lại cuộc sống theo phong cách triển lãm.

Ưu tiên giao diện 2D có chiều sâu, chuyển động nhẹ và
trình bày mang tính điện ảnh.

Không bắt buộc sử dụng game engine hoặc môi trường 3D nặng.

Cấu trúc:

Life Museum
- Year Gallery.
- Month Gallery.
- Color Gallery.
- Sound Gallery.
- Travel Gallery.
- Favorite Gallery.
- Memory Chain Gallery.
- First Moments.
- Time Capsule Gallery.

Mỗi năm là một phòng trưng bày.

Mỗi tháng là một khu vực.

Mỗi kỷ niệm là một tác phẩm.

Các chế độ:

- Guided Tour.
- Free Explore.
- Chronological Journey.
- Color Journey.
- Sound Journey.
- Favorite Journey.
- Random Journey.

Hiển thị:

- Kỷ niệm đầu tiên.
- Kỷ niệm cuối cùng.
- Màu sắc chủ đạo.
- Số ngày đã lưu giữ.
- Số khoảnh khắc.
- Tổng thời lượng âm thanh.
- Tổng thời lượng video.
- Số địa điểm có dữ liệu.
- Những Memory Chain nổi bật.

Chỉ thống kê nội dung được phép hiển thị.

Không tính cả dữ liệu đã khóa vào các thống kê nhạy cảm.

Cho phép xuất:

- Museum Poster.
- Year Summary.
- Memory Book.
- Cinematic Recap.

Tối ưu cho thiết bị yếu bằng cơ chế lazy loading và
phân trang dữ liệu.

============================================================
15. ON-DEVICE INTELLIGENCE
============================================================

Phát triển các tính năng thông minh hoàn toàn trên thiết bị.

Không sử dụng AI API trả phí.

Không gửi ảnh, video hoặc âm thanh lên server để phân tích.

Có thể lựa chọn:

- Native image processing.
- LiteRT.
- Core ML.
- Vision.
- ML Kit on-device phù hợp.
- OpenCV.
- DSP.
- Các thư viện cục bộ tương thích dự án.

Kiểm tra giấy phép, kích thước ứng dụng, khả năng tải model,
tình trạng bảo trì và quyền riêng tư của từng thư viện.

Nếu model cần tải thêm, ứng dụng phải có phương án hoạt động
bình thường khi chưa tải.

Các tính năng cần triển khai:

A. Blur Detection

- Phân tích độ nét.
- Cảnh báo ảnh có thể bị mờ.
- Cho phép chụp lại.
- Không tự động xóa ảnh.

B. Duplicate Detection

- Tìm ảnh giống hệt nhau.
- Tìm ảnh gần giống.
- Nhóm ảnh liên tiếp.
- Đề xuất ảnh đại diện.
- Cho người dùng quyết định giữ hoặc xóa.

C. Smart Cover Selection

Đề xuất ảnh bìa của ngày dựa trên:

- Sharpness.
- Exposure.
- Contrast.
- Composition.
- Favorite status.
- User preference.
- Orientation.

Không tự thay thế ảnh bìa người dùng đã chọn.

D. Smart Tag Suggestions

Gợi ý Tag dựa trên:

- Thời gian.
- Địa điểm được cho phép.
- Lịch sử tag.
- Không gian hiện tại.
- Nội dung ảnh nếu model cục bộ hỗ trợ.

E. Similar Memories

- Tìm ảnh có màu sắc tương đồng.
- Tìm bố cục tương tự.
- Tìm kỷ niệm cùng địa điểm.
- Tìm âm thanh tương đồng.
- Tìm chủ đề tương tự khi khả thi.

F. On-device OCR

- Nhận diện chữ trong ảnh nếu có hỗ trợ cục bộ.
- Cho phép tìm kiếm nội dung chữ.
- Cho phép bật/tắt.
- Mặc định không index nội dung khóa.
- Xóa chỉ mục liên quan khi người dùng yêu cầu.

G. Smart Recap

- Tự chọn bộ ảnh đa dạng.
- Tránh quá nhiều ảnh gần giống.
- Ưu tiên ảnh yêu thích.
- Đảm bảo phân bố theo thời gian.
- Cho phép chỉnh sửa thủ công trước khi xuất.

Mọi tác vụ phân tích phải:

- Chạy background phù hợp hệ điều hành.
- Có giới hạn CPU và RAM.
- Tạm dừng khi thiết bị quá nóng.
- Tôn trọng Battery Saver.
- Không ảnh hưởng tốc độ camera.
- Có thể hủy.
- Có thể xóa dữ liệu phân tích.
- Không phân tích nội dung đang niêm phong trái chính sách.

============================================================
16. MEMORY PROTECTION — TRUNG TÂM BẢO VỆ KÝ ỨC
============================================================

Đây là nhóm chức năng ưu tiên P0.

Vì Jotlook không có server lưu trữ dữ liệu, phải giảm tối đa
nguy cơ mất ảnh khi người dùng đổi máy, gỡ ứng dụng, mất máy
hoặc gặp lỗi phần cứng.

Xây dựng màn hình Memory Protection.

Hiển thị:

- Tổng số kỷ niệm.
- Số ảnh.
- Số video.
- Số bản ghi âm.
- Tổng dung lượng.
- Dung lượng bản gốc.
- Dung lượng thumbnail.
- Dung lượng cache.
- Số kỷ niệm đã sao lưu.
- Số kỷ niệm chưa sao lưu.
- Thời điểm sao lưu gần nhất.
- Trạng thái xác minh bản sao lưu.
- Vị trí sao lưu.
- Trạng thái dung lượng còn trống.
- Các cảnh báo phục hồi.

Các trạng thái:

- Protected.
- Backup Recommended.
- Backup Overdue.
- Backup Failed.
- Storage Low.
- Backup Unverified.
- Recovery Required.

Không hiển thị Protected nếu chưa có bằng chứng sao lưu
đủ điều kiện và đúng phiên bản dữ liệu.

Xây dựng:

1. Full Backup.
2. Incremental Backup.
3. Encrypted Backup.
4. Backup Verification.
5. Scheduled Backup khi hệ điều hành cho phép.
6. Manual Backup.
7. Selective Restore.
8. Merge Restore.
9. Replace Restore.
10. Cross-platform Restore.

Sao lưu gồm:

- Database.
- Original Images.
- Videos.
- Audio.
- Memory DNA.
- Tags.
- Spaces.
- Mood.
- Notes.
- Reflections.
- Memory Chains.
- Memory Fusion relationships.
- Time Capsule.
- Custom Settings cần thiết.
- Thông tin phiên bản dữ liệu.

Không sao lưu:

- PIN dạng rõ.
- Khóa thiết bị.
- Authentication tokens.
- Cache không cần thiết.
- Tệp tạm.
- Dữ liệu debug.
- Secret keys.

Sao lưu gia tăng phải có manifest và liên kết phiên bản rõ ràng.

Không xóa bản sao lưu nền tảng nếu các bản sao lưu gia tăng
vẫn đang phụ thuộc vào nó.

Hỗ trợ tạo bản sao lưu đầy đủ định kỳ để giới hạn độ dài chuỗi.

Vị trí lưu do người dùng chủ động lựa chọn:

- Internal storage phù hợp.
- External storage.
- USB.
- Computer.
- File provider của hệ điều hành.
- Google Drive thông qua trình chọn file khi hỗ trợ.
- iCloud Drive khi hỗ trợ.

Không xây dựng dịch vụ lưu trữ cloud riêng.

Cảnh báo khi bản sao lưu chỉ tồn tại trên cùng điện thoại vì
người dùng vẫn có thể mất dữ liệu khi mất máy.

Mã hóa dữ liệu sao lưu bằng giải pháp chuẩn đã được kiểm chứng.

Có cơ chế kiểm tra tính toàn vẹn đúng mục đích.

Không nhầm lẫn checksum SHA-256 với mã hóa dữ liệu.

Kiểm tra khôi phục trên kho dữ liệu tạm trước khi thay thế kho chính.

Đảm bảo:

- Sai mật khẩu không làm mất dữ liệu hiện tại.
- Hủy giữa chừng không làm hỏng database.
- Thiếu dung lượng không gây mất dữ liệu.
- Backup lỗi không ghi đè bản backup tốt.
- Import hai lần không tạo bản ghi trùng ngoài ý muốn.
- Khôi phục Android sang iOS và ngược lại.
- Time Capsule tiếp tục được bảo vệ sau restore.

============================================================
17. NÂNG CẤP CAMERA HIỆN TẠI
============================================================

Giữ và nâng cấp toàn bộ chức năng Camera đã có.

- Organic Blob Viewfinder.
- Photo Mode.
- LIVE 3 seconds.
- Audio Capture.
- Camera Switching.
- Flash.
- Front Screen Flash.
- Timer.
- Zoom.
- Focus.
- Exposure.
- Grid.
- Volume Button Capture khi nền tảng cho phép.
- Tag Ring.
- Daily Whisper.
- Bubble Physics.
- Haptic Feedback.

Bổ sung:

- Camera Quick Settings.
- Time Window Mode.
- Memory Chain Capture.
- Memory Echo Suggestion.
- Audio Input Indicator.
- Save Status Indicator.
- Storage Warning.
- Lens Availability Detection.
- Camera Recovery.
- Adaptive Preview Quality.
- Original Image Preservation.
- Non-destructive Editing.

Thiết kế Camera không được quá tải chức năng.

Màn hình mặc định chỉ ưu tiên:

- Khung ngắm.
- Nút chụp.
- Chuyển Ảnh/LIVE.
- Đổi camera.
- Truy cập kỷ niệm.
- Space hiện tại.
- Một số điều khiển thường dùng.

Các tính năng nâng cao nằm trong vùng điều khiển mở rộng.

Chuẩn hóa ghi âm mới thành 5 giây mặc định.

Giữ khả năng phát và khôi phục tệp 4.5 giây cũ.

Giới hạn bong bóng:

- Mặc định 3.
- Tối đa 5 trên thiết bị phù hợp.
- Giảm khi thiết bị yếu.

Các bong bóng chỉ là phần giao diện đại diện cho dữ liệu.

Không phụ thuộc việc người dùng kéo thả bong bóng mới lưu ảnh.

Tất cả ảnh phải tự động được lưu an toàn.

Không quảng cáo tốc độ 0ms.

Đo thời gian phản hồi UI và thời gian ghi dữ liệu thực tế riêng.

============================================================
18. NÂNG CẤP PERSONA SPACES
============================================================

Chuyển Persona từ chế độ thay đổi giao diện thành hệ thống
nhiều cuốn nhật ký độc lập.

Hỗ trợ:

- Personal Space.
- Baby Space.
- Pet Space.
- Travel Space.
- Custom Space.

Mỗi Space có:

- ID.
- Name.
- Cover.
- Icon.
- Theme.
- Description.
- Start Date.
- Milestones.
- Tags.
- Quick Tags.
- Camera configuration.
- Daily Prompts.
- Calendar.
- Memories.
- Memory Chains.
- Memory Ocean filters.
- Recap.
- Statistics.
- Time Capsule options.
- Notification preferences.

Cho phép tạo nhiều Space cùng lúc.

Ví dụ:

- Nhật ký cá nhân.
- Bé An.
- Bé Minh.
- Mèo Bông.
- Chó Lucky.
- Đà Lạt 2026.
- Nhật Bản 2027.

Một ảnh có thể xuất hiện trong nhiều Space nhưng chỉ lưu một
file gốc nếu phù hợp chính sách dữ liệu.

Hỗ trợ chuyển nhanh Space từ Camera.

Khi thay đổi Space trong lúc đang lưu ảnh, ảnh phải thuộc đúng
Space tại thời điểm bấm chụp.

Xử lý chính xác:

- Năm nhuận.
- Ngày 29/2.
- Múi giờ.
- Ngày sinh chưa đến.
- Ngày nhận nuôi.
- Tuổi theo lịch.
- Số ngày chuyến đi.
- Thay đổi ngày bắt đầu.
- Nhập ảnh quá khứ.

============================================================
19. NÂNG CẤP TIME CAPSULE
============================================================

Mở rộng Time Capsule thành Letters to Tomorrow.

Cho phép tạo:

- Thư gửi chính mình.
- Thư gửi con.
- Thư kỷ niệm.
- Thư sinh nhật.
- Thư âm thanh.
- Thư video.
- Hộp ký ức nhiều ảnh.
- Hộp ký ức nhiều kỷ niệm.
- Hộp ký ức từ Memory Chain.

Các mốc:

- 7 ngày.
- 30 ngày.
- 3 tháng.
- 6 tháng.
- 1 năm.
- 3 năm.
- 5 năm.
- 10 năm.
- 18 năm.
- 25 năm.
- Ngày tùy chỉnh.

Trải nghiệm niêm phong:

- Envelope animation.
- Wax seal.
- Paper animation.
- Haptic feedback.
- Countdown.
- Release animation.
- Optional sound.

Khi chưa đến hạn:

Không để lộ ảnh, thumbnail, màu đại diện, ghi chú, âm thanh,
địa điểm và nội dung qua các tính năng khác.

Kiểm tra:

- Calendar.
- Timeline.
- Library.
- Search.
- Recap.
- Map.
- Widgets.
- Deep Links.
- Memory Echo.
- Memory Ocean.
- Memory Fusion.
- Life Museum.
- Smart Suggestions.
- Export.
- Sharing.
- Recent Files.
- Cached Preview.

Thiết kế chính sách quyền truy cập tập trung.

Đến hạn chỉ chuyển sang trạng thái có thể mở.

Người dùng vẫn phải chủ động mở niêm phong.

Không tuyên bố khóa thời gian tuyệt đối vì thời gian thiết bị
có thể bị thay đổi trong kiến trúc offline.

============================================================
20. NÂNG CẤP RECAP STUDIO
============================================================

Giữ toàn bộ 5 mẫu hiện tại:

1. Calendar Poster.
2. Year in Real Color.
3. Organic Contact Sheet.
4. Life Receipt.
5. Film Strip.

Bổ sung:

6. Memory DNA Poster.
7. Memory Ocean Poster.
8. Before and After.
9. Time Window Story.
10. Memory Chain Recap.
11. Sound of Life.
12. Baby Growth.
13. Pet Journey.
14. Travel Passport.
15. Life Museum Summary.
16. Weekly Memories.
17. Photo Mosaic.
18. Minimal Editorial.
19. Memory Book.
20. Color Journey.

Mỗi mẫu phải có bố cục và giá trị riêng.

Không tạo 20 phiên bản chỉ khác màu sắc.

Hỗ trợ phạm vi:

- Một ngày.
- 7 ngày.
- Một tháng.
- Ba tháng.
- Sáu tháng.
- Một năm.
- Nhiều năm.
- Khoảng thời gian tùy chọn.
- Theo Tag.
- Theo Space.
- Theo Memory Chain.
- Theo Favorite.
- Theo Mood.

Tỷ lệ:

- 9:16.
- 4:5.
- 1:1.
- 16:9.
- A4.
- A5.
- Original khi phù hợp.

Định dạng:

- JPG.
- PNG.
- MP4.
- PDF.

Chất lượng video:

- 720p.
- 1080p.
- 4K khi thiết bị thực sự hỗ trợ.

Không mặc định xuất 4K trên thiết bị yếu.

Cho phép:

- Chọn ảnh.
- Loại ảnh.
- Sắp xếp thứ tự.
- Đổi font.
- Đổi nền.
- Đổi màu.
- Ẩn vị trí.
- Ẩn thời gian.
- Ẩn ghi chú.
- Tùy chọn âm thanh.
- Tùy chọn chữ ký Jotlook.
- Preview trước xuất.
- Hủy xuất.
- Thử lại.
- Dọn tệp tạm.

Không chèn watermark lớn.

Tất cả quá trình rendering diễn ra trên thiết bị.

Không upload dữ liệu lên server.

============================================================
21. MEMORY BOOK — SÁCH KÝ ỨC
============================================================

Phát triển công cụ tạo sách ảnh PDF chuyên nghiệp.

Bao gồm:

- Cover Page.
- Title Page.
- Introduction.
- Table of Contents khi cần.
- Monthly Chapters.
- Photo Pages.
- Memory Stories.
- Timeline.
- Color Palette.
- Life Receipt.
- Memory Chain.
- Closing Page.

Các theme:

- Minimal.
- Editorial.
- Classic Film.
- Organic.
- Family.
- Travel.
- Baby.
- Pet.

Hỗ trợ:

- A4.
- A5.
- Portrait.
- Landscape.
- Print-safe margins.
- Page numbering.
- Font embedding phù hợp giấy phép.
- Vietnamese typography.
- Automatic pagination.
- Long text handling.
- High-resolution images.

Không để ghi chú tràn trang.
Không crop mất chủ thể khi không được yêu cầu.
Không đưa nội dung khóa vào PDF.

Không tự upload PDF lên dịch vụ in ấn.

Người dùng có thể tự lưu file hoặc mang đi in.

============================================================
22. MEMORY MAP VÀ ROUTE REPLAY
============================================================

Giữ bản đồ kỷ niệm và Route Replay.

Không sử dụng dịch vụ bản đồ trả phí bắt buộc.

Kiểm tra đầy đủ:

- Tile provider.
- Map license.
- Attribution.
- Offline usage policy.
- Geocoding policy.
- Cache policy.
- Request limits.

Không sử dụng máy chủ tile công cộng OpenStreetMap để tải
hàng loạt dữ liệu offline trái điều khoản.

Ưu tiên:

- Local map rendering.
- Import offline map package phù hợp giấy phép.
- User-provided map files.
- Cache được phép.
- Schematic route fallback.
- Danh sách địa điểm ngoại tuyến.

Nếu không có bản đồ nền:

Ứng dụng vẫn phải hiển thị danh sách các địa điểm, thời gian,
khoảng cách ước tính và lộ trình tương đối giữa các điểm.

Không gọi dữ liệu khoảng cách Haversine là quãng đường thực tế.

Sử dụng thuật ngữ:

"Khoảng cách ước tính giữa các điểm kỷ niệm."

Không theo dõi GPS nền liên tục.

Không gửi tọa độ ra dịch vụ bên ngoài nếu người dùng chưa
thực hiện hành động hoặc chưa được thông báo phù hợp.

============================================================
23. WIDGETS VÀ SYSTEM INTEGRATION
============================================================

Phát triển các widget:

1. Today Widget.
2. Weekly Colors.
3. Monthly Calendar.
4. On This Day.
5. Memory Echo.
6. Random Memory.
7. Time Capsule Countdown.
8. Favorite Memory.
9. Baby Age.
10. Pet Journey.
11. Travel Day.
12. Quick Capture.

Mỗi widget cần thích ứng với kích thước hệ thống hỗ trợ.

Android:

- App Widget hoặc Glance.
- Quick Settings Tile.
- App Shortcuts.
- Deep Links.
- Adaptive Icons.
- Themed Icons khi hỗ trợ.

iOS:

- WidgetKit.
- App Intents.
- Shortcuts.
- Universal hoặc custom deep links phù hợp kiến trúc.
- Lock Screen Widgets khi được hỗ trợ.

Không bắt buộc toàn bộ widget giống hệt giữa hai nền tảng.

Ưu tiên trải nghiệm đúng đặc tính hệ điều hành.

Không hiển thị nội dung riêng tư trên widget mặc định.

Khi app bị khóa:

- Sử dụng trạng thái trung tính.
- Không hiển thị ảnh nhạy cảm.
- Không hiển thị ghi chú cá nhân.
- Hạn chế lưu dữ liệu khó thu hồi trong cache hệ thống.

============================================================
24. KIẾN TRÚC DỮ LIỆU
============================================================

Thiết kế hoặc nâng cấp database hiện tại với các entity
tương đương:

- Memory.
- MediaAsset.
- MemoryDNA.
- MemoryAudio.
- MemoryVideo.
- MemoryLocation.
- MemoryMood.
- MemoryReflection.
- Space.
- SpaceMemory.
- Tag.
- MemoryTag.
- MemoryChain.
- MemoryChainItem.
- MemoryFusion.
- TimeCapsule.
- TimeCapsuleItem.
- DayCover.
- Favorite.
- RecapProject.
- BackupManifest.
- BackupRecord.
- BackupAsset.
- ImportSession.
- ExportSession.
- TrashRecord.
- UserPreference.
- LocalAnalysisResult.
- Reminder.
- Entitlement.

Đây là mô hình logic đề xuất.

Không tạo bảng thừa nếu kiến trúc hiện tại đã đáp ứng đầy đủ
bằng cách khác.

Yêu cầu:

- Stable IDs.
- Foreign keys phù hợp.
- Indexing.
- Pagination.
- Transaction safety.
- Schema versioning.
- Migration testing.
- Relationship integrity.
- Reference counting hoặc cơ chế quản lý tham chiếu.
- Soft delete.
- Restore.
- Orphan detection.
- Crash recovery.

Không lưu toàn bộ bitmap gốc trực tiếp trong database nếu
không có lý do kỹ thuật phù hợp.

Lưu media trong vùng dữ liệu ứng dụng.

Database quản lý metadata và liên kết.

Path phải có khả năng chuyển đổi giữa Android và iOS.

Mọi quá trình migration phải bảo toàn dữ liệu người dùng cũ.

Không sử dụng destructive migration trên dữ liệu thật.

============================================================
25. BẢO MẬT VÀ QUYỀN RIÊNG TƯ
============================================================

Xây dựng một lớp Access Policy tập trung.

Áp dụng cho mọi đường truy cập nội dung.

Hỗ trợ:

- PIN 6 số.
- Mật khẩu.
- Biometric Authentication.
- Auto Lock.
- Background Privacy Overlay.
- Secure Storage.
- Encrypted Backup.
- Secure Import.
- Safe Sharing.
- Metadata Sanitization.
- Temporary File Cleanup.
- Sensitive Log Protection.

Giữ tương thích PIN 4 số hiện tại.

Sử dụng cơ chế bảo vệ khóa của hệ điều hành.

Không lưu PIN hoặc mật khẩu dạng rõ.

Không tự tạo thuật toán mã hóa.

Không log dữ liệu nhạy cảm.

Không lưu dữ liệu khóa vào thư mục công khai.

Khi người dùng khóa một kỷ niệm:

- Hủy preview đang mở.
- Dừng âm thanh đang phát.
- Làm mới widget.
- Làm mới index tìm kiếm.
- Loại khỏi Recap.
- Loại khỏi Memory Ocean.
- Loại khỏi Memory Echo.
- Kiểm tra cache.
- Hủy tác vụ chia sẻ chưa hoàn thành.
- Kiểm tra tất cả Space liên quan.

Cho phép người dùng chủ động quản lý:

- Quyền Camera.
- Quyền Microphone.
- Quyền Location.
- Quyền Photos.
- Quyền Notifications.
- Dữ liệu phân tích.
- Sao lưu.
- Export.
- Xóa dữ liệu.

Hiển thị thông báo rõ ràng về giới hạn bảo vệ các bản sao
đã được xuất ra bên ngoài ứng dụng.

============================================================
26. HIỆU NĂNG VÀ TỐI ƯU TÀI NGUYÊN
============================================================

Jotlook phải hoạt động tốt trên cả thiết bị phổ thông.

Tạo cấu hình hiệu năng có thể thích ứng:

- Low Performance.
- Balanced.
- High Performance.
- Automatic.
- Battery Saver.

Thiết bị yếu:

- Giảm số lượng bubble.
- Giảm physics simulation.
- Giảm blur.
- Giảm particle effects.
- Giảm shadow complexity.
- Giảm motion.
- Giảm thumbnail resolution phù hợp.
- Hạn chế background analysis.
- Giảm video preview quality.

Thiết bị mạnh:

- Tăng chất lượng animation khi phù hợp.
- Tăng chất lượng preview.
- Hỗ trợ xuất video độ phân giải cao.
- Tận dụng hardware acceleration.

Không chỉ dựa vào RAM để phân loại thiết bị.

Đánh giá:

- Frame timing.
- Current thermal state.
- Available memory.
- GPU capability.
- Camera capability.
- Battery Saver.
- Actual runtime performance.

Mục tiêu kiểm thử đề xuất:

- Phản hồi tương tác thông thường dưới 100ms ở p95
  trên thiết bị mục tiêu khi khả thi.
- Animation hướng tới 60fps trên máy hỗ trợ.
- Camera khởi động nhanh theo baseline đo được.
- Không ANR trong các luồng kiểm thử.
- Không crash khi xử lý thư viện lớn.
- Không giữ camera và micro khi không cần thiết.
- Không giữ tất cả media gốc trong RAM.
- Không chạy sensor liên tục trong background.

Đây là mục tiêu kỹ thuật cần đo và điều chỉnh theo thiết bị.

Không tự công bố đạt nếu chưa có benchmark.

Kiểm thử dataset:

- 0 kỷ niệm.
- 1 kỷ niệm.
- 100 kỷ niệm.
- 1.000 kỷ niệm.
- 10.000 kỷ niệm.
- 50.000 bản ghi metadata tổng hợp khi phù hợp.

Sử dụng:

- Lazy loading.
- Pagination.
- Background processing.
- Thumbnail pre-generation.
- Bounded memory cache.
- Disk cache.
- Asset deduplication.
- Resource cancellation.
- Lifecycle-aware components.
- Hardware decoding and encoding.

============================================================
27. MÔ HÌNH KIẾM TIỀN
============================================================

Điều chỉnh chiến lược thương mại hóa thành:

Jotlook Free + Jotlook Pro Lifetime.

Ưu tiên mua một lần, sử dụng trọn đời.

Không bắt buộc đăng ký subscription.

Không tích hợp quảng cáo banner.

Không tích hợp quảng cáo toàn màn hình.

Không tích hợp quảng cáo bắt buộc xem để mở khóa nội dung
riêng tư của người dùng.

FREE FEATURES:

- Không tài khoản.
- Không quảng cáo.
- Lưu kỷ niệm theo dung lượng thiết bị.
- Photo.
- LIVE 3s.
- Audio Capture.
- Notes.
- Basic Tags.
- Calendar.
- Timeline.
- Memory DNA.
- Một Space mặc định hoặc quyền đã có.
- Basic Time Capsule.
- Basic Memory Ocean.
- Basic Memory Echo.
- Basic Signature Card.
- Basic Recap.
- Original Photo Export.
- Backup and Restore.
- Memory Protection.
- PIN and Biometric.
- Basic Sharing.
- Nhận Jotlook Capsule.

PRO FEATURES:

- Multiple Spaces.
- Advanced Memory Ocean.
- Advanced Memory Echo.
- Unlimited Memory Chains.
- Memory Fusion.
- Advanced Time Window.
- Life Museum.
- Premium Recap Templates.
- Advanced Video Export.
- 4K Export trên thiết bị hỗ trợ.
- Memory Book PDF.
- Premium Wallpapers.
- Premium Themes.
- Advanced Widgets.
- Advanced Route Replay.
- Advanced Capsule Creation.
- Additional Customization.

Giá thử nghiệm:

Early Lifetime:

Vietnam: 199.000 VNĐ.
International: 9.99 USD.

Standard Lifetime:

Vietnam: 399.000 VNĐ.
International: 19.99 USD.

Optional Theme Pack:

Vietnam: 29.000 VNĐ.
International: 1.99 USD.

Không hardcode giá hiển thị trong production.

Giá chính thức lấy từ Google Play Billing và Apple StoreKit.

Xây dựng Entitlement Manager tập trung.

Hỗ trợ:

- Purchase.
- Restore Purchase.
- Pending Purchase.
- Cancelled Purchase.
- Failed Purchase.
- Refund.
- Revocation.
- Offline Entitlement State.
- Existing User Protection.

Sử dụng giao dịch được xác minh theo tài liệu chính thức của
từng nền tảng.

Đánh giá rõ giới hạn xác minh giao dịch trong mô hình không
có backend riêng.

Không hứa đồng bộ quyền mua Android sang iOS nếu chưa có cơ
chế phù hợp.

Không khóa quyền truy cập những kỷ niệm đã tạo.

Không khóa sao lưu, khôi phục, bảo mật và xuất dữ liệu cá nhân.

Không tự bật thu phí thật.

Chỉ triển khai cấu hình thử nghiệm phù hợp và chờ chủ dự án
xác nhận sản phẩm thanh toán trước khi phát hành.

============================================================
28. ONBOARDING VÀ USER RETENTION
============================================================

Mục tiêu:

Người dùng có thể tạo kỷ niệm đầu tiên trong vòng 30 giây
trên thiết bị mục tiêu.

Thiết kế luồng:

Bước 1:

Logo và thông điệp thương hiệu ngắn.

Bước 2:

Chọn Space hoặc bắt đầu ngay.

Bước 3:

Chụp ảnh hoặc nhập ảnh có sẵn.

Bước 4:

Trải nghiệm Memory DNA và hiệu ứng tách giọt.

Bước 5:

Cho xem kỷ niệm đầu tiên trong Calendar.

Bước 6:

Gợi ý tạo Signature Card.

Không bắt buộc:

- Đăng nhập.
- Đăng ký.
- Nhập email.
- Nhập số điện thoại.
- Cho phép toàn bộ thư viện.
- Cho phép GPS.
- Cho phép Microphone.
- Cho phép thông báo.
- Thanh toán.
- Hoàn thành toàn bộ dữ liệu cá nhân.

Xin quyền đúng thời điểm sử dụng.

Triển khai Progressive Disclosure.

Chỉ giới thiệu tính năng nâng cao khi người dùng có đủ dữ liệu
và ngữ cảnh phù hợp.

Ví dụ:

Sau 1 kỷ niệm:
Signature Card.

Sau 3 kỷ niệm:
Mini Recap.

Sau 5 kỷ niệm:
Memory Fusion.

Sau 7 ngày:
Weekly Colors.

Sau khi có hai ảnh liên quan:
Time Window.

Sau khi có đủ dữ liệu:
Memory Ocean và Memory Echo.

Sau một tháng:
Monthly Recap.

Sau một năm:
Life Museum và Year in Real Color.

Đây là thời điểm gợi ý, không phải điều kiện khóa tính năng.

Không tạo áp lực phải chụp ảnh mỗi ngày.

Không sử dụng thông báo khiến người dùng cảm thấy tội lỗi.

Cho phép tắt từng loại gợi ý.

============================================================
29. ĐO LƯỜNG KHÔNG THEO DÕI NGƯỜI DÙNG
============================================================

Không bắt buộc tích hợp dịch vụ analytics bên ngoài.

Cho phép thống kê nội bộ cục bộ:

- Số kỷ niệm đã tạo.
- Số ngày sử dụng.
- Tỷ lệ lưu thành công cục bộ.
- Thời gian phản hồi.
- Thời gian xử lý.
- Số lần tạo Recap.
- Số lần xuất thành công.
- Backup status.
- Storage usage.
- Local error counters.

Không thu thập nội dung người dùng cho mục đích phân tích.

Không tạo mã định danh theo dõi xuyên ứng dụng.

Không gửi dữ liệu hành vi lên server.

Cho phép người dùng tự nguyện xuất báo cáo chẩn đoán đã
loại bỏ thông tin nhạy cảm.

Sử dụng số liệu tổng hợp do cửa hàng cung cấp khi phù hợp.

Không tự suy diễn retention hay conversion toàn bộ người dùng
từ dữ liệu cục bộ của một thiết bị.

============================================================
30. KIỂM THỬ NGHIÊM THU
============================================================

Thực hiện toàn bộ 21 kịch bản từ Master Prompt V1.

Bổ sung các kịch bản sau:

T22. Memory DNA Stability.

Cùng một kỷ niệm phải giữ nguyên hình dạng sau khi:

- Đóng ứng dụng.
- Khởi động lại máy.
- Đổi theme.
- Thay đổi ngôn ngữ.
- Sao lưu.
- Khôi phục.
- Chuyển sang thiết bị khác.

T23. Memory Ocean Performance.

Kiểm thử 1.000 và 10.000 kỷ niệm.

Đo RAM, CPU, FPS, nhiệt độ và khả năng phản hồi.

T24. Memory Echo Privacy.

Không gợi ý bất kỳ kỷ niệm đã khóa, đã xóa hoặc đã bị ẩn.

T25. Time Window.

Kiểm thử camera trước, camera sau, ảnh ngang, ảnh dọc,
lật gương, xoay, crop và thay đổi tỷ lệ.

T26. Memory Chain Integrity.

Một ảnh trong nhiều chuỗi.

Xóa một chuỗi không làm mất ảnh.

T27. Memory Fusion.

Hợp nhất, hoàn tác và tách giọt không làm thay đổi file gốc.

T28. Sound Before Sight.

Không phát âm thanh ngoài ý muốn.

Không hiển thị nội dung chưa được phép.

T29. Wallpaper Privacy.

Không tự đưa ảnh khóa và vị trí cá nhân vào hình nền.

T30. Capsule Compatibility.

Android xuất, iOS nhập.

iOS xuất, Android nhập.

T31. Capsule Import Failure.

Kiểm thử file hỏng, thiếu dữ liệu, sai mật khẩu, trùng lặp
và không đủ dung lượng.

T32. Life Museum.

Thư viện trống, dữ liệu một ngày, dữ liệu nhiều năm và
nội dung bị khóa.

T33. Local Intelligence.

Tắt Internet và kiểm tra phân tích ảnh, âm thanh cùng các
model thực sự có trên thiết bị.

T34. Incremental Backup.

Tạo bản sao lưu đầy đủ, nhiều bản gia tăng, xóa hoặc thiếu
một bản trung gian và kiểm tra khả năng phục hồi.

T35. Cross-platform Restore.

So sánh số lượng file, quan hệ dữ liệu, Memory DNA và các
trạng thái bảo vệ sau khôi phục.

T36. No Backend Verification.

Kiểm tra toàn bộ dependency và kết nối mạng.

Xác định từng hostname, mục đích sử dụng và điều kiện kích hoạt
khi có kết nối phát sinh từ app.

T37. Airplane Mode.

Bật chế độ máy bay và thực hiện:

- Chụp ảnh.
- Quay LIVE.
- Ghi âm.
- Viết ghi chú.
- Tạo Space.
- Mở Calendar.
- Tạo Memory DNA.
- Mở Memory Ocean.
- Tìm kiếm.
- Tạo Recap.
- Xuất MP4.
- Xuất PDF.
- Tạo Capsule.
- Nhập Capsule.
- Sao lưu.
- Khôi phục.

T38. Low Storage.

Mô phỏng thiết bị gần hết dung lượng trong lúc chụp,
quay video, sao lưu và export.

T39. Interrupted Save.

Buộc dừng ứng dụng tại từng giai đoạn lưu media.

Đảm bảo không mất dữ liệu đã báo lưu thành công.

T40. Purchase State.

Kiểm thử mua, hủy, pending, hoàn tiền, restore, mất mạng
và đổi thiết bị trong môi trường thử nghiệm.

T41. Adaptive Performance.

So sánh thiết bị yếu, trung bình và mạnh.

T42. Accessibility.

Hoàn thành luồng chính với Screen Reader, chữ lớn,
Reduce Motion và điều khiển thay thế.

T43. Privacy Regression.

Khóa một kỷ niệm đang xuất hiện ở nhiều Space, widget,
Recap, Timeline, Search và Memory Ocean.

Xác nhận mọi đường truy cập đã được xử lý.

T44. Migration Regression.

Nâng cấp từ database cũ chứa ảnh, video, âm thanh 4.5 giây,
PIN 4 số, Blob cũ, Time Capsule và Space cũ.

Không làm mất dữ liệu.

T45. Release Configuration.

Không chứa:

- Debug credentials.
- Test purchase bypass.
- Fake premium state.
- Mock data.
- Placeholder controls.
- Unnecessary network SDK.
- Debug-only menu.
- Secrets.
- Dữ liệu người dùng thử nghiệm.

Mỗi bài test cần có:

- Test ID.
- Preconditions.
- Steps.
- Expected Result.
- Actual Result.
- Platform.
- Device.
- OS Version.
- Build Version.
- Pass/Fail/Blocked.
- Evidence.
- Related source files.

Không đánh dấu PASS khi chưa thực sự chạy.

============================================================
31. THỨ TỰ TRIỂN KHAI
============================================================

Không triển khai tất cả chức năng cùng một lúc trong một
thay đổi khổng lồ.

Chia thành từng giai đoạn có thể build, kiểm thử và quay lui.

PHASE 0 — FULL AUDIT

- Đọc toàn bộ dự án.
- Kiểm tra chức năng.
- Đo baseline.
- Phân tích dependency.
- Xác định kiến trúc offline.
- Lập ma trận yêu cầu.
- Xác định rủi ro mất dữ liệu.

PHASE 1 — DATA SAFETY & ZERO BACKEND

- Loại bỏ phụ thuộc server không cần thiết theo quy trình an toàn.
- Database migration.
- Media storage.
- Crash-safe saving.
- Memory Protection.
- Backup.
- Restore.
- Time Capsule privacy.
- Central Access Policy.

PHASE 2 — DESIGN SYSTEM & CORE UX

- Logo-based Design System.
- Camera.
- Navigation.
- Calendar.
- Library.
- Timeline.
- Note Composer.
- Persona Spaces.
- Adaptive Layout.
- Localization.
- Accessibility.

PHASE 3 — BRAND SIGNATURE

- Memory DNA.
- Organic Blob Upgrade.
- Bubble Physics.
- Memory Echo.
- Sound Before Sight.
- Signature Card.

PHASE 4 — MEMORY CONNECTIONS

- Memory Chains.
- Memory Fusion.
- Time Window.
- Letters to Tomorrow.
- Reflections.

PHASE 5 — OFFLINE SHARING

- Jotlook Capsule.
- Cross-platform export.
- Cross-platform import.
- Native sharing.
- Backup interoperability.

PHASE 6 — CREATIVE STUDIO

- Recap Studio.
- 20 Recap Layouts.
- Living Film.
- MP4 Export.
- Memory Book PDF.
- Living Wallpaper.

PHASE 7 — IMMERSIVE EXPERIENCE

- Memory Ocean.
- Life Museum.
- Advanced Route Replay.
- Memory Map improvements.
- Widgets.

PHASE 8 — ON-DEVICE INTELLIGENCE

- Blur Detection.
- Duplicate Detection.
- Smart Cover.
- Smart Tags.
- Similar Memories.
- Smart Recap.
- Local OCR nếu thiết bị hỗ trợ.

PHASE 9 — MONETIZATION

- Free/Pro feature configuration.
- Lifetime Purchase.
- Restore Purchase.
- Entitlement Manager.
- Sandbox testing.
- Existing user protection.

PHASE 10 — FINAL QUALITY & RELEASE

- Full Regression Testing.
- Performance Optimization.
- Memory Leak Testing.
- Battery Testing.
- Offline Compliance.
- Privacy Audit.
- Accessibility Audit.
- Android release build.
- iOS release configuration.
- Google Play preparation.
- App Store preparation.
- ASO.
- Release Documentation.

Sau mỗi giai đoạn:

1. Review source code.
2. Kiểm tra Git diff.
3. Chạy build.
4. Chạy test liên quan.
5. Sửa lỗi phát sinh.
6. Kiểm tra regression.
7. Cập nhật PROGRESS.md.
8. Cập nhật Feature Matrix.
9. Tiếp tục giai đoạn kế tiếp nếu còn công việc khả thi.

Không yêu cầu tôi xác nhận sau từng giai đoạn thông thường.

Nếu một phần bị chặn bởi môi trường hoặc tài khoản, hãy ghi
rõ và tiếp tục những phần khác không phụ thuộc vào nó.

============================================================
32. QUY TẮC CHẤT LƯỢNG MÃ NGUỒN
============================================================

- Không tạo God Class.
- Không để một file quá lớn đảm nhiệm nhiều trách nhiệm.
- Không sao chép business logic giữa nhiều màn hình.
- Không hardcode toàn bộ strings trong UI.
- Không hardcode màu sắc ngoài Design System nếu không cần.
- Không sử dụng magic numbers thiếu giải thích.
- Không sử dụng dependency dư thừa.
- Không thêm thư viện chỉ để thực hiện chức năng đơn giản.
- Không tạo API giả trong production.
- Không tạo button không hoạt động.
- Không dùng TODO thay cho chức năng hoàn chỉnh.
- Không vô hiệu hóa test để build thành công.
- Không nuốt exception mà không có hướng xử lý.
- Không blocking main thread với tác vụ nặng.
- Không load ảnh gốc không cần thiết.
- Không giữ resource sau khi màn hình đã đóng.
- Không tự ý xóa code đang hoạt động.
- Không đổi package name hoặc bundle identifier.
- Không thay đổi khóa ký.
- Không ghi đè dữ liệu người dùng.
- Không commit secret.
- Không tự ý push lên repository bên ngoài.
- Không tự động phát hành ứng dụng.

Áp dụng nguyên tắc:

- Separation of Concerns.
- Single Responsibility.
- Reusable Components.
- Testable Business Logic.
- Maintainable Architecture.
- Safe Migration.
- Backward Compatibility.
- Graceful Degradation.
- Privacy by Design.
- Offline-first Architecture.

Sử dụng kiến trúc phù hợp dự án hiện tại.

Không tạo thêm nhiều tầng abstraction nếu chúng không mang
lại lợi ích thực tế.

============================================================
33. QUẢN LÝ TIẾN ĐỘ DÀI HẠN
============================================================

Duy trì file:

docs/jotlook/PROGRESS.md

Nội dung bắt buộc:

# JOTLOOK DEVELOPMENT PROGRESS

## Current Phase
## Current Task
## Last Updated
## Completed Features
## Implemented but Unverified
## Remaining Features
## Android Status
## iOS Status
## Database Migration Status
## Backup Compatibility Status
## Security Status
## Offline Compliance Status
## Performance Measurements
## Build Status
## Test Results
## Known Issues
## Blocked Tasks
## Modified Files
## Next Tasks
## Commands To Resume
## Rollback Instructions

Cập nhật sau mỗi nhóm thay đổi có ý nghĩa.

Nếu sắp hết giới hạn phiên làm việc:

- Lưu trạng thái hiện tại.
- Ghi rõ file đang chỉnh sửa.
- Ghi rõ lỗi chưa khắc phục.
- Ghi rõ bước tiếp theo.
- Ghi lại lệnh build và test.
- Không tuyên bố hoàn thành toàn bộ dự án.

Khi tiếp tục phiên mới:

1. Đọc Master Prompt V1.
2. Đọc Master Prompt V2.
3. Đọc PROGRESS.md.
4. Kiểm tra Git diff thực tế.
5. Kiểm tra trạng thái build.
6. Tiếp tục công việc chưa hoàn thành.

Không làm lại từ đầu nếu công việc trước đã được xác minh.

============================================================
34. ĐIỀU KIỆN HOÀN THÀNH
============================================================

Một chức năng chỉ được xem là hoàn thành khi:

- Có giao diện sử dụng thật.
- Có business logic thật.
- Có lưu trữ dữ liệu thật.
- Có xử lý lỗi.
- Có trạng thái trống.
- Có trạng thái thiếu quyền nếu liên quan.
- Có trạng thái offline nếu liên quan.
- Có bảo vệ dữ liệu.
- Có hỗ trợ theme.
- Có hỗ trợ ngôn ngữ.
- Có khả năng tiếp cận.
- Không gây regression.
- Có kiểm thử phù hợp.
- Có bằng chứng build và chạy trên môi trường tương ứng.

Không dùng số lượng file đã tạo để tính mức độ hoàn thiện.

Không báo cáo hoàn thành 100% khi chưa kiểm thử.

Phân biệt rõ:

- UI Completed.
- Logic Completed.
- Data Integration Completed.
- Android Verified.
- iOS Verified.
- Device Verified.
- Production Ready.
- Blocked.

Nếu môi trường không có macOS hoặc Xcode, không tuyên bố
iOS đã build hoặc chạy thành công.

Nếu không có thiết bị thật, không tuyên bố Camera, nhiệt độ,
pin, sinh trắc học và hiệu năng thực tế đã được xác minh.

Không tự tạo kết quả benchmark hoặc báo cáo test giả.

============================================================
35. MỤC TIÊU CUỐI CÙNG
============================================================

Xây dựng Jotlook trở thành ứng dụng nhật ký ký ức sống có
bản sắc thương hiệu mạnh, khả năng cạnh tranh quốc tế và
chất lượng thương mại cao.

Sản phẩm cuối cùng cần đạt:

- Giao diện đẹp và nhất quán.
- Bản sắc nhận diện giọt nước.
- Trải nghiệm cảm xúc.
- Tương tác trực quan.
- Dễ sử dụng ngay lần đầu.
- Camera nhanh và ổn định.
- Animation mượt mà.
- Hiệu năng phù hợp thiết bị phổ thông.
- Không làm mất dữ liệu.
- Khả năng sao lưu và chuyển máy.
- Không cần tài khoản Jotlook.
- Không quảng cáo.
- Không theo dõi người dùng.
- Không backend riêng.
- Không server riêng.
- Không API trả phí bắt buộc.
- Không phụ thuộc cloud riêng.
- Chi phí duy trì hạ tầng riêng 0 VNĐ/tháng.
- Có mô hình thương mại hóa dựa trên Lifetime Purchase.
- Hoạt động trên Android và iOS theo năng lực nền tảng.
- Có khả năng bảo trì và nâng cấp lâu dài.

Năm tính năng nhận diện thương hiệu ưu tiên:

1. Memory DNA.
2. Memory Ocean.
3. Memory Echo.
4. Memory Fusion.
5. Jotlook Capsule.

Ba giá trị tuyệt đối không được hy sinh:

1. Dữ liệu và ký ức của người dùng.
2. Quyền riêng tư.
3. Trải nghiệm chụp và xem lại kỷ niệm.

Hãy chủ động phát hiện những vấn đề chưa được đề cập trong
tài liệu và cải thiện nếu chúng phù hợp với định hướng trên.

Không tự ý mở rộng thành mạng xã hội, nền tảng cloud,
dịch vụ AI trả phí hoặc sản phẩm cần backend.

Không trì hoãn sửa lỗi quan trọng để phát triển hiệu ứng
trang trí.

Hãy sử dụng khả năng chuyên môn và đánh giá độc lập để đưa
ra giải pháp kỹ thuật tốt nhất cho mã nguồn hiện tại.

Đừng chỉ trả lời rằng bạn sẽ thực hiện.

Hãy bắt đầu ngay bằng việc đọc toàn bộ mã nguồn, xác định
baseline, tạo ma trận yêu cầu và trực tiếp triển khai thay đổi
an toàn đầu tiên.

Sau đó tiếp tục các giai đoạn còn lại cho đến khi không còn
công việc khả thi trong môi trường hiện tại.

BẮT ĐẦU THỰC THI NGAY.