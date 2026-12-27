import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../services/monetization_service.dart';
import '../../state/app_providers.dart';

class PaywallScreen extends ConsumerStatefulWidget {
  const PaywallScreen({super.key});

  @override
  ConsumerState<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends ConsumerState<PaywallScreen> {
  String _selectedProductId = AppConfig.proLifetimeEarlyId;
  bool _busy = false;

  Future<void> _activate(AppL10n l10n) async {
    if (_busy) return;
    setState(() => _busy = true);
    HapticFeedback.lightImpact();
    final outcome = await ref
        .read(purchaseServiceProvider)
        .purchaseWithOutcome(_selectedProductId);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (outcome) {
      case PurchaseOutcome.purchased:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.proActive)),
        );
        Navigator.of(context).pop();
      case PurchaseOutcome.pending:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              l10n.isVi
                  ? 'Giao dịch đang chờ xác nhận từ cửa hàng ứng dụng.'
                  : 'Purchase is pending store confirmation.',
            ),
          ),
        );
      case PurchaseOutcome.cancelled:
        break;
      case PurchaseOutcome.networkError:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              l10n.isVi
                  ? 'Không có kết nối mạng để xác thực thanh toán.'
                  : 'Network unavailable to complete store purchase.',
            ),
          ),
        );
      case PurchaseOutcome.unavailableInRelease:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              l10n.isVi
                  ? 'Thanh toán trực tuyến chưa kích hoạt ở bản này. Toàn bộ tính năng chính hiện đang mở miễn phí.'
                  : 'Store billing is not enabled in this build. Core features remain free and unlocked.',
            ),
          ),
        );
    }
  }

  Future<void> _restore(AppL10n l10n) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await ref.read(purchaseServiceProvider).restorePurchases();
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? l10n.proActive
              : (l10n.isVi
                  ? 'Chưa tìm thấy gói Pro trên thiết bị.'
                  : 'No active Pro purchase found on this device.'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final layout = JotlookLayoutInfo.of(context);
    final settings = ref.watch(settingsControllerProvider);
    final l10n = AppL10n.of(context, settings.language);
    final isVi = l10n.isVi;
    final dur = JotlookMotion.resolve(context, JotlookMotion.component);

    final features = isVi
        ? const [
            'Mua 1 lần · Dùng trọn đời (Không ép thuê bao hàng tháng)',
            'Nhiều Không gian kỷ vật song song + Chuỗi ký ức (Memory Chains) không giới hạn',
            'Memory Ocean nâng cao, Memory Fusion, Time Window & Bảo tàng Cuộc đời',
            '20 mẫu Recap Studio, Hình nền Ký ức & Sách ảnh PDF in ấn (A4/A5)',
            'Miễn phí mãi mãi: chụp không giới hạn, LIVE 3s, 5s âm thanh, Memory DNA, Thùng rác 30 ngày, Bảo vệ ký ức & Sao lưu mã hóa (.jlbak)',
          ]
        : const [
            'One-time Lifetime Purchase (No forced monthly subscription)',
            'Unlimited Keepsake Spaces & Memory Chains',
            'Advanced Memory Ocean, Memory Fusion, Time Window & Life Museum',
            '20 Recap Studio layouts, Living Wallpapers & Print-Ready PDF Book (A4/A5)',
            'Always Free forever: unlimited capture, 3s LIVE, 5s sound, Memory DNA, 30-day Trash, Memory Protection & Encrypted Backup (.jlbak)',
          ];

    final plans = [
      (
        AppConfig.proLifetimeEarlyId,
        isVi ? 'Trọn đời · Ưu đãi sớm' : 'Early Lifetime',
        isVi ? '199.000đ' : '\$9.99',
        isVi ? 'mua 1 lần' : 'one-time',
        isVi ? 'Tiết kiệm 50%' : 'Save 50%',
      ),
      (
        AppConfig.proLifetimeId,
        isVi ? 'Trọn đời · Tiêu chuẩn' : 'Standard Lifetime',
        isVi ? '399.000đ' : '\$19.99',
        isVi ? 'mua 1 lần' : 'one-time',
        null as String?,
      ),
      (
        AppConfig.themePackId,
        isVi ? 'Gói giao diện tùy chọn' : 'Optional Theme Pack',
        isVi ? '29.000đ' : '\$1.99',
        isVi ? 'mua 1 lần' : 'one-time',
        null as String?,
      ),
    ];

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Column(
          children: [
            JotlookTopBar(
              left: StrokeIconButton(
                icon: LucideIcons.x,
                tooltip: isVi ? 'Đóng' : 'Close',
                onTap: () => Navigator.of(context).pop(),
              ),
              center: Text(
                'Jotlook Pro · Lifetime',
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
                    JotlookSpacing.s24,
                    layout.horizontalPadding,
                    JotlookSpacing.s32,
                  ),
                  children: [
                    Row(
                      children: [
                        const JotlookBrandMark(size: 36),
                        const SizedBox(width: JotlookSpacing.s12),
                        Text(
                          'Jotlook Pro',
                          style: JotlookTypography.title(tokens.brandAccent),
                        ),
                      ],
                    ),
                    const SizedBox(height: JotlookSpacing.s16),
                    Text(
                      isVi
                          ? 'Lưu giữ trọn vẹn,\nkhông giới hạn.'
                          : 'Keep every quiet detail,\nwithout limits.',
                      style: JotlookTypography.h2(tokens.textPrimary),
                    ),
                    const SizedBox(height: JotlookSpacing.s20),

                    Column(
                      children: [
                        for (var i = 0; i < features.length; i++) ...[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Icon(
                                  LucideIcons.check,
                                  size: 16,
                                  color: tokens.brandAccent,
                                ),
                              ),
                              const SizedBox(width: JotlookSpacing.s12),
                              Expanded(
                                child: Text(
                                  features[i],
                                  style: JotlookTypography.body(
                                    tokens.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (i < features.length - 1)
                            const SizedBox(height: JotlookSpacing.s12),
                        ],
                      ],
                    ),
                    const SizedBox(height: JotlookSpacing.s24),

                    for (final (id, title, price, period, badge) in plans)
                      () {
                        final sel = _selectedProductId == id;
                        return Semantics(
                          button: true,
                          selected: sel,
                          label: '$title $price $period',
                          child: JotlookTapScale(
                            scaleDown: 0.985,
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _selectedProductId = id);
                            },
                            child: AnimatedContainer(
                              duration: dur,
                              curve: kEditorialCurve,
                              margin: const EdgeInsets.only(
                                bottom: JotlookSpacing.s12,
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: JotlookSpacing.s16,
                                vertical: JotlookSpacing.s16,
                              ),
                              decoration: BoxDecoration(
                                color: sel
                                    ? tokens.selectedSurface
                                    : tokens.surface,
                                borderRadius: JotlookRadius.brLg,
                              ),
                              child: Row(
                                children: [
                                  AnimatedContainer(
                                    duration: dur,
                                    width: 20,
                                    height: 20,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: sel
                                          ? tokens.brandAccent
                                          : tokens.surfaceSecondary,
                                    ),
                                    child: sel
                                        ? Icon(
                                            LucideIcons.check,
                                            size: 12,
                                            color: tokens.accentForeground,
                                          )
                                        : null,
                                  ),
                                  const SizedBox(width: JotlookSpacing.s12),
                                  Expanded(
                                    child: Wrap(
                                      spacing: JotlookSpacing.s8,
                                      runSpacing: JotlookSpacing.s4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          title,
                                          style: JotlookTypography.body(
                                            tokens.textPrimary,
                                          ).copyWith(
                                            fontWeight: sel
                                                ? FontWeight.w600
                                                : FontWeight.w500,
                                          ),
                                        ),
                                        if (badge != null)
                                          JotlookBadge(
                                            label: badge,
                                            tone: JotlookBadgeTone.brand,
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: JotlookSpacing.s8),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        price,
                                        style: JotlookTypography.numeric(
                                          tokens.textPrimary,
                                          size: 15,
                                          weight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        period,
                                        style: JotlookTypography.caption(
                                          tokens.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }(),
                    const SizedBox(height: JotlookSpacing.s12),
                    JotlookButton(
                      label: settings.isPro
                          ? l10n.proActive
                          : (AppConfig.enableIap
                              ? l10n.proUpgrade
                              : (isVi
                                  ? 'Kiểm tra trạng thái thanh toán'
                                  : 'Check Store Billing Status')),
                      variant: JotlookButtonVariant.primary,
                      size: JotlookButtonSize.lg,
                      fullWidth: true,
                      loading: _busy,
                      onPressed:
                          (_busy || settings.isPro) ? null : () => _activate(l10n),
                    ),
                    const SizedBox(height: JotlookSpacing.s8),
                    Center(
                      child: JotlookButton(
                        label: l10n.restorePurchases,
                        variant: JotlookButtonVariant.ghost,
                        size: JotlookButtonSize.sm,
                        onPressed: _busy ? null : () => _restore(l10n),
                      ),
                    ),
                    const SizedBox(height: JotlookSpacing.s12),
                    Text(
                      isVi
                          ? 'Jotlook ưu tiên mua 1 lần dùng trọn đời (không ép thuê bao, không quảng cáo, không backend). Giá hiển thị là mức giả định tham chiếu cho đến khi kết nối Google Play Billing / Apple StoreKit. Không đồng bộ quyền mua chéo giữa Android và iOS. Kỷ niệm, bản sao lưu và dữ liệu của bạn không bao giờ bị khóa.'
                          : 'Jotlook favors a one-time Lifetime unlock (no forced subscriptions, zero ads, zero backend). Shown prices are reference hypotheses until Play Billing / StoreKit is enabled. Store purchases stay scoped to each OS store. Your memories and backups are NEVER locked.',
                      textAlign: TextAlign.center,
                      style: JotlookTypography.caption(tokens.textMuted),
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
