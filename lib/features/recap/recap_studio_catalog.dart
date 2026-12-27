import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

/// Complete 20-layout Recap Studio catalog (V2 Section 20).
/// Keeps all 5 original V1 templates intact and exposes all 15 V2 additions
/// with distinct layout intent, category, and localized Vietnamese/English labels.
enum RecapLayoutId {
  calendarPoster,
  yearInRealColor,
  organicContactSheet,
  lifeReceipt,
  filmStrip,
  memoryDnaPoster,
  memoryOceanPoster,
  beforeAndAfter,
  timeWindowStory,
  memoryChainRecap,
  soundOfLife,
  babyGrowth,
  petJourney,
  travelPassport,
  lifeMuseumSummary,
  weeklyMemories,
  photoMosaic,
  minimalEditorial,
  memoryBook,
  colorJourney,
}

@immutable
class RecapLayoutSpec {
  const RecapLayoutSpec({
    required this.id,
    required this.viTitle,
    required this.enTitle,
    required this.viSubtitle,
    required this.enSubtitle,
    required this.icon,
    required this.isV1Core,
  });

  final RecapLayoutId id;
  final String viTitle;
  final String enTitle;
  final String viSubtitle;
  final String enSubtitle;
  final IconData icon;
  final bool isV1Core;

  String title(bool isVi) => isVi ? viTitle : enTitle;
  String subtitle(bool isVi) => isVi ? viSubtitle : enSubtitle;
}

class RecapStudioCatalog {
  const RecapStudioCatalog._();

  /// The 8 genuinely distinct, finished visual layouts presented in Create Studio
  /// (V4.0 Section C — no duplicate renamed variants falling through to a shared
  /// default grid!).
  static List<RecapLayoutSpec> get distinctLayouts => [
        for (final item in all20)
          if (_distinctIds.contains(item.id)) item,
      ];

  static const Set<RecapLayoutId> _distinctIds = {
    RecapLayoutId.calendarPoster,
    RecapLayoutId.yearInRealColor,
    RecapLayoutId.organicContactSheet,
    RecapLayoutId.lifeReceipt,
    RecapLayoutId.filmStrip,
    RecapLayoutId.memoryDnaPoster,
    RecapLayoutId.beforeAndAfter,
    RecapLayoutId.minimalEditorial,
  };

  static const List<RecapLayoutSpec> all20 = [
    RecapLayoutSpec(
      id: RecapLayoutId.calendarPoster,
      viTitle: 'Lịch Ảnh Tháng',
      enTitle: 'Calendar Poster',
      viSubtitle: 'Lịch tháng đầy ảnh bìa theo thứ đầu tuần',
      enSubtitle: 'Monthly visual calendar grid',
      icon: LucideIcons.calendar,
      isV1Core: true,
    ),
    RecapLayoutSpec(
      id: RecapLayoutId.yearInRealColor,
      viTitle: 'Một Năm Sắc Màu Thật',
      enTitle: 'Year in Real Color',
      viSubtitle: '365/366 sắc màu thật trích xuất từ ảnh',
      enSubtitle: '365/366 real extracted daily colors',
      icon: LucideIcons.palette,
      isV1Core: true,
    ),
    RecapLayoutSpec(
      id: RecapLayoutId.organicContactSheet,
      viTitle: 'Bảng Giọt Hữu Cơ',
      enTitle: 'Organic Contact Sheet',
      viSubtitle: 'Bảng giọt hữu cơ giữ nguyên hình chụp',
      enSubtitle: 'Original organic droplet contact sheet',
      icon: LucideIcons.layoutGrid,
      isV1Core: true,
    ),
    RecapLayoutSpec(
      id: RecapLayoutId.lifeReceipt,
      viTitle: 'Hóa Đơn Cuộc Sống',
      enTitle: 'Life Receipt',
      viSubtitle: 'Hóa đơn cuộc sống thống kê tập ảnh chọn',
      enSubtitle: 'Tactile receipt of chosen memories',
      icon: LucideIcons.receipt,
      isV1Core: true,
    ),
    RecapLayoutSpec(
      id: RecapLayoutId.filmStrip,
      viTitle: 'Cuộn Phim 35mm',
      enTitle: 'Film Strip 35mm',
      viSubtitle: 'Cuộn phim 35mm tránh che chủ thể',
      enSubtitle: '35mm sprocketed vertical film strip',
      icon: LucideIcons.film,
      isV1Core: true,
    ),
    RecapLayoutSpec(
      id: RecapLayoutId.memoryDnaPoster,
      viTitle: 'Áp Phích Giọt Ảnh',
      enTitle: 'Droplet Poster',
      viSubtitle: 'Hình dáng giọt ảnh & bảng màu tự nhiên',
      enSubtitle: 'Organic droplet shape & natural palette',
      icon: LucideIcons.droplet,
      isV1Core: false,
    ),
    RecapLayoutSpec(
      id: RecapLayoutId.memoryOceanPoster,
      viTitle: 'Áp Phích Đại Dương Ký Ức',
      enTitle: 'Memory Ocean Poster',
      viSubtitle: 'Bản đồ trôi nổi của các giọt ký ức',
      enSubtitle: 'Floating organic memory ocean print',
      icon: LucideIcons.waves,
      isV1Core: false,
    ),
    RecapLayoutSpec(
      id: RecapLayoutId.beforeAndAfter,
      viTitle: 'Ngày Ấy & Bây Giờ',
      enTitle: 'Before & After',
      viSubtitle: 'So sánh song song 2 mốc thời gian',
      enSubtitle: 'Side-by-side then & now frame',
      icon: LucideIcons.columns2,
      isV1Core: false,
    ),
    RecapLayoutSpec(
      id: RecapLayoutId.timeWindowStory,
      viTitle: 'Cánh Cửa Thời Gian 9:16',
      enTitle: 'Time Window Story',
      viSubtitle: 'Khung dọc 9:16 căn góc xuyên thời gian',
      enSubtitle: '9:16 ghost-aligned cross-time story',
      icon: LucideIcons.layers,
      isV1Core: false,
    ),
    RecapLayoutSpec(
      id: RecapLayoutId.memoryChainRecap,
      viTitle: 'Tổng Kết Chuỗi Ký Ức',
      enTitle: 'Memory Chain Recap',
      viSubtitle: 'Tóm tắt hành trình Chuỗi Ký Ức',
      enSubtitle: 'Connected journey of linked milestones',
      icon: LucideIcons.link2,
      isV1Core: false,
    ),
    RecapLayoutSpec(
      id: RecapLayoutId.soundOfLife,
      viTitle: 'Âm Thanh Cuộc Sống',
      enTitle: 'Sound of Life',
      viSubtitle: 'Sóng âm & tuyển tập âm thanh ký ức',
      enSubtitle: 'Chronological ambient sound gallery',
      icon: LucideIcons.headphones,
      isV1Core: false,
    ),
    RecapLayoutSpec(
      id: RecapLayoutId.babyGrowth,
      viTitle: 'Hành Trình Lớn Khôn Của Bé',
      enTitle: 'Baby Growth',
      viSubtitle: 'Cột mốc tuổi theo lịch dân sự cho bé',
      enSubtitle: 'Civil-age milestone timeline for baby',
      icon: LucideIcons.baby,
      isV1Core: false,
    ),
    RecapLayoutSpec(
      id: RecapLayoutId.petJourney,
      viTitle: 'Nhật Ký Thú Cưng',
      enTitle: 'Pet Journey',
      viSubtitle: 'Hành trình từ Ngày sinh & Gotcha Day',
      enSubtitle: 'Birthday & Gotcha Day pet story',
      icon: LucideIcons.pawPrint,
      isV1Core: false,
    ),
    RecapLayoutSpec(
      id: RecapLayoutId.travelPassport,
      viTitle: 'Hộ Chiếu Hành Trình',
      enTitle: 'Travel Passport',
      viSubtitle: 'Hộ chiếu hành trình đánh số #01, #02',
      enSubtitle: 'Numbered trip stops & Haversine estimate',
      icon: LucideIcons.compass,
      isV1Core: false,
    ),
    RecapLayoutSpec(
      id: RecapLayoutId.lifeMuseumSummary,
      viTitle: 'Ấn Phẩm Bảo Tàng Cuộc Đời',
      enTitle: 'Life Museum Summary',
      viSubtitle: 'Ấn phẩm triển lãm Bảo tàng Cuộc đời',
      enSubtitle: 'Editorial Life Museum exhibition sheet',
      icon: LucideIcons.landmark,
      isV1Core: false,
    ),
    RecapLayoutSpec(
      id: RecapLayoutId.weeklyMemories,
      viTitle: 'Ký Ức Tuần Này',
      enTitle: 'Weekly Memories',
      viSubtitle: '7 ngày gần nhất trong một khung gọn',
      enSubtitle: 'Seven-day visual diary digest',
      icon: LucideIcons.calendarDays,
      isV1Core: false,
    ),
    RecapLayoutSpec(
      id: RecapLayoutId.photoMosaic,
      viTitle: 'Khảm Ảnh Sắc Độ',
      enTitle: 'Photo Mosaic',
      viSubtitle: 'Khảm ảnh mật độ cao theo sắc độ',
      enSubtitle: 'Dense chromatic memory mosaic',
      icon: LucideIcons.grid3x3,
      isV1Core: false,
    ),
    RecapLayoutSpec(
      id: RecapLayoutId.minimalEditorial,
      viTitle: 'Tạp Chí Tối Giản',
      enTitle: 'Minimal Editorial',
      viSubtitle: 'Tạp chí tối giản chuẩn typography',
      enSubtitle: 'Swiss minimalist editorial layout',
      icon: LucideIcons.alignLeft,
      isV1Core: false,
    ),
    RecapLayoutSpec(
      id: RecapLayoutId.memoryBook,
      viTitle: 'Sách Ký Ức PDF',
      enTitle: 'Memory Book PDF',
      viSubtitle: 'Sách ảnh in ấn A4/A5 8 chủ đề',
      enSubtitle: 'Print-ready A4/A5 PDF book (8 themes)',
      icon: LucideIcons.bookOpen,
      isV1Core: false,
    ),
    RecapLayoutSpec(
      id: RecapLayoutId.colorJourney,
      viTitle: 'Hành Trình Sắc Màu',
      enTitle: 'Color Journey',
      viSubtitle: 'Dải chuyển sắc tương tự theo thời gian',
      enSubtitle: 'Chronological similar-color ribbon',
      icon: LucideIcons.sparkles,
      isV1Core: false,
    ),
  ];
}
