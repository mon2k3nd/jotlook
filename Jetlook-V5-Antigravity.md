# Jetlook V5 — Lệnh cho Antigravity sửa trực tiếp app hiện tại

Bạn là kỹ sư mobile phụ trách cả thiết kế tương tác, camera và lưu trữ. Hãy mở mã nguồn trong workspace hiện tại, sửa trực tiếp app đang làm, chạy thử và khắc phục lỗi. Hãy làm ngay trong phiên này. Một bản phân tích, kế hoạch, mockup hay bộ giao diện tách rời đều chưa đáp ứng yêu cầu.

## 1. Xác định đúng dự án và bảo vệ dữ liệu

- Tìm cả Jetlook và Jotlook. Đọc hướng dẫn repo, git status, git diff, pubspec.yaml, entrypoint, router, theme, state management, camera, widget native, database, migration và test. Nếu có nhiều app, xác định app bằng mã camera và thư viện ảnh. Nếu vẫn mơ hồ, hỏi đúng đường dẫn trước khi ghi. Nếu không có mã nguồn, dừng và yêu cầu mở đúng thư mục.
- Dự kiến dự án Flutter cho Android và iOS. Xác minh trước khi sửa. Nếu stack thực tế khác, triển khai bằng stack sẵn có và dùng công cụ kiểm thử tương ứng. Không tạo dự án thay thế, nhúng WebView, chạy flutter create đè repo, reset Git, xóa thay đổi đang dở, thay framework hoặc nâng hàng loạt dependency.
- Giữ applicationId, bundle ID, signing, tên gói, nhận diện chữ J, dữ liệu, quyền riêng tư, các sổ và widget cũ. Dùng Jetlook làm tên tham chiếu thiết kế. Không tự đổi tên sản phẩm đã phát hành. Không đẩy code, ký phát hành, đăng store hay gửi dữ liệu ra ngoài.
- Nếu app có PIN hoặc sổ riêng, bảo toàn kiểm soát truy cập. Không để lộ ảnh qua màn hình gần đây, thumbnail, lịch, tìm kiếm, phim, widget, thông báo, cache hay bản xuất. Không âm thầm hợp nhất sổ. Thử nâng cấp và khôi phục trên dữ liệu giả lập trước khi chạm tới kho thật.
- Chạy baseline trước khi sửa. Ghi lỗi cũ riêng. Sau đó tiếp tục thực thi các đợt dưới đây, không chờ duyệt từng đợt. Chỉ hỏi khi có nguy cơ mất dữ liệu, hành động không thể hoàn tác hoặc thiếu quyết định bắt buộc. Nếu bị chặn một nền tảng, tiếp tục phần còn lại.

## 2. Mẫu giao diện và thứ tự thực hiện

Xem https://jetlook-bubble-do25.gigglygardenia512.chatgpt.site/?preview nếu có quyền. Nếu được đính kèm, dùng Jetlook-Preview.jpg làm mốc bố cục. Nếu thiếu cả hai, làm theo đặc tả này. Đặc tả V5 thay thế đề xuất giao diện cũ.

Ba điện thoại trong hình minh họa ba trạng thái của cùng một app. Trái là Lịch sáng, giữa là Camera tối, phải là Vũ trụ ảnh tối. Trên thiết bị chỉ vẽ một màn hình vừa khít vùng an toàn. Không dựng vỏ điện thoại, thanh trạng thái giả, Dynamic Island giả, nền trang web, hàng nút chuyển demo, chữ “Ảnh mẫu” hoặc nút “Mở máy ảnh” của trang preview. Không đưa ảnh mẫu vào dữ liệu người dùng. Giữ màu gốc của ảnh.

1. Hoàn thiện việc khởi động, chụp và lưu ảnh an toàn trước. Dùng ảnh thử kiểm tra luồng mở app → chụp → vuốt lên → xem lại → quay về chụp tiếp.
2. Làm lại bố cục, font, cử chỉ và chuyển động. Nối dữ liệu thật cho Kỷ niệm, lưới ảnh, lịch tháng và năm. Xóa đường điều hướng thừa sau khi các chức năng cũ đã có nơi truy cập phù hợp.
3. Hoàn thiện công cụ V5 bên trong Kỷ niệm. Xử lý sao lưu, xuất, widget và trường hợp lỗi. Chạy lại test và so sánh ảnh chụp màn hình sau từng đợt. Tiếp tục cho đến khi hết việc khả thi.

Tiêu chí sản phẩm quan trọng nhất là người mới nhìn thấy nút chụp ngay, bấm một lần có ảnh và vuốt lên đúng một lần thấy ảnh vừa chụp. Mỗi tính năng bổ sung phải giữ nguyên luồng này.

## 3. Một tay mở máy, chụp ngay

- Lần đầu mở thẳng Camera. Chỉ xin quyền camera khi cần. Nếu từ chối, giữ vị trí khung và đặt nút cấp quyền ngay trong khung. Lịch cũ vẫn truy cập được. Không đăng nhập, tour, thanh tab, quảng cáo, bộ lọc hay chọn sổ trước khi chụp. Giữ dữ liệu và khả năng truy cập tính năng cũ trong phần phụ khi cần.
- Dùng nền than #121314 và biểu tượng trắng #FBFBFA. Trong Cài đặt có chế độ sáng nền #F8F8F6 chữ #1D1E1E. Ghi nhớ lựa chọn khi mở lại. Chỉ dùng màu của ảnh làm điểm nhấn. Bỏ bóng kính, khung icon, chữ nghiêng và khoảng cách ký tự âm. Dùng phông hệ thống hỗ trợ tiếng Việt, giữ tỉ lệ tự nhiên. Không dùng FittedBox để ép chữ. Tên Jetlook ở giữa 23 sp độ đậm 600, tiêu đề 20 sp độ đậm 600, chữ nội dung 16 sp cao dòng 1,45, nhãn 15 sp độ đậm 500. Kiểm tra dấu trong “Kỷ niệm”, “Chuyển động khi chụp”, “Ảnh gần đây”. Để chữ phóng to và xuống dòng theo cài đặt máy.
- Trên cùng đặt Lịch hiển thị ngày hiện tại ở bên trái, Jetlook giữa, Cài đặt phải. Khung máy ảnh gần tròn rộng tối đa 92% màn hình, 60% chiều cao khả dụng. Chừa vùng an toàn hai đầu. Điều chỉnh theo màn hình thấp. Dưới có flash, nút chụp trắng 80–86 dp viền trắng cách lõi 5 dp, lật camera. Chạm lấy nét nếu thiết bị hỗ trợ. Chạm đúp lật cam. Chụm hai ngón để zoom, ưu tiên zoom quang khi khả dụng. Chặn chuyển màn hình khi đang zoom. Mỗi vùng bấm tối thiểu 48 dp. Không có hộp xác nhận sau khi bấm.
- Mép dưới là một nút Kỷ niệm với ảnh gần nhất 29 dp và dấu vuốt lên. Khi chưa có ảnh dùng biểu tượng hình ảnh. Khi lưu chậm hiển thị thumbnail tạm, khi lỗi giữ đường dẫn thử lại. Phân biệt thao tác kéo mở thư viện với chạm nút chụp. Mở thư viện rồi quay lại phải giữ camera trước/sau đã chọn.
- Vuốt lên kéo thư viện theo ngón tay. Camera lùi về 95%, thư viện bo góc trên 32 dp đi từ đáy. Nhả khi vượt 25% chiều cao hoặc tốc độ 700 dp/s để mở, còn lại trả về. Vuốt xuống khi lưới ở đầu hoặc Back để trở lại. Không tranh cử chỉ hệ thống. Có nút thay thế cho mọi thao tác vuốt.
- Vuốt lên mở ngay ảnh gần nhất, giữ dáng của khung khi chụp. Dưới ảnh có thời điểm chụp và dải thumbnail cuộn ngang. Vuốt ngang hoặc chọn thumbnail để chuyển ảnh. Chạm ảnh một lần để ẩn nút và xem trọn khung gốc. Chạm lại để trở về. Giữ 200 ms để phát Live. Khi ngón tay di chuyển để vuốt, hủy thao tác giữ. Thả tay trả về ảnh chính. Cho phép phát bằng trình đọc màn hình. Vuốt xuống trở lại màn hình trước đó.
- Nút lưới trên phải mở bố cục 3 cột theo ngày. Chọn ảnh, sau đó quay về đúng ngày và vị trí cuộn cũ. Ở chi tiết có tải xuống và menu chia sẻ, xuất bản gốc, xóa có xác nhận và hoàn tác. Nếu không có ảnh, chỉ hiện một lời mời chụp. Khi xóa ảnh cuối hoặc lưu thất bại, các nút điều hướng vẫn hoạt động.
- Trong lịch, chạm tên tháng hoặc chụm ngón để xem 12 tháng, mỗi tháng lấy ảnh gần nhất làm ảnh bìa. Vuốt ngang để đổi năm. Chọn tháng để về tháng đó. Có ảnh trùng ngày và tháng ở các năm trước mới hiện vùng gợi nhớ. Chọn gợi nhớ phải mở đúng năm chụp.
- Lịch tháng bắt đầu thứ Hai, ngày có ảnh dùng thumbnail mới nhất, nhiều ảnh thêm số lượng nhỏ. Chạm ngày để xem tất cả ảnh hôm đó bên dưới, đổi tháng bằng vuốt hoặc nút. Ngày chụp theo múi giờ khi chụp. Khi không có ảnh, chỉ một lời mời chụp. Cài đặt ưu tiên Live, giảm chuyển động, dung lượng, xuất và khôi phục cục bộ.

## 4. Hiệu ứng đặc trưng

Đọc camera_home_screen.dart, tìm _spawnPinchBubble, _processAndPersistCapture hoặc hàm tương đương. Quay lại hiệu ứng hiện tại để so sánh. Giữ phần tách giọt tốt đã có. Dùng ClipPath và CustomPainter với 8 điểm neo cùng tiếp tuyến Bézier liên tục. Tạo bán kính dao động khoảng 5–12% theo góc bằng hai sóng tần số 2 và 3 với pha theo seed. Chuẩn hóa để không cắt biên hay tự giao. Lưu seed vào bản ghi để khi xem lại có đúng dáng ban đầu. Chỉ thay đổi mặt nạ, giữ tỉ lệ khuôn mặt và lưu ảnh gốc đủ khung. Không ngẫu nhiên lại khi rebuild.

| Thời gian từ cú bấm | Phản hồi |
| --- | --- |
| 0–65 ms | Chốt thời điểm, khung hình và ID. Nút co còn 92%, rung nhẹ một lần nếu cho phép. |
| 65–180 ms | Mép dưới của preview phồng theo hướng ảnh nhỏ Kỷ niệm. Ảnh vừa chụp xuất hiện trong bóng con nối với khung mẹ bằng cổ cong, co hẹp dần. |
| 180–320 ms | Cổ tách, bóng con co còn 34%, bay theo đường cong xuống ảnh nhỏ bên cạnh chữ Kỷ niệm. Camera phía dưới vẫn chạy. |
| 320–540 ms | Bóng thu về tâm ảnh nhỏ Kỷ niệm, ảnh nhỏ tăng tối đa 8% rồi về kích thước ban đầu. Khung mẹ hồi đàn hồi sang hình mới, tránh trùng hình trước. |

Không khóa nút trong 540 ms. Khung mẹ chỉ co tối đa 2,5% lúc bấm, không xoay mạnh, không nhún lặp hay chuyển động khi đứng yên. Mỗi ảnh có overlay riêng. Khi bấm nhanh, rút gọn hiệu ứng cũ, vẫn giữ việc lưu. Giảm chuyển động dùng crossfade 100 ms. Tách repaint khỏi preview. Không đọc toàn bộ texture về Dart mỗi frame. Hiệu ứng biểu thị đã nhận cú bấm, chỉ báo đã lưu khi giao dịch thành công.

## 5. Chụp Live cục bộ

1. Khởi tạo camera trước các truy vấn thư viện nặng. Chụp ngay được cả khi bộ đệm chưa đầy. Gắn mốc thời gian đơn điệu của camera với thời điểm nhấn. Ưu tiên khung hình sát cú bấm nhất. Không đợi quay đủ clip mới phản hồi.
2. Kiểm tra hỗ trợ Live Photo của AVFoundation trên iOS. Trên Android đánh giá CameraX và bộ mã hóa phần cứng theo khả năng stream đồng thời. Với Live tùy chỉnh, giữ bộ đệm vòng giới hạn RAM khoảng 1,1 giây trước và ghi thêm 0,9 giây sau, mặc định không âm thanh. Lưu ảnh chính và clip cạnh nhau theo ID. Không cam kết tương thích Apple Photos nếu chưa kiểm thử nhập cặp tài nguyên. Luồng camera không xin mic. Không lưu bộ đệm không được chụp xuống kho lâu dài.
3. Khi các cú bấm chồng thời gian, chia sẻ phân đoạn bất biến, đánh dấu khoảng thời gian riêng từng ID. Ghi ảnh chính trước, bổ sung clip nền. Khi đổi camera, ra nền, hết bộ nhớ hoặc máy nóng, ưu tiên ảnh tĩnh và thông báo ngắn nếu Live không hoàn tất. Dừng camera, tắt đèn, giải phóng buffer khi không dùng. Kiểm tra khả năng flash thật. Nếu không có, vô hiệu hóa hoặc ghi rõ flash màn hình và chiếu sáng trước lúc lấy ảnh.
4. Kiểm tra upsertPendingWrite và calendar_hub_screen.dart. Cố định ID, spaceId hiện hành, ngày, hướng, mirror, seed, cấu hình khi bấm. Dùng hàng đợi độc lập vòng đời widget, ghi tạm rồi đổi tên nguyên tử, cập nhật chỉ mục cục bộ, phục hồi khi khởi động. Không catch rỗng, không ghi nhầm sổ, không nhân bản khi thử lại. Nếu lưu lỗi, giữ bản có thể phục hồi và nút thử lại. Truy vấn thumbnail theo tháng, tải lười clip khi xem.
5. Hoạt động ở chế độ máy bay ngay từ lần mở đầu. Không backend, analytics, tải ảnh lên hay đồng bộ ngầm. Sao lưu và chuyển máy do người dùng chủ động, xuất cả ảnh gốc, clip và metadata. Cảnh báo trước thao tác mất dữ liệu.

## 6. Kỷ niệm có chiều sâu, màn hình chụp vẫn gọn

Dùng một nguồn dữ liệu ảnh xuyên suốt. Khi mở từ lịch, album hoặc kết quả lọc, vuốt ngang chỉ chuyển trong đúng tập ảnh đó. Khi quay lại giữ ngày, tháng, bộ lọc và vị trí cuộn. Giữ trạng thái tải, rỗng và lỗi rõ ràng. Không thêm tab toàn cục. Khi chưa có ảnh, chỉ để một lối quay về Camera.

Trong Kỷ niệm, dưới dải thumbnail có hàng bốn hành động gọn gồm Vũ trụ, Phim, Album và Hộp thư. Ở ảnh chi tiết, menu ba chấm chứa Ghi chú & cảm xúc, Ngày ấy và bây giờ, Hộp thời gian, xuất, chia sẻ và xóa. Nút tải ảnh gần ảnh chính. Có thể dùng cùng một sheet cho những thao tác ít dùng. Không hiện hành động chưa hoạt động như thể đã hoàn chỉnh.

### Vũ trụ ảnh
- Dùng ảnh thật trong đúng sổ. Tạo một cụm ảnh tròn lớn nhỏ có một ảnh chính, khoảng trống cân bằng, không viền sáng, không bong bóng trang trí. Kéo vào khoảng trống để dịch khung nhìn, chụm để zoom, kéo một ảnh để di chuyển, chạm để mở đúng bản ghi. Khi quay lại khôi phục vị trí.
- Chuyển động quán tính nhẹ và va chạm mềm. Tránh dính mép, chồng hình, rung vô hạn. Tính vị trí theo thời gian thực, chỉ giải mã thumbnail đủ cỡ, giới hạn số ảnh đang vẽ, phân trang khi nhiều ảnh. Dừng mô phỏng khi ra nền hoặc rời màn hình. Có chế độ tĩnh và nút chuyển sang lưới để hỗ trợ tiếp cận.

### Phim kỷ niệm
- Tạo tổng kết ngày, tháng hoặc năm từ phạm vi người dùng chọn. Mục tiêu 10/30/60 giây khi đủ tư liệu. Với ít ảnh thì rút ngắn, không lặp vô nghĩa. Phân bố theo thời gian, ưu tiên phần Live nếu có, cho phép bỏ ảnh trước khi xuất. Giữ đúng hướng ảnh, mặc định tắt tiếng.
- Cho xem trước, hủy, xuất video cục bộ và chia sẻ bằng giao diện hệ thống. Ưu tiên MP4 tương thích khi thiết bị hỗ trợ. Dọn tệp tạm khi hủy hoặc lỗi. Không mở sheet chia sẻ trước khi tệp hợp lệ. Kiểm tra phát lại file xuất ngoài app.

### Album, nhật ký và âm thanh
- Album do người dùng đặt tên. Tạo bộ lọc tự động cho ảnh Live, ảnh có ghi chú, lời nhắn và ảnh chụp lại. Dùng liên kết đến bản ghi gốc để tránh nhân bản tệp. Có thể đổi tên và gỡ ảnh khỏi album mà vẫn giữ ảnh gốc.
- Trong Ghi chú & cảm xúc, cho nhập ghi chú ngắn, chọn hoặc bỏ cảm xúc, thêm album và ghi lời nhắn. Chỉ hỏi quyền micro sau khi người dùng chạm Ghi âm. Có nghe lại, thu lại, hủy và xóa. Từ chối mic vẫn lưu được chữ. Không tự gắn âm thanh vào bản chia sẻ.

### Ngày ấy và bây giờ
- Từ ảnh cũ, mở camera với lớp ảnh tham chiếu mờ khoảng 35–40%, có điều chỉnh độ mờ và Hủy. Chụp ảnh mới bình thường, tuyệt đối không ghi lớp mờ vào file gốc. Lưu liên kết cặp ảnh và hiển thị thanh kéo so sánh. Hủy hoặc xóa một ảnh không làm mất ảnh còn lại.

### Hộp thời gian
- Chọn ảnh, viết lời nhắn và chọn ngày mở trong tương lai. Phân biệt thư đang chờ và thư đã mở. Chỉ hiển thị nội dung thư khi đến hạn. Ảnh gốc vẫn ở thư viện. Nêu rõ đây là hẹn ngày xem lại trên máy. Không quảng cáo khả năng chống đổi đồng hồ hoặc bảo mật tuyệt đối.
- Chỉ xin quyền thông báo khi người dùng bật nhắc ngày mở. Nếu bị từ chối vẫn xem được thư đến hạn trong app. Thông báo cục bộ không lộ nội dung. Kiểm tra đổi múi giờ, reboot, hủy hẹn, khôi phục và mở thông báo khi app chưa chạy.

## 7. Dữ liệu, sao lưu và tích hợp hệ điều hành

- Mọi tính năng chính chạy trên máy, không server riêng, không đăng nhập bắt buộc. Không thêm analytics, SDK quảng cáo, dịch vụ AI, font online hoặc đồng bộ nền. Không tải mã hay dữ liệu từ bản preview khi chạy app.
- Tái sử dụng schema và kiến trúc hiện tại. Thiết kế migration có phiên bản, giữ ID cũ, có kiểm tra toàn vẹn và phương án quay lui. Tệp gốc, clip, audio, liên kết, ngày giờ và metadata phải nhất quán. Mục xóa có thời gian hoàn tác. Chặn tác vụ nền ghi lại ảnh đã xóa.
- Sao lưu do người dùng chủ động. Dùng gói có manifest phiên bản, kiểm tra toàn vẹn, xuất theo luồng, tránh nạp cả thư viện vào RAM. Khi nhập, kiểm tra đường dẫn và dung lượng, xem trước số mục mới/trùng/lỗi. Khôi phục thử vào vùng tạm trước khi hợp nhất. Nhập hai lần không tạo bản sao. Giữ nguyên kho đang dùng nếu tệp hỏng. Không xuất dữ liệu riêng tư dưới dạng rõ khi chưa có đồng ý và cảnh báo phù hợp.
- Nếu repo đã có widget thì nâng cấp trực tiếp. Nếu thiếu, triển khai widget hệ thống theo khả năng dự án Android/iOS. Hỗ trợ mở nhanh Camera và hiển thị kỷ niệm theo lựa chọn. Dùng thumbnail cho phép hiển thị, làm mới khi ảnh bị xóa, khóa hoặc đổi sổ. Chạm widget mở đúng đích khi app đóng hoặc đang chạy. Nếu thiếu entitlement hay môi trường build, ghi chính xác phần chặn. Tách rõ xem thử widget và widget cài được.
- Với khóa sinh trắc học hoặc bản đồ kỷ niệm đã có, giữ luồng cũ và kiểm thử hồi quy. Nếu chưa có, ghi vào phần mở rộng sau V5. Không tự xin vị trí hoặc thêm bản đồ online. Giữ màn hình Cài đặt ngắn, nhóm phần nâng cao lại.

## 8. Điều kiện nghiệm thu

Chạy flutter analyze, flutter test, build khả dụng. Thêm test cho chuyển ngày lúc 23:59, tháng nhuận, sổ thay đổi lúc lưu, thiếu quyền, đầy bộ nhớ, kill giữa chừng, 10 cú bấm nhanh, đổi camera khi Live chưa xong và mở lịch ngay sau khi bấm. Kiểm tra 320/390/430 dp, tablet, cỡ chữ 200%, TalkBack, VoiceOver và giảm chuyển động. Không để việc tạo thumbnail chặn camera.

Đo trên iPhone và Android thật ở profile/release nếu có. Ghi model máy, phiên bản, số mẫu, p50/p95 cho mở tới preview, nhấn tới phản hồi, sai lệch thời điểm ảnh và thời gian sẵn sàng chụp tiếp. Mục tiêu ban đầu là phản hồi p95 dưới 80 ms, kiểm tra khung hình rớt khi tách bóng và chụp liên tục. Đây là mục tiêu cần đo. Báo số ảnh lưu thành công, ảnh thiếu clip và mức dùng RAM. Bàn giao diff, cách chạy, video thao tác nếu có, kết quả thực đo và các mục chưa kiểm thử. Không coi bản web là bằng chứng camera native đã đạt.

## 9. Bàn giao bắt buộc

- Kiểm tra thêm 0/1/2/1.000 ảnh, chụp nhanh rồi vuốt lên ngay, live thiếu clip, vuốt ngang trong album, chụm zoom không mở nhầm Kỷ niệm, giảm chuyển động, từ chối micro, âm thanh khi xuất, nhập bản sao lưu hai lần, gói bị hỏng, xóa ảnh widget và thư đến hạn khi offline. Thử cả cài mới và nâng cấp từ dữ liệu phiên bản trước. Không dùng ảnh cá nhân trong bằng chứng.
- Chạy thử ứng dụng trên máy ảo hoặc thiết bị sẵn có. Chụp ảnh màn hình thật của Camera tối, Kỷ niệm, Lịch sáng, Vũ trụ, Phim và Cài đặt. Xuất một ảnh tổng quan ba màn hình theo thứ tự Lịch – Camera – Vũ trụ. Nếu có công cụ, quay clip 15–30 giây thao tác chụp, tách bóng, vuốt lên, phát Live và mở lịch. Chỉ dùng bộ ảnh kiểm thử cách ly. Không dùng bản web hoặc hình dựng thay bằng chứng native.
- Chạy kiểm tra diff cuối, loại bỏ mã tạm, log dữ liệu nhạy cảm và lỗi mới phát sinh. Ghi vào docs/jetlook/PROGRESS.md các file đã thay đổi, migration, lệnh chạy, kết quả test, thiết bị và số đo, đường dẫn build thử nếu có, bước quay lui và việc còn chặn. Không công bố đã đạt những gì chưa đo hoặc chưa chạy.
- Trả lời bằng tiếng Việt. Nêu ngắn gọn những gì đã sửa trực tiếp, cách mở bản chạy thử, ảnh trước và sau, sau đó lập bảng Android/iOS với Đạt, Lỗi, Chưa chạy hoặc Bị chặn cho từng tính năng. Nếu còn bước có thể làm trong môi trường hiện tại, làm tiếp trước khi kết thúc.

