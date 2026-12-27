import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../state/app_providers.dart';

class PrivacyPolicyScreen extends ConsumerWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final layout = JotlookLayoutInfo.of(context);
    final settings = ref.watch(settingsControllerProvider);
    final l10n = AppL10n.of(context, settings.language);
    final isVi = l10n.isVi;

    final sections = isVi
        ? const [
            (
              LucideIcons.hardDrive,
              'Dữ liệu thuộc về bạn — 100% trên thiết bị',
              'Jotlook không vận hành máy chủ riêng. Toàn bộ ảnh, đoạn LIVE 3 giây, âm thanh 4.5 giây, ghi chú, hành trình và tọa độ GPS của bạn được lưu trữ cục bộ ngay trong thư mục ứng dụng trên thiết bị.'
            ),
            (
              LucideIcons.camera,
              'Camera, Micro, Vị trí & Thư viện',
              'Camera chỉ hoạt động khi bạn mở màn hình chụp. Micro chỉ được xin quyền và thu âm thanh khi bạn chủ động bật LIVE 3s, nhấn giữ nút chụp hoặc bấm thu âm; tệp lưu 100% cục bộ. Vị trí chỉ đọc khi ứng dụng đang mở (Foreground) nếu bạn bật gắn địa điểm.'
            ),
            (
              LucideIcons.lock,
              'Hộp Thời Gian & Khóa riêng tư',
              'Ảnh đang niêm phong trong Hộp Thời Gian được giữ kín trong kho nội bộ của Jotlook, không hiển thị trên Bản đồ, Widget hay Thư viện công khai của máy cho tới ngày mở niêm phong. Khi bật Khóa PIN, màn hình đa nhiệm Android cũng được che bảo mật tự động.'
            ),
            (
              LucideIcons.mapPin,
              'Bản đồ & Địa danh',
              'Tên địa danh được phân giải một lần bằng bộ mã hóa địa lý gốc của hệ điều hành và lưu vào SQLite cục bộ. Bản đồ sử dụng ô bản đồ công khai không khóa API (OpenStreetMap) và lưu đệm cục bộ.'
            ),
            (
              LucideIcons.archive,
              'Sao lưu & Xóa dữ liệu',
              'Bạn có thể xuất toàn bộ nhật ký (gồm ảnh, video LIVE và âm thanh) thành tệp .zip có kiểm tra toàn vẹn SHA-256 bất cứ lúc nào, hoặc xóa sạch toàn bộ dữ liệu ngay trong Cài đặt.'
            ),
          ]
        : const [
            (
              LucideIcons.hardDrive,
              'Strictly On-Device — Zero External Server',
              'Jotlook operates with no external backend. All of your photos, 3-second LIVE clips, 4.5-second ambient audio bites, captions, journeys, and GPS coordinates remain strictly on your device inside local app storage.'
            ),
            (
              LucideIcons.camera,
              'Camera, Microphone, Location & Photo Picker',
              'Camera access is used only while capturing. Microphone permission is requested lazily and only records audio when you enable LIVE 3s, hold capture, or tap record; files stay 100% offline. Location is read strictly in the foreground when enabled.'
            ),
            (
              LucideIcons.lock,
              'Time Capsules & Private Lock',
              'Time-Locked memories remain sealed inside Jotlook\'s private vault and are excluded from Map, Widgets, and the public device gallery until unsealed. Enabling PIN Lock also masks the Android Recent Apps preview automatically.'
            ),
            (
              LucideIcons.mapPin,
              'Maps & Geocoding',
              'Place labels are resolved once using your operating system geocoder and persisted locally in SQLite. The map uses keyless public tiles (OpenStreetMap) with local file caching.'
            ),
            (
              LucideIcons.archive,
              'Backup & Deletion',
              'You can export your entire journal (including photos, LIVE video clips, and sound bites) as a SHA-256 verified .zip archive at any time, or permanently erase all data from Settings.'
            ),
          ];

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Column(
          children: [
            JotlookTopBar(
              left: StrokeIconButton(
                icon: LucideIcons.arrowLeft,
                tooltip: isVi ? 'Quay lại' : 'Back',
                onTap: () => Navigator.of(context).pop(),
              ),
              center: Text(
                l10n.privacyPolicy,
                style: JotlookTypography.title(tokens.textPrimary)
                    .copyWith(fontSize: 16),
              ),
            ),
            Divider(height: 1, thickness: 0.75, color: tokens.hairline),
            Expanded(
              child: JotlookResponsiveBody(
                child: ListView(
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  padding: EdgeInsets.fromLTRB(
                    layout.horizontalPadding,
                    JotlookSpacing.s20,
                    layout.horizontalPadding,
                    JotlookSpacing.s40,
                  ),
                  children: [
                    JotlookSurfaceCard(
                      elevated: true,
                      padding: const EdgeInsets.symmetric(
                        horizontal: JotlookSpacing.s16,
                        vertical: JotlookSpacing.s12,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: tokens.success.withValues(
                                alpha: tokens.isDark ? 0.16 : 0.12,
                              ),
                              borderRadius: JotlookRadius.brSm,
                            ),
                            child: Icon(
                              LucideIcons.shieldCheck,
                              size: JotlookIconSizes.sm,
                              color: tokens.success,
                            ),
                          ),
                          const SizedBox(width: JotlookSpacing.s12),
                          Expanded(
                            child: Text(
                              isVi
                                  ? '100% Ngoại tuyến · Không thu thập dữ liệu'
                                  : '100% Offline-First · Zero Data Collection',
                              style: JotlookTypography.label(
                                tokens.textPrimary,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: JotlookSpacing.s16),
                    for (final (icon, title, body) in sections)
                      JotlookSurfaceCard(
                        margin: const EdgeInsets.only(
                          bottom: JotlookSpacing.s12,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 30,
                                  height: 30,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: tokens.surfaceSecondary,
                                    borderRadius: JotlookRadius.brSm,
                                  ),
                                  child: Icon(
                                    icon,
                                    size: JotlookIconSizes.sm,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                                const SizedBox(width: JotlookSpacing.s12),
                                Expanded(
                                  child: Text(
                                    title,
                                    style: JotlookTypography.title(
                                      tokens.textPrimary,
                                    ).copyWith(fontSize: 15),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: JotlookSpacing.s12),
                            Text(
                              body,
                              style: JotlookTypography.body(
                                tokens.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
