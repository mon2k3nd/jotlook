import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/journey_icons.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../core/widgets/tag_icon_widget.dart';
import '../../data/models/journey.dart';
import '../../state/app_providers.dart';
import 'icon_vault_picker_sheet.dart';

class _SmartTagPreset {
  const _SmartTagPreset({
    required this.nameVi,
    required this.nameEn,
    required this.iconKey,
  });

  final String nameVi;
  final String nameEn;
  final String iconKey;
}

class JourneyManagerScreen extends ConsumerWidget {
  const JourneyManagerScreen({super.key});

  static const List<_SmartTagPreset> _presets = [
    _SmartTagPreset(
      nameVi: 'Cà phê',
      nameEn: 'Coffee',
      iconKey: '3d:🧋',
    ),
    _SmartTagPreset(
      nameVi: 'Ăn uống',
      nameEn: 'Food',
      iconKey: '3d:🍜',
    ),
    _SmartTagPreset(
      nameVi: 'Du lịch',
      nameEn: 'Travel',
      iconKey: '3d:✈️',
    ),
    _SmartTagPreset(
      nameVi: 'Thú cưng',
      nameEn: 'Pets',
      iconKey: '3d:🐱',
    ),
    _SmartTagPreset(
      nameVi: 'Đọc sách',
      nameEn: 'Reading',
      iconKey: '3d:📚',
    ),
  ];

  Future<void> _openEditor(
    BuildContext context,
    WidgetRef ref,
    AppL10n l10n, {
    Journey? existing,
  }) async {
    final tokens = context.tokens;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    var selectedIconKey = existing?.iconName ?? '3d:✨';

    await showJotlookFrostedSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            14,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const JotlookSheetHandle(),

                // Quick presets on create
                if (existing == null) ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final preset in _presets)
                          GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setModalState(() {
                                nameCtrl.text = l10n.isVi
                                    ? preset.nameVi
                                    : preset.nameEn;
                                selectedIconKey = preset.iconKey;
                              });
                            },
                            child: Container(
                              margin: const EdgeInsets.only(right: 8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.slotEmpty,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TagIconGlyph(
                                    iconName: preset.iconKey,
                                    size: 14,
                                    color: tokens.textPrimary,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    l10n.isVi ? preset.nameVi : preset.nameEn,
                                    style: TextStyle(
                                      color: tokens.textPrimary,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Pure icon tap-to-pick + Name input
                Row(
                  children: [
                    GestureDetector(
                      onTap: () async {
                        final picked = await IconVaultPickerSheet.show(
                          ctx,
                          initialIconKey: selectedIconKey,
                          isVi: l10n.isVi,
                        );
                        if (picked != null) {
                          setModalState(() => selectedIconKey = picked);
                        }
                      },
                      child: Container(
                        width: 46,
                        height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: tokens.slotEmpty,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: TagIconGlyph(
                          iconName: selectedIconKey,
                          size: 24,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: TextField(
                        controller: nameCtrl,
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          hintText: l10n.isVi
                              ? 'Tên Tag (vd: Ăn uống, Cà phê...)'
                              : 'Tag name (e.g. Food, Coffee...)',
                          hintStyle: TextStyle(color: tokens.textMuted),
                        ),
                      ),
                    ),
                  ],
                ),
                Divider(height: 22, thickness: 0.5, color: tokens.hairline),

                // Pure Icon quick grid + 500+ Vault button
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      l10n.isVi ? 'Chọn Icon' : 'Choose Icon',
                      style: TextStyle(
                        color: tokens.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    GestureDetector(
                      onTap: () async {
                        final picked = await IconVaultPickerSheet.show(
                          ctx,
                          initialIconKey: selectedIconKey,
                          isVi: l10n.isVi,
                        );
                        if (picked != null) {
                          setModalState(() => selectedIconKey = picked);
                        }
                      },
                      child: Text(
                        l10n.isVi
                            ? 'Kho ${JourneyIconCatalog.all.length}+ Icon →'
                            : 'Browse ${JourneyIconCatalog.all.length}+ Icons →',
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 92,
                  child: GridView.builder(
                    scrollDirection: Axis.horizontal,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 6,
                      crossAxisSpacing: 6,
                    ),
                    itemCount: 24,
                    itemBuilder: (_, idx) {
                      final spec = JourneyIconCatalog.all[idx];
                      final selected = spec.key == selectedIconKey;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setModalState(() => selectedIconKey = spec.key);
                        },
                        child: Container(
                          alignment: Alignment.center,
                          decoration: selected
                              ? BoxDecoration(
                                  color: tokens.surfaceSecondary,
                                  borderRadius: JotlookRadius.brSm,
                                  border: Border.all(
                                    color: tokens.brandAccent,
                                    width: 1.25,
                                  ),
                                )
                              : null,
                          child: TagIconGlyph(
                            iconName: spec.key,
                            size: 22,
                            color: tokens.textPrimary,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 20),

                Row(
                  children: [
                    Expanded(
                      child: JotlookButton(
                        label: l10n.cancel,
                        variant: JotlookButtonVariant.secondary,
                        fullWidth: true,
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ),
                    const SizedBox(width: JotlookSpacing.s12),
                    Expanded(
                      child: JotlookButton(
                        label: l10n.save,
                        variant: JotlookButtonVariant.primary,
                        fullWidth: true,
                        onPressed: () async {
                          final name = nameCtrl.text.trim();
                          if (name.isEmpty) return;
                          final j = Journey(
                            id: existing?.id ?? 'journey_${const Uuid().v4()}',
                            name: name,
                            colorHex: '#F5F4F0',
                            iconName: selectedIconKey,
                            enableGhostOverlay: false,
                            extraFields: const [],
                            sortOrder: existing?.sortOrder ?? 99,
                            createdAt: existing?.createdAt ??
                                DateTime.now().toUtc().millisecondsSinceEpoch,
                          );
                          await ref
                              .read(journeysControllerProvider.notifier)
                              .upsert(j);
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final settings = ref.watch(settingsControllerProvider);
    final l10n = AppL10n.of(context, settings.language);
    final journeys = ref.watch(journeysControllerProvider).value ?? const [];
    final allMoments = ref.watch(momentsControllerProvider).value ?? const [];

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Column(
          children: [
            JotlookTopBar(
              left: StrokeIconButton(
                icon: LucideIcons.arrowLeft,
                tooltip: l10n.isVi ? 'Quay lại' : 'Back',
                onTap: () => Navigator.of(context).pop(),
              ),
              center: Text(
                l10n.manageJourneys,
                style: JotlookTypography.title(tokens.textPrimary)
                    .copyWith(fontSize: 16),
              ),
              right: StrokeIconButton(
                icon: LucideIcons.plus,
                tooltip: l10n.isVi ? 'Tạo Tag mới' : 'Create Tag',
                onTap: () => _openEditor(context, ref, l10n),
              ),
            ),
            Divider(height: 1, thickness: 0.75, color: tokens.hairline),

            Expanded(
              child: JotlookResponsiveBody(
                child: journeys.isEmpty
                    ? JotlookEmptyState(
                        icon: LucideIcons.tags,
                        title: l10n.isVi ? 'Chưa có Tag nào' : 'No Tags yet',
                        subtitle: l10n.isVi
                            ? 'Tạo Tag để phân loại ảnh nhanh ngay trên vòng chụp.'
                            : 'Create Tags to categorize moments right on the shutter wheel.',
                        actionLabel:
                            l10n.isVi ? 'Tạo Tag đầu tiên' : 'Create Tag',
                        actionIcon: LucideIcons.plus,
                        onAction: () => _openEditor(context, ref, l10n),
                      )
                    : Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                          child: Row(
                            children: [
                              Icon(
                                LucideIcons.gripVertical,
                                size: 13,
                                color: tokens.textMuted.withValues(alpha: 0.7),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                l10n.isVi
                                    ? 'Kéo biểu tượng để sắp xếp thứ tự trên nút chụp'
                                    : 'Drag handle to reorder on the camera shutter',
                                style: TextStyle(
                                  color: tokens.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: ReorderableListView.builder(
                            padding: const EdgeInsets.fromLTRB(18, 6, 18, 32),
                            buildDefaultDragHandles: false,
                            proxyDecorator: (child, _, animation) =>
                                AnimatedBuilder(
                              animation: animation,
                              child: child,
                              builder: (_, c) {
                                final t =
                                    kEditorialCurve.transform(animation.value);
                                return Transform.scale(
                                  scale: 1.0 + 0.03 * t,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(16),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(
                                            alpha: (tokens.isDark ? 0.55 : 0.16) *
                                                t,
                                          ),
                                          blurRadius: 24 * t,
                                          offset: Offset(0, 10 * t),
                                        ),
                                      ],
                                    ),
                                    child: Material(
                                      color: Colors.transparent,
                                      child: c,
                                    ),
                                  ),
                                );
                              },
                            ),
                            itemCount: journeys.length,
                            onReorderItem: (oldIdx, newIdx) {
                              HapticFeedback.lightImpact();
                              ref
                                  .read(journeysControllerProvider.notifier)
                                  .reorder(oldIdx, newIdx);
                            },
                            itemBuilder: (context, idx) {
                              final j = journeys[idx];
                              final count = allMoments
                                  .where((m) => m.journeyId == j.id)
                                  .length;

                              return Container(
                                key: ValueKey(j.id),
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  12,
                                  8,
                                  12,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.surface,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: tokens.hairline,
                                    width: 0.7,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    ReorderableDragStartListener(
                                      index: idx,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 6,
                                        ),
                                        child: Icon(
                                          LucideIcons.gripVertical,
                                          size: 16,
                                          color: tokens.textMuted
                                              .withValues(alpha: 0.55),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Container(
                                      width: 40,
                                      height: 40,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: tokens.slotEmpty,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: TagIconGlyph(
                                        iconName: j.iconName,
                                        size: 21,
                                        color: tokens.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            j.name,
                                            style: TextStyle(
                                              color: tokens.textPrimary,
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '$count ${l10n.isVi ? 'ảnh' : 'photos'}',
                                            style: jotlookNumericStyle(
                                              color: tokens.textMuted,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w400,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    StrokeIconButton(
                                      icon: LucideIcons.pencil,
                                      size: 16,
                                      padding: const EdgeInsets.all(8),
                                      color: tokens.textMuted,
                                      tooltip: l10n.isVi ? 'Sửa Tag' : 'Edit Tag',
                                      onTap: () => _openEditor(
                                        context,
                                        ref,
                                        l10n,
                                        existing: j,
                                      ),
                                    ),
                                    StrokeIconButton(
                                      icon: LucideIcons.trash2,
                                      size: 16,
                                      padding: const EdgeInsets.all(8),
                                      color: tokens.textMuted,
                                      tooltip: l10n.isVi ? 'Xóa Tag' : 'Delete Tag',
                                      onTap: () async {
                                        final confirmed =
                                            await showJotlookConfirmSheet(
                                          context: context,
                                          title: l10n.isVi
                                              ? 'Xóa Tag "${j.name}"?'
                                              : 'Delete Tag "${j.name}"?',
                                          message: l10n.isVi
                                              ? 'Ảnh đã chụp vẫn được giữ nguyên trong Lịch, chỉ gỡ gắn Tag này.'
                                              : 'Your photos will remain safely in Calendar; only this Tag will be removed.',
                                          cancelLabel: l10n.cancel,
                                          confirmLabel: l10n.deleteMoment,
                                          isDestructive: true,
                                        );
                                        if (!confirmed) return;
                                        HapticFeedback.mediumImpact();
                                        await ref
                                            .read(
                                              journeysControllerProvider
                                                  .notifier,
                                            )
                                            .delete(j.id);
                                      },
                                    ),
                                  ],
                                ),
                              );
                            },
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
