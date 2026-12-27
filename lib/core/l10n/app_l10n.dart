import 'package:material_ui/material_ui.dart';
import '../theme/jotlook_theme.dart';

enum AppLanguagePreference {
  vi,
  en,
  system,
}

class AppL10n {
  const AppL10n(this.isVi);

  final bool isVi;

  static AppL10n of(BuildContext context, AppLanguagePreference pref) {
    switch (pref) {
      case AppLanguagePreference.vi:
        return const AppL10n(true);
      case AppLanguagePreference.en:
        return const AppL10n(false);
      case AppLanguagePreference.system:
        final code = Localizations.maybeLocaleOf(context)?.languageCode ?? 'vi';
        return AppL10n(code.toLowerCase().startsWith('vi'));
    }
  }

  String get appName => 'Jotlook';
  String get storeTitle =>
      isVi ? 'Jotlook - Nhật ký ảnh & Recap' : 'Jotlook - Daily Photo & Recap';

  // Camera
  String get cameraPermissionTitle =>
      isVi ? 'Cần quyền truy cập Camera' : 'Camera access needed';
  String get cameraPermissionDesc => isVi
      ? 'Jotlook dùng camera để lưu lại khoảnh khắc mỗi ngày ngay trên thiết bị của bạn.'
      : 'Jotlook uses your camera to capture daily moments privately on your device.';
  String get openSettings => isVi ? 'Mở Cài đặt' : 'Open Settings';
  String get goToCalendar => isVi ? 'Mở Nhật ký' : 'Open Memories';
  String get ghostOverlayLabel => isVi ? 'Chụp lại cùng góc' : 'Same-angle guide';

  // Caption Step 1B
  String get captionPlaceholder =>
      isVi ? 'Viết 1 dòng ngắn...' : 'Write a short note...';
  String get createJourney => isVi ? '+ Tạo mới' : '+ Create';
  String get locationHidden => isVi ? 'Đã ẩn vị trí' : 'Location hidden';
  String get locating => isVi ? 'Đang định vị...' : 'Locating...';
  String get addPlaceManually =>
      isVi ? 'Thêm địa điểm' : 'Add place';
  String get ratingLabel => isVi ? 'Đánh giá' : 'Rating';
  String get costLabel => isVi ? 'Chi phí' : 'Cost';
  String get metricLabel => isVi ? 'Chỉ số' : 'Metric';
  String get savedToCalendar =>
      isVi ? 'Đã lưu khoảnh khắc' : 'Moment saved';

  // Moods
  String moodName(MoodThemeId id) {
    switch (id) {
      case MoodThemeId.minimal:
        return isVi ? 'Tối giản' : 'Minimal';
      case MoodThemeId.calm:
        return isVi ? 'Bình yên' : 'Calm';
      case MoodThemeId.warm:
        return isVi ? 'Ấm áp' : 'Warm';
      case MoodThemeId.love:
        return isVi ? 'Yêu thương' : 'Love';
      case MoodThemeId.dreamy:
        return isVi ? 'Mộng mơ' : 'Dreamy';
      case MoodThemeId.free:
        return isVi ? 'Tự do' : 'Free';
    }
  }

  // Calendar & Hub
  String monthYearTitle(int year, int month) {
    if (isVi) return 'Tháng $month, $year';
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${months[(month - 1).clamp(0, 11)]} $year';
  }

  List<String> get weekdayShort => isVi
      ? const ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN']
      : const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  String get tabCalendar => isVi ? 'Nhật ký' : 'Memories';
  String get memoryJournalTitle => isVi ? 'Nhật ký' : 'Memories';
  String get tabGrid => isVi ? 'Lưới ảnh' : 'Photos';
  String get tabMap => isVi ? 'Bản đồ' : 'Map';
  String get tabRecap => isVi ? 'Tạo' : 'Create';

  String statsRibbon({
    required int days,
    required int photos,
    required int places,
    required double km,
  }) {
    final kmText = km.toStringAsFixed(1);
    if (isVi) {
      return '$days ngày · $photos ảnh · $places nơi · $kmText km';
    }
    return '$days days · $photos photos · $places places · $kmText km';
  }

  String get emptyDayTitle =>
      isVi ? 'Chưa có ảnh cho ngày này' : 'No photos for this day';
  String get addPhotoForDay =>
      isVi ? 'Thêm ảnh cho ngày này' : 'Add photo for this day';
  String get importFromGallery =>
      isVi ? 'Chọn từ Thư viện ảnh' : 'Import from Gallery';
  String get takePhotoForDay =>
      isVi ? 'Chụp ảnh mới cho ngày này' : 'Take photo for this day';
  String get searchHint =>
      isVi ? 'Tìm ghi chú, địa điểm...' : 'Search notes, places...';
  String get allJourneys => isVi ? 'Tất cả hành trình' : 'All journeys';
  String get allMoods => isVi ? 'Mọi cảm xúc' : 'All moods';
  String get clearFilters => isVi ? 'Xóa bộ lọc' : 'Clear filters';
  String get today => isVi ? 'Hôm nay' : 'Today';
  String get thisWeek => isVi ? 'Tuần này' : 'This week';
  String get thisMonth => isVi ? 'Tháng này' : 'This month';
  String get noMomentsYet => isVi
      ? 'Chưa có khoảnh khắc nào. Chụp hoặc nhập ảnh đầu tiên nhé.'
      : 'No moments yet. Capture or import your first photo.';

  // Map
  String mapSummary(int places, double km) {
    final kmStr = km.toStringAsFixed(1);
    return isVi ? '$places điểm · $kmStr km' : '$places places · $kmStr km';
  }

  String get mapFilterMonth => isVi ? 'Tháng' : 'Month';
  String get mapFilterYear => isVi ? 'Năm' : 'Year';
  String get mapFilterAll => isVi ? 'Tất cả' : 'All';
  String get mapNoCoords => isVi
      ? 'Chưa có ảnh nào gắn tọa độ GPS trong khoảng thời gian này.'
      : 'No geotagged photos in this range yet.';
  String get openDayTimeline => isVi ? 'Mở dòng thời gian' : 'Open Day Timeline';

  // Day Timeline
  String get setAsDayCover => isVi ? 'Đặt làm ảnh bìa ngày' : 'Set as Day Cover';
  String get dayCoverBadge => isVi ? 'Ảnh bìa' : 'Day Cover';
  String get continueJourney =>
      isVi ? 'Chụp tiếp hành trình' : 'Continue Journey';
  String get sharePolaroid => isVi ? 'Chia sẻ thẻ ảnh' : 'Share photo card';
  String get editMoment => isVi ? 'Chỉnh sửa' : 'Edit';
  String get deleteMoment => isVi ? 'Xóa' : 'Delete';
  String get momentDeleted => isVi ? 'Đã xóa khoảnh khắc' : 'Moment deleted';
  String get undo => isVi ? 'Hoàn tác' : 'Undo';

  // Recap Studio
  String get scopeDay => isVi ? 'Ngày' : 'Day';
  String get scopeMonth => isVi ? 'Tháng' : 'Month';
  String get scopeYear => isVi ? 'Năm' : 'Year';
  String get scopeJourney => isVi ? 'Hành trình' : 'Journey';
  String get templatePoster => 'Calendar Poster';
  String get templateReceipt => 'Life Receipt';
  String get templateFilm => isVi ? 'Cuộn phim 35mm' : '35mm Film Strip';
  String get templateMapPoster => 'Map Poster';
  String get templateCompare => isVi ? 'So sánh & Trình chiếu' : 'Before/After & Show';
  String get saveToGallery => isVi ? 'Lưu vào Thư viện' : 'Save to Gallery';
  String get shareRecap => isVi ? 'Chia sẻ PNG' : 'Share PNG';
  String get savedToGalleryMsg =>
      isVi ? 'Đã lưu ảnh Recap vào Thư viện' : 'Saved Recap to Gallery';
  String receiptMoodLine(int month, MoodThemeId topMood) {
    final mood = moodName(topMood);
    return isVi
        ? 'Tháng $month mang sắc $mood'
        : 'Month $month carried a $mood tone';
  }

  // Settings
  String get settingsTitle => isVi ? 'Cài đặt' : 'Settings';
  String get sectionAppearance =>
      isVi ? 'Giao diện & Cảm xúc' : 'Appearance & Mood';
  String get brightnessLabel => isVi ? 'Giao diện' : 'Appearance';
  String get brightnessDark => isVi ? 'Tối' : 'Dark';
  String get brightnessLight => isVi ? 'Sáng' : 'Light';
  String get brightnessSystem => isVi ? 'Hệ thống' : 'System';
  String get moodAccentLabel => isVi ? 'Tông màu' : 'Accent';

  String get sectionCamera => 'Camera';
  String get mirrorFrontCamera =>
      isVi ? 'Lật gương camera trước' : 'Mirror front camera';
  String get saveCopyToGallery =>
      isVi ? 'Lưu bản sao vào thư viện máy' : 'Save a copy to device gallery';
  String get restoreFromDeviceGallery =>
      isVi ? 'Quét ảnh Jotlook trên máy' : 'Recover Jotlook photos from device';
  String get dailyReminder =>
      isVi ? 'Nhắc chụp mỗi ngày' : 'Daily capture reminder';
  String get reminderTime => isVi ? 'Giờ nhắc' : 'Reminder time';

  String get sectionLocation => isVi ? 'Vị trí & Nhãn' : 'Location & Labels';
  String get autoGpsTag =>
      isVi ? 'Tự động gắn vị trí' : 'Auto-tag location';
  String get manageJourneys =>
      isVi ? 'Quản lý nhãn' : 'Manage Labels';

  String get sectionWidgets =>
      isVi ? 'Widget màn hình chính' : 'Home Screen Widgets';
  String get refreshWidgetsNow =>
      isVi ? 'Làm mới Widget ngay' : 'Refresh Widgets Now';
  String get widgetsRefreshed =>
      isVi ? 'Đã cập nhật dữ liệu Widget' : 'Widgets refreshed';

  String get sectionBackup => isVi ? 'Sao lưu & Dữ liệu' : 'Backup & Data';
  String get exportBackupZip =>
      isVi ? 'Xuất bản sao lưu (.zip)' : 'Export Local Backup (.zip)';
  String get importBackupZip =>
      isVi ? 'Khôi phục từ tệp (.zip)' : 'Import Local Backup (.zip)';
  String get googleDriveSync =>
      isVi ? 'Đồng bộ Google Drive (AppData)' : 'Google Drive Sync (AppData)';
  String get clearCacheDeleteAll =>
      isVi ? 'Xóa toàn bộ dữ liệu' : 'Delete All Data';

  String get sectionSecurity => isVi ? 'Bảo mật' : 'Security';
  String get pinLock => isVi ? 'Khóa bằng mã PIN' : 'PIN Lock';
  String get biometricUnlock =>
      isVi ? 'Mở khóa sinh trắc học' : 'Biometric Unlock';

  String get sectionPro => 'Jotlook Pro';
  String get proActive => isVi ? 'Đang kích hoạt Pro' : 'Pro Active';
  String get proUpgrade => isVi ? 'Nâng cấp Jotlook Pro' : 'Upgrade to Jotlook Pro';
  String get restorePurchases =>
      isVi ? 'Khôi phục mua hàng' : 'Restore Purchases';

  String get sectionLanguage => isVi ? 'Ngôn ngữ' : 'Language';
  String get sectionLegal => isVi ? 'Pháp lý & Thông tin' : 'Legal & Info';
  String get privacyPolicy =>
      isVi ? 'Chính sách quyền riêng tư' : 'Privacy Policy';
  String get versionLabel => isVi ? 'Phiên bản' : 'Version';

  // Generic
  String get cancel => isVi ? 'Hủy' : 'Cancel';
  String get save => isVi ? 'Lưu' : 'Save';
  String get confirm => isVi ? 'Xác nhận' : 'Confirm';
  String get done => isVi ? 'Xong' : 'Done';
}
