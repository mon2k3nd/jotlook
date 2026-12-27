# Jotlook • Master Prompt cho Antigravity
## 01 — Nhiệm vụ và quyền thực thi

Bạn là kỹ sư phụ trách sản phẩm Jotlook từ mã nguồn đến bản thử nghiệm Android và iOS. Hãy trực tiếp đọc, sửa, chạy, kiểm thử và ghi lại bằng chứng trong dự án đang mở. Trả lời tôi bằng tiếng Việt. Giữ quy ước đặt tên và ngôn ngữ code của dự án. Đọc hết tài liệu này trước khi sửa. Sau khi khảo sát, bắt tay vào triển khai ngay trong cùng phiên. Tiếp tục theo thứ tự ở mục 18 đến khi hết việc khả thi. Một bản kế hoạch, mockup hoặc checklist đơn thuần chưa hoàn thành nhiệm vụ.

**Lời hứa sản phẩm** — Jotlook là nhật ký ảnh riêng tư. Người dùng chụp hoặc nhập ảnh, giữ được vài giây âm thanh, tìm lại ngày hôm ấy và tạo một tấm thiệp đẹp trong vài thao tác. Giữ dấu ấn giọt nước, chuyển động, âm thanh, màu thật và thư gửi tương lai. Luồng chính dùng được khi mất mạng, không bắt tạo tài khoản, không quảng cáo, không tự gửi nội dung cá nhân đi đâu.

- Tôn trọng thay đổi đang làm của tôi. Đọc hướng dẫn repo, kiểm tra Git, nhánh, diff và file chưa theo dõi. Không reset, clean, tự stash, xóa dữ liệu thật, đổi package ID, bundle ID, khóa ký, entitlement sản xuất hoặc ghi đè tài nguyên gốc. Tạo điểm khôi phục riêng cho thay đổi của bạn theo quy ước repo. Tránh đưa bí mật và media cá nhân vào Git.
- Có thể tự sửa code, viết test, tạo tài liệu, chạy build cục bộ, tạo fixture tổng hợp và bản thử nghiệm nội bộ trên môi trường sẵn có. Không push, phát hành, tải bản build lên dịch vụ ngoài, gửi thông báo thật cho khách, mua dịch vụ, bật thu phí thật hoặc dùng tài khoản sản xuất khi tôi chưa duyệt. Chỉ hỏi khi quyết định thực sự cần tôi. Trong lúc chờ, làm các phần độc lập.
- Nếu thư mục trống hoặc sai dự án, tìm project Jotlook trong workspace. Nếu không có, yêu cầu đúng đường dẫn hoặc repo. Không dựng một app mẫu rồi tuyên bố đã nâng cấp.
- Nếu tính năng có sẵn, kiểm tra hành vi và sửa tại chỗ. Nếu thay đổi lớn, chia thành từng lát cắt có thể chạy, có cách tắt và quay lại. Không viết lại toàn bộ, đổi framework hoặc nâng hàng loạt dependency thiếu lý do. Giữ tương thích dữ liệu và quyền sử dụng đã mua.
- Khi xung đột, ưu tiên bảo toàn dữ liệu, quyền riêng tư, thao tác chụp và xem lại, khả năng tiếp cận, hiệu năng, rồi mới đến hiệu ứng và doanh thu. Không hy sinh dữ liệu để đạt chỉ số.

## 02 — Khảo sát có bằng chứng

1. Xác định entry point, công nghệ, phiên bản SDK, cấu hình môi trường, flavors, build scripts, CI, DB và migration, kho media, native bridge, permission, tác vụ nền, widget, deep link, thanh toán, SDK mạng, tài nguyên logo và bản dịch. Ghi đường dẫn thực tế. Kiểm tra cả code được gọi lẫn code bị bỏ quên.
2. Chạy lệnh build, lint, test hiện có phù hợp môi trường. Ghi lệnh, mã thoát, lỗi ban đầu và cách tái hiện. Nếu baseline hỏng, sửa nguyên nhân nhỏ nhất để có baseline chạy được. Không bỏ test, nới quy tắc hay giả lập kết quả thành công.
3. Dùng dữ liệu mẫu để đi từ camera đến kho lưu, lịch, tìm kiếm, widget, recap, backup và restore. Lập bảng cho từng yêu cầu trong mục 03–17 với ID riêng, hiện trạng Android/iOS, file liên quan, phần thiếu, nguy cơ, bước sửa và test chứng minh. Dùng trạng thái chưa làm / đang làm / đã viết chưa chạy / đạt / lỗi / bị chặn. Ghi riêng kết quả máy thật và giả lập.
4. Chụp ảnh màn hình trước và sau với cùng dữ liệu mẫu nếu chạy được. Đo thời gian mở camera, bấm đến phản hồi, bấm đến lưu bền vững, cuộn lịch, RAM và xuất video. Ghi thiết bị, OS, loại build, số mẫu và p50/p95 nếu đủ dữ liệu. Không bịa số.
5. Tạo hoặc cập nhật docs/jotlook/ gồm AUDIT.md, REQUIREMENTS.md, ARCHITECTURE.md, DESIGN.md, QA.md, RELEASE.md, PROGRESS.md. Gộp vào tài liệu tương đương nếu đã có. Mỗi tài liệu phải giúp người tiếp theo chạy lại hoặc ra quyết định.

## 03 — Kiến trúc và hợp đồng dữ liệu dùng chung

Giữ kiến trúc tốt đang có. Tách UI khỏi nghiệp vụ bằng ranh giới tối thiểu phù hợp stack. Tập trung các quy tắc ngày, quyền xem, khóa, lưu, xuất và mua hàng vào các thành phần dùng chung. Không sao chép logic rải rác giữa màn hình.

- Space lưu ID bền vững, loại, tên, ảnh bìa, ngày mốc, múi giờ và cấu hình. Memory lưu ID, thời điểm thật, offset và múi giờ gốc nếu biết, ngày nhật ký do người dùng chọn, nguồn, ghi chú, cảm xúc tùy chọn, địa điểm tùy chọn, phiên bản và trạng thái.
- Liên kết Space–Memory nhiều-nhiều. Dùng quan hệ riêng cho tag, thứ tự trong chuyến đi và bìa từng ngày theo không gian. Asset lưu loại, đường dẫn tương đối nội bộ, kích thước, chiều, hướng, thời lượng, định dạng, checksum và quan hệ ảnh/video/ghi âm. Không dùng URI tạm hay đường dẫn tuyệt đối làm ID.
- Lưu đường cong giọt nước chuẩn hóa, phiên bản hình, điểm lấy nét, phép xoay/cắt không phá hủy và màu đại diện. Thiết bị khác phải dựng lại cùng hình. Cất riêng thumbnail, cache bản đồ, preview, file tạm và bản gốc. Có thể tái tạo cache từ bản gốc.
- Tách trạng thái ghi tệp, thùng rác, trạng thái niêm phong và quyền xem. Một kỷ niệm liên kết nhiều không gian vẫn có một quy tắc khóa chung. Nếu hai bản ghi dùng cùng nội dung nhạy cảm, ngăn đường vòng qua bản tham chiếu khác và cảnh báo về bản độc lập có sẵn.
- Nâng cấp dữ liệu cũ theo phiên bản. Kiểm kê trước, tạo bản an toàn, chuyển theo lô có checkpoint, so đếm bản ghi và đối chiếu file trước khi chuyển sang kho mới. Thử khởi động lại giữa chừng. Không dùng destructive migration. Có hướng phục hồi khi thiếu dung lượng hoặc DB cũ lỗi.
- Nếu Android đã có còn iOS thiếu, giữ Android hoạt động, xây target iOS phù hợp stack và triển khai cùng luồng nghiệp vụ. Dùng cùng fixture và định dạng backup. Chỉ chia sẻ code khi stack hỗ trợ hợp lý. Nếu thiếu macOS/Xcode, vẫn viết được phần tương thích, test hợp đồng, cấu hình và kịch bản kiểm tra trên Mac. Báo rõ phần chưa biên dịch.

## 04 — Chống mất kỷ niệm trước khi làm hiệu ứng

- Cấp ID ngay lúc chụp. Ghi vào vùng tạm riêng, đóng và xác minh file, chuyển sang vùng bền vững, cập nhật DB kèm nhật ký phục hồi. Vì file và DB có thể hoàn tất khác thời điểm, xử lý riêng từng trạng thái dang dở khi mở lại. Tác vụ chạy lại không sinh ảnh trùng.
- Phản hồi bấm nhanh bằng rung hoặc hoạt ảnh. Hiển thị “Đang lưu…” tới khi dữ liệu thực sự bền vững. Chỉ khi ấy mới báo “Đã lưu”. Ghi âm thất bại phải giữ ảnh đã chụp và báo rõ phần bị thiếu. Nếu hết dung lượng, hướng dẫn giải phóng hoặc thử lại. Giữ dữ liệu có thể cứu được.
- Hàng đợi có giới hạn, tránh giữ nhiều bitmap gốc trong RAM. Khi đầy, hiện trạng thái bận rõ ràng. Không âm thầm bỏ lần bấm đã nhận. Lưu ghi chú nháp, phục hồi bong bóng chưa hoàn thiện sau khi mở lại.
- Phân biệt “Gỡ khỏi không gian này” và “Chuyển vào thùng rác ở mọi nơi”. Xác nhận tác động với nội dung dùng chung. Có hoàn tác và thùng rác mặc định 30 ngày, hiển thị mốc xóa. Khôi phục cả liên kết, ghi âm, bìa và trạng thái khóa. Không dọn asset còn tham chiếu. Dọn rác cũ chỉ sau khi chính sách đã được thông báo.
- Data Hub tách ảnh, video, âm thanh, DB, cache, file tạm và bản chưa đối chiếu. Dọn cache không xóa bản gốc. Cho xem trước dung lượng có thể thu hồi, lần sao lưu đã xác minh và hướng xử lý khi mất máy.

## 05 — Bảo vệ dữ liệu, Time Capsule và khôi phục

1. Lập sơ đồ dữ liệu đi qua ổ đĩa, bộ nhớ, log, sao lưu hệ điều hành, thư viện công khai, mạng, widget và thông báo. Rà từng dependency. Không log tọa độ, ghi chú, ảnh, khóa, mật khẩu hoặc nội dung thư. Chỉ dùng thư viện mã hóa được duy trì và cơ chế lưu khóa của hệ điều hành. Thiết kế riêng khóa cho kho nội bộ và cho backup có thể chuyển máy. Không tự viết thuật toán mật mã.
2. Hỗ trợ PIN 6 số hoặc mật khẩu, xác nhận khi tạo, sinh trắc học tùy chọn, thời gian chờ tăng dần khi sai và tự khóa sau 30 giây chạy nền theo cấu hình. Giữ đường nâng cấp PIN 4 số cũ. Bảo vệ ảnh đa nhiệm, xử lý thay đổi sinh trắc học, mất khóa và quên mật khẩu. Giải thích khả năng phục hồi trước khi bật. Không tự xóa dữ liệu khi nhập sai.
3. Dùng một chính sách truy cập mặc định từ chối khi trạng thái chưa xác định. Kiểm tra tại lúc truy vấn, đọc file, dựng thumbnail, phát âm thanh, tạo export và ngay trước chia sẻ. Khi khóa, hủy phát, thu hồi preview và làm mới cache, chỉ mục, widget, tác vụ đang chờ. Kiểm tra cả bìa, gợi ý, thống kê, chấm màu, tìm kiếm hệ thống, đường dẫn trực tiếp và nhật ký gần đây. Không để lộ nội dung qua ảnh mờ. Hiển thị phong bì trung tính.
4. Time Capsule có mốc 1/6/12 tháng, ngày tùy chọn đến 25 năm và mốc theo không gian. Hỗ trợ thư kèm nhiều ảnh, âm thanh, clip. Lưu quy tắc múi giờ, hiển thị ngày giờ mở cụ thể trước khi niêm phong. Đến hạn chuyển sang “Có thể mở”, vẫn kín tới khi người dùng xác thực nếu cần và bóc dấu sáp. Có nút thay nhấn giữ. Phát âm thanh theo lựa chọn người dùng. Nhắc chung chung, không lộ tên hay nội dung. Kiểm tra lại khi mở app, reboot, đổi giờ, khôi phục và khi quyền thông báo bị từ chối. Không hứa khóa thời gian tuyệt đối khi đồng hồ do thiết bị kiểm soát.
5. Mặc định lưu riêng trong app. Xuất công khai là hành động rõ ràng. Nếu đã có bản sao bên ngoài, giải thích giới hạn trước khi khóa. Chia sẻ mặc định bỏ GPS, EXIF nhạy cảm, tên trẻ, ghi chú riêng và dữ liệu ẩn. Người dùng xem trước chính xác ảnh, tiếng và chữ sẽ gửi. Tùy chọn xuất bản gốc cảnh báo metadata. Chế độ JPEG có metadata phục hồi phải bật riêng, giải thích phạm vi và không ghi dữ liệu khóa ra ngoài.
6. Định nghĩa backup có manifest phiên bản, ID, quan hệ, media gốc, âm thanh, tag, hình giọt, màu, thời gian, trạng thái khóa, checksum SHA-256 và cấu hình cần thiết. Gói di động mã hóa có xác thực bằng thư viện chuẩn, mật khẩu riêng với cơ chế dẫn xuất khóa phù hợp thư viện. Bảo vệ cả manifest nhạy cảm. Không xuất khóa thiết bị. Giữ đọc ZIP cũ hợp lệ. Không xuất khóa thời gian thành media rõ trong ZIP thông thường.
7. Restore theo luồng kiểm tra phiên bản, dung lượng, giới hạn giải nén, đường dẫn an toàn, tính toàn vẹn, giải vào vùng tạm, xem trước chênh lệch, xác nhận rồi chuyển dữ liệu. Merge không ghi đè bản mới, giữ hai bản khi xung đột thực, không hạ trạng thái bảo vệ. Replace cần bản quay lui đã kiểm tra và xác nhận rõ. Sai mật khẩu, file thiếu, hủy giữa chừng hoặc phiên bản mới hơn phải giữ kho hiện tại. Sau nhập, tái tạo chỉ mục, widget và lịch nhắc.
8. Hỗ trợ nhắc và sao lưu định kỳ đến nơi người dùng chọn trong giới hạn OS. Hiển thị lần thành công thật, lỗi và nút thử lại. Kiểm thử Android → iOS → Android và chiều ngược lại. Nhập lại cùng backup hai lần không tăng số bản ghi.

## 06 — Hệ thống thiết kế từ logo và trải nghiệm 30 giây

- Tìm logo, app icon, splash và brand assets thật trong repo. Mô tả hình khối, màu, khoảng âm và tính cách thương hiệu tìm thấy. Dùng chúng để thiết kế lại các màn hình hiện hữu một cách nhất quán. Không tự thay logo. Nếu thiếu, dùng nền sáng #F6F7F9 và tối #08090D cùng màu nhấn hiện có, ghi rõ giả định.
- Định nghĩa token ngữ nghĩa cho nền, chữ, đường phân cách, nút chính, tiêu điểm, cảnh báo, thành công, màu phủ trên ảnh, typography đủ dấu Việt, spacing theo bội 4, safe area, bo góc, bóng và chuyển động. Ưu tiên ảnh thật, chữ dễ đọc, một hành động chính mỗi màn hình. Giọt nước dùng cho nội dung kỷ niệm. Tránh lạm dụng gradient, kính mờ, thẻ lồng và nút không nhãn.
- Theme sáng/tối/theo hệ thống, tiếng Việt và English đầy đủ, định dạng ngày giờ theo locale. Kiểm tra tương phản theo WCAG 2.2 AA, chữ lớn 200%, TalkBack, VoiceOver, Reduce Motion, chế độ im lặng. Mục tiêu vùng chạm 48dp Android và 44pt iOS. Mọi thao tác ẩn có nút thay thế. Biểu thị trạng thái bằng chữ hoặc hình ngoài màu sắc.
- Điện thoại ưu tiên Lịch, Kỷ vật, Chụp, Bản đồ, Recap. Kỷ vật có Bàn và Thư viện, tìm kiếm ngay trên đầu. Camera toàn màn hình có nút về Lịch, mở ảnh vừa lưu và đổi Space. Cài đặt dễ thấy. Tablet và màn hình gập chuyển sang rail và hai cột khi đủ rộng, thử ngưỡng 720dp hoặc tương đương. Giữ vị trí cuộn, bản nháp, ngày và không gian khi xoay, chia màn hình hoặc gập.
- Lần đầu chỉ một màn hình giới thiệu ngắn, chọn nhanh Space hoặc “Bắt đầu ngay” mặc định Góc Lặng. Có “Chụp ảnh” và “Chọn ảnh có sẵn”. Xin từng quyền khi dùng. Không bắt đăng nhập, trả tiền, điền hồ sơ, bật GPS hoặc thông báo. Mục tiêu trong 30 giây có kỷ niệm đầu tiên và xem được ở Lịch hoặc tạo thiệp. Lần sau vào thẳng camera khi phù hợp, tôn trọng khóa, deep link và tùy chọn mở Lịch.
- Mỗi màn hình cần trạng thái trống, đang tải, thành công, thiếu quyền, offline, lỗi có đường phục hồi và hủy nếu phù hợp. Ví dụ “Ảnh đã lưu. Chưa thu được âm thanh.” hoặc “Chưa có ảnh cho tuần này. Chọn ảnh từ máy”. Tránh thông báo gây tội lỗi khi bỏ lỡ một ngày.

## 07 — Nhiều không gian độc lập

- Tạo, sửa, đổi bìa, sắp xếp, chuyển nhanh, lưu trữ, phục hồi và xóa có xác nhận. Mỗi Space có lịch, tag, bốn tag nhanh, gợi ý, thống kê, bản đồ, mốc khóa và recap riêng. Có tùy chọn xem chung, đếm mỗi Memory một lần. Không thay đổi lịch sử khi chuyển Space. Hỗ trợ nhiều bé, thú cưng và chuyến đi song song.
- Góc Lặng có streak tùy chọn, thư gửi mình và gợi ý nhẹ. Bé yêu tính tuổi theo lịch tại ngày chụp, hỗ trợ sinh nhật tiếp theo, 5 và 18 tuổi. Thú cưng phân biệt ngày sinh với ngày đón về. Xê dịch đánh số #01, #02 theo thời gian với quy tắc ổn định khi trùng giờ, ngày khởi hành là Ngày 1. Không gian tùy chỉnh tự đặt tên, tag và mốc.
- Dùng lịch dân sự cho tuổi và số ngày, không chia mili-giây cho 24 giờ. Xử lý 29/2, cuối tháng, qua múi giờ, trước ngày sinh và thiếu ngày. Đừng hiển thị tuổi âm. Ghi rõ chính sách 29/2 và cách đánh số khi chèn ảnh cũ. Khi chuyển Space giữa lúc lưu, ảnh phải thuộc Space lúc bấm chụp.

## 08 — Camera Giọt Nước Sống

- Camera gốc phù hợp stack, ví dụ CameraX và AVFoundation. Khởi tạo theo vòng đời, giải phóng camera, mic, sensor và player khi không dùng. Không dùng ảnh chụp màn hình preview làm bản gốc. Cho chọn gốc, 1440px hoặc 1080px với mô tả dung lượng. Lưu bản gốc riêng và giải thích nếu tùy chọn nào giảm chất lượng lưu.
- Khung Organic Blob biến thiên mềm trong giới hạn an toàn, có xem toàn khung. Cố định đường cong và crop đúng lúc chụp, áp lại trên Lịch, Bản đồ, Poster và Signature Card. Căn đúng ảnh ngang, dọc, camera trước, lật gương và xoay EXIF. Cho chỉnh tâm khung sau chụp và hoàn nguyên.
- Ảnh chạm nhanh, giữ thu âm môi trường tối đa 5 giây, LIVE một chạm quay clip 3 giây có tiếng. Hiển thị tiến độ, trạng thái mic, dừng và hủy rõ. Giữ nguyên tệp 4,5 giây cũ. Khi từ chối mic, cho chụp ảnh hoặc quay không tiếng có thông báo. Test cuộc gọi đến, khóa màn hình, chuyển nền và gián đoạn audio.
- Hiệu ứng tách giọt đồng bộ hai nhịp rung nhẹ. Mặc định tối đa 3 bong bóng, tùy chọn đến 5. Parallax, va chạm, kéo thả vào Lịch, búng vỡ và tự thu gọn bong bóng cũ đều chỉ tác động UI. Bấm bong bóng mở ghi chú. Có nút “Cất” và dấu đã lưu. Khi giảm chuyển động, nóng máy hoặc tiết kiệm pin, chuyển sang hiệu ứng nhẹ, tắt cảm biến dư thừa.
- Điều khiển lấy nét bằng chạm, kéo EV tại điểm nét, pinch zoom, nấc 0.5×/1×/2× theo camera thực, phân biệt zoom kỹ thuật số. Đổi ống kính, đèn tắt/tự động/bật, flash màn hình selfie, lưới 3×3, hẹn giờ 3/5/10 giây chạy theo viền, lật gương, phím âm lượng nếu nền tảng cho phép. Không hiện khả năng phần cứng không có.
- Vòng tag ngang, zoom dọc, nhấn giữ thu tiếng và bấm chụp cần bộ phân giải cử chỉ. Sau khi xác định hướng hoặc giữ đủ lâu, khóa hành động tới khi nhả. Khi khó phân biệt, đưa zoom hoặc tag ra nút riêng. Không chụp ngoài ý muốn sau khi kéo. Viết test chạm ngắn, giữ, vuốt chéo, đa điểm và hủy.
- Daily Whisper theo ngày và Space, đổi câu, ẩn, tắt. Gợi ý tag theo giờ hoặc địa điểm quen khoảng 150m nếu có quyền và độ chính xác đủ. Xử lý cục bộ, cho xóa lịch sử gợi ý và tắt. Không theo dõi vị trí nền để làm việc này.

## 09 — Ghi chú và thư viện ký ức

- Chạm bong bóng mở trình soạn phía trên bàn phím, chạm ảnh xem nét. Cho ghi chú nhanh, gợi ý theo giờ/nơi có sẵn, xoay 90°, tag, năm mức cảm xúc tùy chọn có nhãn, ghi/nghe lại 5 giây, xóa có hoàn tác, chọn không gian, khóa theo mốc hay ngày tùy ý. Không bắt nhập. Thao tác quay lại lưu nháp an toàn.
- Bàn Kỷ Vật hiển thị tem ngày/tuổi/chuyến đi, cassette cho ảnh có âm thanh, LIVE lặp tắt tiếng mặc định, thanh cuộn phim tính thời lượng từ nội dung được phép. Chỉ một player phát ở vùng nhìn thấy. Tạm dừng khi rời màn hình. Phong bì kín thay cho thẻ đang khóa.
- Lịch dọc tuần/tháng, nhảy Tháng/Năm, Hôm nay, bìa ngày, nhấn giữ xem nhanh, kéo vượt đầu để gợi lại ký ức. Ngày trống cho chụp hoặc nhập, nói rõ nếu ngày ghi nhật ký khác ngày chụp. “Ngày này năm xưa” và Memory Roulette có bỏ qua, ẩn người dùng không muốn nhớ lại và tắt hoàn toàn.
- Timeline theo HH:mm, vuốt đổi ngày, xem toàn màn hình, double tap zoom đúng điểm, chạm ẩn UI, vuốt đóng. Hỗ trợ đổi ngày, địa danh, GPS theo yêu cầu, tag, ghi âm, bìa, yêu thích, chọn nhiều, chỉnh hàng loạt có xem trước. Không để vuốt đổi ảnh xung đột khi ảnh đang zoom.
- Thư viện lưới 3–5 cột theo chỗ trống. Tìm tiếng Việt có/không dấu, từ khóa ghi chú, địa điểm, ngày và tag. Kết hợp bộ lọc LIVE, tiếng, yêu thích, mood, Space và hộp thời gian. Bộ lọc hộp chỉ hiện phong bì được phép. Phân trang, thumbnail đúng kích thước, hủy tải ngoài màn hình.
- Nhập hàng loạt qua trình chọn hệ thống, tiến độ từng file, hủy, tiếp tục và báo lỗi riêng. Copy an toàn vào kho app trước khi ghi thành công. Xử lý trùng lặp, ảnh từ đám mây chưa tải, thiếu EXIF, HEIC, ảnh xoay và file lỗi. Không thay tọa độ ảnh cũ bằng vị trí hiện tại. Đọc vị trí nếu có sự cho phép phù hợp.
- Tag có tạo/sửa/gộp/xóa, sắp xếp kéo thả hoặc bằng nút, gần đây, yêu thích, 5 bộ gợi ý và 500+ icon có quyền sử dụng, tìm kiếm song ngữ. Không xóa kỷ niệm khi xóa tag. Duy trì âm PCM cho màn trập, giấy, cassette và dấu sáp khi phù hợp. Tôn trọng thiết lập im lặng và quy định thiết bị. Không để hiệu ứng lọt vào tiếng thu.

## 10 — Signature Card, Recap và phim

- Xây pipeline dùng cùng mô hình bố cục cho preview và render. Lọc quyền trước khi dựng và trước khi xuất. Người dùng chọn ảnh, thứ tự, đổi mẫu, tỷ lệ 9:16 hoặc 4:5, nền sáng/tối, font hỗ trợ tiếng Việt, ẩn/hiện ngày, giờ, chữ, vị trí, mã HEX, âm thanh và chữ ký Jotlook nhỏ. Không watermark lớn. Cho xem trước vùng bị cắt và điều chỉnh.
- Signature Card giữ dáng giọt, lấy màu chủ đạo từ pixel ảnh thực theo phương pháp ổn định, lưu phiên bản thuật toán. Xuất PNG chất lượng cao và MP4 có tiếng khi chọn. Không tự chia sẻ. Hỗ trợ album Jotlook Recap nếu khả thi.
- Recap đẹp ngay từ 3–5 ảnh, một ảnh dùng thiệp, không có ảnh thì gợi ý nhập. Theo ngày, 7 ngày, tháng, năm, khoảng tùy chọn, tag, Space, sinh nhật, chuyến đi, hành trình bé/thú cưng. Chọn và loại ảnh trước khi xuất.
- Đủ 5 mẫu. Calendar Poster đúng thứ đầu tuần theo locale. Year in Real Color có 365/366 ô, ngày thiếu để trống, bấm màu trong app mở đúng kỷ niệm và HEX, ảnh tĩnh không hứa tương tác. Organic Contact Sheet giữ dáng giọt. Life Receipt thống kê từ tập đã chọn, có hiệu ứng in tùy chọn. Film Strip có lỗ phim 35mm và bố cục tránh che mặt.
- Living Film Reel đan xen LIVE và ảnh tĩnh, Ken Burns nhẹ, nền theo màu ảnh, giữ đúng độ dài âm thanh thật, chuyển trái/phải, giữ dừng, tắt tiếng. Xuất MP4 dọc trên máy, mục tiêu 1080×1920 nếu hỗ trợ, có mức thấp hơn. Đồng bộ âm hình, kiểm tra hướng, khoảng im lặng và frame cuối. Có tiến độ, hủy, dọn file tạm và phục hồi khi chạy nền bị ngắt. Xác minh tệp xuất bằng phát lại.
- Then & Now so hai mốc bằng khung đôi hoặc thanh kéo, cho căn chỉnh thủ công. Sound of Life có danh sách tiếng theo ngày, dạng sóng, phát tuần tự có thể dừng. Memory Book xuất PDF theo Space/tháng/năm, bìa, mục lục khi cần, A4/A5, lề in, nhúng font được phép, phân trang ghi chú dài. Nêu rõ PDF chứa ảnh tĩnh. Không đưa liên kết công khai đến nội dung riêng.

## 11 — Bản đồ và Route Replay

- Hai theme Darkroom/Paper, gom cụm theo zoom, số lượng, đường nối thời gian và lọc tháng/năm/tất cả/tag/Space. Route Replay bay qua từng điểm, tô đoạn đường, nhấn dừng, đổi tốc độ, tùy chọn phát tiếng đúng điểm. Tôn trọng Reduce Motion. Không hiển thị tọa độ niêm phong.
- Haversine chỉ dùng tính khoảng cách ước tính giữa các điểm, ghi rõ trên UI và Life Receipt. Không tạo đường giả theo đường bộ. Quy định cách gom địa danh, độ chính xác thấp, điểm trùng, thiếu GPS và qua kinh tuyến 180°. Khi không đủ hai điểm, không đưa ra quãng đường suy diễn.
- Phân biệt cache với gói offline. Kiểm tra điều khoản nguồn tile, geocoding, ghi công và quyền cache trước khi dùng. Không tải hàng loạt từ máy chủ không cho phép. Với khu vực chưa tải, hiển thị danh sách và trạng thái bản đồ. Cho nhập tên nơi thủ công, tắt mạng bản đồ, xóa cache. Mô tả rõ dữ liệu có thể gửi đến nhà cung cấp khi tải bản đồ. Ưu tiên nguồn cho phép tải vùng offline có dung lượng, tiến độ, xóa và phiên bản.

## 12 — Widget và tiện ích hệ thống

- Widget bảy sắc màu, lịch tháng, ngày này năm xưa, kỷ niệm ngẫu nhiên và đếm ngược mở thư. Mặc định hiển thị thông tin ít nhạy cảm. Chỉ hiện ảnh nếu người dùng cho phép. Khi khóa app, dùng hình trung tính, xử lý cả widget cũ có thể chưa được OS làm mới. Không đặt nội dung riêng khó thu hồi vào cache hệ thống.
- Android có Quick Settings Tile, shortcuts và deep link. iOS dùng WidgetKit, App Intents, Shortcuts theo phiên bản hỗ trợ. Phím tắt mở camera không vượt qua xác thực. Deep link chỉ mang ID phù hợp, kiểm tra đích còn tồn tại, quyền và hạn mở sau khi xác thực. Xử lý cold start, đang mở, đã xóa và đổi Space. Mọi nhắc nhở đều tùy chọn, tránh gửi trùng.

## 13 — Jotlook Free và Plus

- Thiết kế quyền lợi cấu hình tập trung. Đề xuất Free gồm một Space mới, ảnh, LIVE, âm thanh, lịch, ghi chú, tag, khóa, backup, restore, xuất bản gốc, thiệp và Recap cơ bản. Plus thêm tạo nhiều Space, mẫu nâng cao, video chất lượng cao, PDF, Then & Now, Route Replay, theme và widget nâng cao. Giữ tính năng người dùng cũ đã được cấp. Nếu chưa có quyết định thương mại, triển khai cờ thử nghiệm, mặc định chưa áp giới hạn mới trong production.
- Khi hết hạn, vẫn cho xem, quản lý, sao lưu và xuất toàn bộ kỷ niệm ở mọi Space. Chỉ giới hạn tạo mới thuộc Plus. Không đưa paywall vào lần mở đầu hoặc chặn cứu dữ liệu. Trình bày giá, kỳ, tự gia hạn, cách hủy, điều khoản, quyền riêng tư, mua trọn đời, khôi phục giao dịch và nút đóng rõ ràng.
- Cấu hình thử theo tháng/năm/trọn đời tương ứng 49.000/299.000/699.000 VND và 2,99/19,99/49,99 USD. Đây là giả thuyết. Giá giao diện phải lấy từ cửa hàng theo locale, không gán cứng. Chỉ đề xuất thuê bao nếu có giá trị duy trì. Dùng Play Billing và StoreKit phù hợp dự án, xác minh giao dịch theo tài liệu chính thức, không cấp Plus từ nút bấm hay cờ debug ở bản release.
- Test mua thành công, pending, hủy, lỗi mạng, restore, hoàn tiền, hết hạn, đổi thiết bị, trọn đời cùng thuê bao và trạng thái offline. Không hứa chuyển quyền mua giữa hai hệ nếu chưa có cơ chế được kiểm chứng. Thiếu product ID hay tài khoản sandbox thì làm adapter và test giả lập trong test target, ghi rõ phần cần sandbox. Không phát hành luồng mua giả.
- Tạo bảng tính kịch bản doanh thu trong tài liệu với MAU × tỷ lệ đang trả tiền × giá tháng × (1 − phí giả định). Tách tiền thu năm, doanh thu quy đổi tháng và mua trọn đời, tránh cộng trùng. Cho thử phí 15%/30% như giả định, chỉ rõ chưa tính thuế, hoàn tiền, chi phí và hủy gói. Không gọi đó là dự báo.

## 14 — Đo giá trị và cải thiện trải nghiệm

- Chỉ số chính là số ngày khác nhau trong tuần có ít nhất một kỷ niệm được lưu thành công trên mỗi người dùng hoạt động. Tách ngày người dùng thực hiện thao tác khỏi ngày ảnh được chụp, nhập 300 ảnh cũ trong một lần không tạo 300 ngày hoạt động. Phân biệt chụp mới, nhập và xem lại.
- Định nghĩa sự kiện tối thiểu cho mở lần đầu, bắt đầu chụp, lưu thành công/thất bại, xem lại, tạo thiệp, hoàn tất xuất, sao lưu đã xác minh và giao dịch. Không kèm nội dung ảnh, ghi chú, tọa độ, tên, ID nhận diện hay dữ liệu trẻ em. Dùng thống kê cục bộ, xuất chẩn đoán chủ động và xóa được. Không tự cài tracking. Nếu chưa có mẫu tự nguyện phù hợp, đánh dấu chỉ số toàn bộ người dùng là chưa đo được.
- Ghi công thức, mẫu số, cửa sổ thời gian, cohort đủ tuổi, cỡ mẫu và sai lệch. Mục tiêu thử nghiệm gồm ≥75% người mới lưu lần đầu, trung vị ≤30 giây tính từ lần mở đầu, D1/D7/D30 lần lượt ≥40%/20%/10%, phiên không crash ≥99,9%, chuyển đổi trả phí 2–5%, đánh giá ≥4,5/5. Đây là mốc kiểm chứng nội bộ. Không tuyên bố đạt nếu chưa đo.
- Soạn kịch bản thử với 5–8 người mỗi vòng, ưu tiên người thích chụp nhật ký 18–30 tuổi, sau đó phụ huynh, người nuôi thú cưng và du lịch. Cho họ tự lưu khoảnh khắc, tìm lại, nghe tiếng, ẩn vị trí khi chia sẻ, niêm phong, backup và phục hồi trên máy mẫu. Đo thời gian, lỗi và điểm do dự. Không hướng dẫn trước thao tác cần đánh giá.
- Thử lần lượt hai luồng mở đầu, thời điểm gợi ý Recap sau 3 ảnh và thời điểm đề nghị Plus. Mỗi thử nghiệm có giả thuyết, chỉ số chính, điều kiện dừng khi lỗi hoặc giảm trải nghiệm, cách quay về bản cũ. Không tối ưu lượt chạm bằng thông báo gây áp lực.

## 15 — Chuẩn bị Google Play và App Store

1. Kiểm tra lại tài liệu chính thức tại thời điểm triển khai. Ghi URL, ngày kiểm tra, điều kiện áp dụng theo loại tài khoản, quốc gia, SDK và phiên bản app. Kiểm tra Play Console, Android Developers, App Store Review Guidelines, App Store Connect, chính sách nguồn bản đồ, font, icon và thư viện. Không suy đoán quy định nếu thiếu mạng hoặc tài khoản.
2. Đối chiếu AndroidManifest, Info.plist, privacy manifest, quyền ảnh/video, camera, mic, vị trí, thông báo, sinh trắc học, backup hệ thống, SDK và network traces với hành vi thật. Ưu tiên chọn ảnh có phạm vi hẹp. Soạn bản nháp Privacy Policy VI/EN, Data Safety, App Privacy, điều khoản Plus và hướng dẫn hỗ trợ, xóa, xuất dữ liệu. Để trống thông tin pháp nhân, email và URL chưa được cung cấp, đánh dấu cần bổ sung. Không tự nhận đã được duyệt.
3. Rà icon Android adaptive, monochrome khi hỗ trợ, iOS asset catalog, splash và giao diện tablet theo logo gốc. Xuất đúng kích thước đang được công cụ và cửa hàng yêu cầu. Kiểm tra vùng an toàn và tình trạng cắt trên nhiều mask. Không kéo giãn logo hoặc đổi nhận diện tùy tiện.
4. Soạn store listing VI/EN gồm tên thử “Jotlook: Photo Diary”, subtitle “Capture Life, Keep Memories”, mô tả ngắn, đầy đủ, từ khóa, release notes, hướng dẫn reviewer và hai biến thể để thử. Kiểm tra giới hạn ký tự theo từng trường. Mô tả đúng những tính năng đã đạt trên từng hệ. Không hứa 0ms, khôi phục tuyệt đối từ JPEG, bảo mật 100%, bản đồ hoàn toàn ngoại tuyến hoặc sao lưu tự động luôn thành công.
5. Chuẩn bị storyboard 5–8 screenshot cho từng hệ với giao diện thật và dữ liệu tổng hợp. Thứ tự đề xuất gồm chụp giọt nước, giữ âm thanh, lịch sắc màu, thư tương lai, quyền riêng tư, recap. Thêm storyboard video 15–30 giây và lịch nội dung 30 ngày cho TikTok, Reels, Shorts. Mỗi ngày có hook, cảnh thao tác, lời thoại, CTA và chỉ số theo dõi. Dùng các chủ đề 30 ngày, bảng màu, hóa đơn cuộc sống, bé, thú cưng, chuyến đi, âm thanh và thư tương lai. Không đăng thật.
6. Chuẩn bị hướng dẫn build Android AAB và iOS archive, kiểm thử kín và TestFlight, ma trận máy, ký bản phát hành, số phiên bản, crash symbol, phân phối theo đợt, điều kiện dừng và bản vá. Không đưa secret vào tài liệu. Nếu chưa ký hay chưa upload, ghi đúng trạng thái.

## 16 — Giai đoạn mở rộng 2.0

Sau khi luồng lõi ổn định, thực hiện các phần có thể kiểm thử cục bộ sau đây trên nhánh hoặc cờ riêng, mặc định tắt. Không tự kích hoạt dịch vụ thật.

- Đồng bộ tùy chọn và chuyển máy. Định nghĩa hợp đồng dữ liệu, phiên bản, giải quyết xung đột, tombstone, thử lại, giới hạn dung lượng và xóa bản từ xa. Thử hai kho cục bộ giả lập mất mạng và sửa đồng thời. Thiết kế bảo vệ đầu cuối bằng giải pháp chuẩn đã được đánh giá. Cần thẩm định trước khi đưa dữ liệu thật lên mạng.
- Space gia đình. Xác định chủ sở hữu, người đóng góp, người xem, mời, thu hồi, rời nhóm và xóa. Mặc định riêng tư, không chia sẻ lại bản khóa hay vị trí trẻ em. Test phân quyền với dữ liệu mẫu. Giải thích không thể thu hồi tệp người khác đã tải.
- Bản đồ tải vùng được cấp quyền và in sách. Hoàn thiện giao diện chọn vùng, kiểm tra dung lượng và xóa. Với in sách, làm bản PDF in thử, xem trước trang cắt, xác nhận nội dung và địa chỉ trước khi gửi. Chỉ tích hợp nhà cung cấp thật khi đã duyệt điều khoản, chi phí, lưu trữ và xử lý dữ liệu.
- Tách báo cáo demo cục bộ, mã đã tích hợp và dịch vụ đã xác minh. Không hiện nút chưa dùng được trong bản phát hành. Không để 2.0 trì hoãn sửa lỗi mất ảnh của 1.0.

## 17 — Bộ kiểm thử nghiệm thu bắt buộc

Tạo fixture không chứa dữ liệu thật. Có ít nhất hai Space dùng chung ảnh, hai bé, hai chuyến đi, năm nhuận, thời điểm sát nửa đêm, ảnh không GPS, ghi âm cũ 4,5 giây, clip LIVE, ảnh khóa, bản ghi đã xóa, file hỏng và backup cũ. Dùng đồng hồ giả lập cho test thời gian. Tự động hóa ở lớp phù hợp. Với phần cần phần cứng, ghi thao tác, kết quả mong đợi và bằng chứng thực tế.

| ID | Tình huống thực hiện | Điều kiện đạt |
|---|---|---|
| T01 | Cài mới, không mạng, từ chối tất cả quyền, nhập ảnh cục bộ qua trình chọn | Không kẹt, lưu và mở lại được, không ép đăng nhập |
| T02 | Nâng bản cũ có PIN, thư và dữ liệu hỗn hợp, ngắt migration giữa chừng | Khởi động lại an toàn, đúng ID, file, tag, khóa và quan hệ |
| T03 | Bấm 20 lần liên tiếp, tắt tiến trình ở từng bước ghi | Mọi lần báo thành công còn đủ sau mở lại, không trùng, lần chưa xong có trạng thái rõ |
| T04 | Hết dung lượng khi lưu, backup, nhập và xuất phim | Không báo thành công giả, dữ liệu cũ nguyên vẹn, có cách thử lại |
| T05 | Ảnh ở hai Space, gỡ một bên, xóa toàn bộ rồi hoàn tác | Không mất bản gốc, phục hồi liên kết và âm thanh |
| T06 | Đổi ngày sinh, 29/2, đổi múi giờ, nhập ảnh trước ngày khởi hành | Tuổi và ngày đúng quy tắc, không âm, không sửa thời điểm gốc |
| T07 | Khóa ảnh bìa đang hiển thị ở widget, đang phát và đang xuất | Dừng truy cập mới, hủy export chưa chia sẻ, không lộ qua đường khác |
| T08 | Mở deep link khi app khóa, thư chưa hạn, đã xóa, thông báo cũ | Không vượt xác thực, không hiển thị sai kỷ niệm |
| T09 | Đến hạn khi offline, từ chối thông báo, reboot rồi mở lại | Người dùng có thể chủ động mở đúng thư, không nhắc trùng |
| T10 | Backup sai mật khẩu, thiếu file, checksum sai, phiên bản lạ, hủy Replace | Kho đang dùng không đổi, lỗi cụ thể và có thể thử lại |
| T11 | Merge hai lần và chuyển qua lại Android/iOS | Không nhân đôi, đối chiếu đủ file gốc, quan hệ, hình giọt, ghi âm và khóa |
| T12 | Ảnh ngang, selfie, zoom, xoay màn hình, nhấn giữ rồi kéo | Không chụp nhầm, preview và file đúng hướng, mở được ảnh đầy đủ |
| T13 | Mất mic, cuộc gọi, app chạy nền khi LIVE | Không giữ sensor thừa, không tạo clip giả thành công, cứu được phần hợp lệ |
| T14 | Chia sẻ thiệp, MP4, PDF và poster có ảnh từng chứa GPS | Kiểm tra file xuất thực, không còn nội dung đã ẩn trong pixel, tiếng và metadata |
| T15 | Recap 0, 1, 3, 5 và 366 ngày, ghi chú dài, tiếng Việt | Không cắt chữ, đúng số ngày, đúng màu, không tính bản khóa |
| T16 | Bản đồ mất mạng, có và không cache, tọa độ trùng | Không treo, có danh sách thay thế, ghi công đúng, khoảng cách ghi ước tính |
| T17 | Hết Plus, hoàn tiền, restore, offline và mua trọn đời | Không mất quyền truy cập dữ liệu riêng, trạng thái giao dịch đúng theo test |
| T18 | 10.000 bản ghi mẫu, cuộn lịch, tìm kiếm, xuất phim dài trên máy yếu | Ghi RAM, độ giật, thời gian và lỗi, không tải toàn bộ bản gốc vào RAM |
| T19 | Chữ 200%, TalkBack/VoiceOver, giảm chuyển động, tablet và chia màn hình | Hoàn thành chụp, lưu, xem, khóa và xuất mà không cần cử chỉ ẩn |
| T20 | Theo dõi kết nối khi chụp, xem, tìm kiếm, recap và mở bản đồ | Chức năng lõi chạy offline, kết nối tùy chọn đúng công bố, không lộ bí mật |
| T21 | So bản release với debug trên cài mới và nâng cấp | Không còn dữ liệu mẫu, nút giả, quyền dư, khóa test hoặc đường tắt thanh toán |

Bổ sung regression test cho từng lỗi vừa sửa. Test logic bằng unit test, kho dữ liệu và export bằng integration test, hành trình chính bằng UI test. Chạy trên Android thấp nhất còn hỗ trợ, máy tầm trung, bản OS mới hỗ trợ, iPhone nhỏ/lớn, iPad và thiết bị gập nếu có. Không coi simulator là bằng chứng hoàn tất camera, sinh trắc học, nhiệt và hiệu năng máy thật. Đề xuất ngân sách hiệu năng từ baseline, giải thích mọi suy giảm. Lỗi mất dữ liệu, rò rỉ nội dung, restore phá kho, lỗi mua hàng nghiêm trọng và crash luồng cốt lõi đều chặn phát hành phần liên quan.

## 18 — Thứ tự giao việc và cách tiếp tục

| Đợt | Kết quả phải chạy được |
|---|---|
| A | Khảo sát, baseline, ma trận yêu cầu và bài test tái hiện rủi ro cao nhất |
| B | Lưu bền vững, nâng dữ liệu cũ, chính sách khóa, backup và phục hồi trên fixture |
| C | Một luồng hoàn chỉnh từ mở app đến chụp/nhập, ghi âm, xem lại sau khi tắt và xuất thiệp trên từng hệ |
| D · 1.0 | Hoàn thiện thiết kế, Space, camera, thư viện, lịch, Time Capsule, bản đồ cơ bản, tag, recap cơ bản và tiện ích sẵn có |
| E · 1.1 | Mood, Roulette, Letters, Then & Now, Sound of Life, widget nâng cao và Route Replay |
| F · 1.2 | Đủ mẫu Recap, Living Film, PDF, Plus sandbox, kiểm thử tải và khả năng tiếp cận |
| G | Rà soát quyền, thử nghiệm người dùng, KPI, bộ nội dung cửa hàng, marketing, build và báo cáo sẵn sàng |
| H · 2.0 | Đồng bộ, gia đình, offline theo vùng và in sách trong phạm vi mục 16 |

Đây là thứ tự ưu tiên. Nếu tính năng ở đợt sau đã chạy, giữ hoạt động và kiểm thử hồi quy từ đầu. Sau mỗi đợt, chạy test liên quan, rà diff, sửa lỗi mới, cập nhật PROGRESS.md và tiếp tục đợt kế tiếp. Không dừng chỉ để hỏi có tiếp tục không. Nếu bị chặn một nền tảng, làm tiếp nền tảng kia và công việc độc lập. Khi gần giới hạn phiên, để lại trạng thái build, file đã sửa, test thất bại, rủi ro, lệnh chạy tiếp và ID tiếp theo. Phiên sau đọc lại tiến độ và đối chiếu Git trước khi sửa, không khởi động lại từ đầu.

**Mẫu báo cáo cuối phiên bằng tiếng Việt**

1. Người dùng đã làm được gì trên Android và iOS. Phân biệt đã chạy thật, vừa viết code, chỉ có thiết kế và bị chặn.
2. Bảng ID yêu cầu, file thay đổi, lệnh kiểm thử, kết quả, thiết bị và đường dẫn bằng chứng. Đưa số test đạt/lỗi/bỏ qua riêng. Không báo đạt cho test chưa chạy.
3. Chỉ số trước/sau có dữ liệu đo, rủi ro còn lại, cách quay lui và cách kiểm tra nhanh trong 5 phút.
4. Kết luận riêng từng nền tảng về khả năng thử nội bộ và phát hành. Nêu lý do chặn, việc còn làm được và đúng thông tin hoặc quyền cần chủ dự án cung cấp.
5. Nếu còn việc, ghi tác vụ cụ thể kế tiếp. Không báo “hoàn thành 100%” dựa trên số file đã tạo hoặc build thành công.

**Bắt đầu ngay bằng việc xác định repo thật, chạy baseline và thực hiện thay đổi có thể kiểm chứng đầu tiên.**
