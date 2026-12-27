import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../state/app_providers.dart';

/// 30-Day Trash Recovery screen (Section 04 & T05).
/// Displays exact remaining days before automatic purge and supports 1-tap
/// lossless restore (preserving Space links, audio, video, and Time-Lock seal).
class TrashScreen extends ConsumerWidget {
  const TrashScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final layout = JotlookLayoutInfo.of(context);
    final settings = ref.watch(settingsControllerProvider);
    final l10n = AppL10n.of(context, settings.language);
    final isVi = l10n.isVi;
    final trashed = ref.watch(trashControllerProvider).value ?? const [];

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
                isVi ? 'Thùng rác (30 ngày)' : 'Trash (30 Days)',
                style: JotlookTypography.title(tokens.textPrimary)
                    .copyWith(fontSize: 16),
              ),
            ),
            Divider(height: 1, thickness: 0.75, color: tokens.hairline),
            Expanded(
              child: JotlookResponsiveBody(
                child: trashed.isEmpty
                    ? JotlookEmptyState(
                        icon: LucideIcons.trash2,
                        title: isVi ? 'Thùng rác trống' : 'Trash is empty',
                        subtitle: isVi
                            ? 'Kỷ niệm đã xóa sẽ được giữ an toàn 30 ngày tại đây trước khi tự dọn.'
                            : 'Deleted moments stay safely here for 30 days before permanent removal.',
                      )
                    : ListView.builder(
                        physics: const BouncingScrollPhysics(
                          parent: AlwaysScrollableScrollPhysics(),
                        ),
                        padding: EdgeInsets.fromLTRB(
                          layout.horizontalPadding,
                          JotlookSpacing.s16,
                          layout.horizontalPadding,
                          JotlookSpacing.s40,
                        ),
                        itemCount: trashed.length,
                        itemBuilder: (_, idx) {
                          final m = trashed[idx];
                          final daysLeft = m.trashDaysRemaining();
                          return JotlookSurfaceCard(
                            margin: const EdgeInsets.only(
                              bottom: JotlookSpacing.s12,
                            ),
                            padding: const EdgeInsets.all(JotlookSpacing.s12),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: JotlookRadius.brMd,
                                  child: SizedBox(
                                    width: 56,
                                    height: 56,
                                    child: m.isSealed
                                        ? ColoredBox(
                                            color: tokens.surfaceSecondary,
                                            child: Icon(
                                              LucideIcons.lock,
                                              size: 20,
                                              color: tokens.brandAccent,
                                            ),
                                          )
                                        : RelativeImage(
                                            relativePath: m.thumbPath,
                                            cacheWidth: 160,
                                          ),
                                  ),
                                ),
                                const SizedBox(width: JotlookSpacing.s12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        m.isSealed
                                            ? (isVi
                                                ? 'Hộp thời gian đang niêm phong'
                                                : 'Sealed Time Capsule')
                                            : (m.caption.trim().isNotEmpty
                                                ? m.caption.trim()
                                                : m.localDate),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: JotlookTypography.body(
                                          tokens.textPrimary,
                                        ).copyWith(fontWeight: FontWeight.w600),
                                      ),
                                      const SizedBox(height: 4),
                                      JotlookBadge(
                                        icon: LucideIcons.clock,
                                        label: isVi
                                            ? 'Còn $daysLeft ngày · ${m.localDate}'
                                            : '${daysLeft}d left · ${m.localDate}',
                                        tone: daysLeft <= 5
                                            ? JotlookBadgeTone.warning
                                            : JotlookBadgeTone.neutral,
                                      ),
                                    ],
                                  ),
                                ),
                                StrokeIconButton(
                                  icon: LucideIcons.rotateCcw,
                                  size: 18,
                                  color: tokens.brandAccent,
                                  tooltip: isVi ? 'Khôi phục' : 'Restore',
                                  onTap: () async {
                                    await ref
                                        .read(momentsControllerProvider.notifier)
                                        .restoreFromTrash(m.id);
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            isVi
                                                ? 'Đã khôi phục kỷ niệm.'
                                                : 'Memory restored.',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                ),
                                StrokeIconButton(
                                  icon: LucideIcons.trash2,
                                  size: 18,
                                  color: tokens.error,
                                  tooltip: isVi
                                      ? 'Xóa vĩnh viễn'
                                      : 'Delete permanently',
                                  onTap: () async {
                                    final ok = await showJotlookConfirmSheet(
                                      context: context,
                                      title: isVi
                                          ? 'Xóa vĩnh viễn?'
                                          : 'Delete permanently?',
                                      message: isVi
                                          ? 'Ảnh, âm thanh và clip của kỷ niệm này sẽ bị xóa vĩnh viễn.'
                                          : 'Photo, sound, and video files will be permanently erased.',
                                      cancelLabel: l10n.cancel,
                                      confirmLabel: l10n.deleteMoment,
                                      isDestructive: true,
                                    );
                                    if (!ok) return;
                                    await ref
                                        .read(trashControllerProvider.notifier)
                                        .deletePermanently(m);
                                  },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
