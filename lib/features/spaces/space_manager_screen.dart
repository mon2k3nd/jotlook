import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../data/models/jotlook_space.dart';
import '../../state/app_providers.dart';

/// Full Multi-Space Manager (Section 07):
/// Supports multiple independent Babies, Pets (distinguishing Birthday vs
/// Gotcha Day), Trips, Quiet Spaces, and Custom Spaces simultaneously, plus
/// combined "All Spaces" view deduplicating shared memories.
class SpaceManagerScreen extends ConsumerStatefulWidget {
  const SpaceManagerScreen({super.key});

  @override
  ConsumerState<SpaceManagerScreen> createState() => _SpaceManagerScreenState();
}

class _SpaceManagerScreenState extends ConsumerState<SpaceManagerScreen> {
  Future<void> _openSpaceEditor({
    required AppL10n l10n,
    JotlookSpace? existing,
  }) async {
    final tokens = context.tokens;
    final isVi = l10n.isVi;
    var kind = existing?.kind ?? JotlookSpaceKind.baby;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    var anchorDate = existing?.anchorDateYmd;
    var secondaryDate = existing?.secondaryDateYmd;

    try {
      await showJotlookFrostedSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          Future<void> pickDate(bool isSecondary) async {
            final init = (isSecondary ? secondaryDate : anchorDate) != null
                ? parseLocalDate((isSecondary ? secondaryDate : anchorDate)!)
                : DateTime.now();
            final picked = await showDatePicker(
              context: ctx,
              initialDate: init,
              firstDate: DateTime(1990),
              lastDate: DateTime(DateTime.now().year + 5, 12, 31),
              builder: (dCtx, child) => Theme(
                data: jotlookPickerTheme(dCtx),
                child: child!,
              ),
            );
            if (picked != null) {
              setModal(() {
                final ymd = formatLocalDate(picked);
                if (isSecondary) {
                  secondaryDate = ymd;
                } else {
                  anchorDate = ymd;
                }
              });
            }
          }

          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                JotlookSpacing.s20,
                JotlookSpacing.s12,
                JotlookSpacing.s20,
                MediaQuery.of(ctx).viewInsets.bottom + JotlookSpacing.s24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const JotlookSheetHandle(),
                    Text(
                      existing == null
                          ? (isVi ? 'Tạo không gian mới' : 'Create new Space')
                          : (isVi ? 'Chỉnh sửa không gian' : 'Edit Space'),
                      style: JotlookTypography.title(tokens.textPrimary),
                    ),
                    const SizedBox(height: JotlookSpacing.s16),
                    Wrap(
                      spacing: JotlookSpacing.s8,
                      runSpacing: JotlookSpacing.s8,
                      children: [
                        for (final item in JotlookSpaceKind.values)
                          Semantics(
                            button: true,
                            selected: kind == item,
                            label: item.label(isVi),
                            child: GestureDetector(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setModal(() => kind = item);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: JotlookSpacing.s12,
                                  vertical: JotlookSpacing.s8,
                                ),
                                decoration: BoxDecoration(
                                  color: kind == item
                                      ? tokens.surfaceElevated
                                      : tokens.surfaceSecondary,
                                  borderRadius: JotlookRadius.brMd,
                                  border: Border.all(
                                    color: kind == item
                                        ? tokens.brandAccent
                                        : tokens.hairline,
                                    width: kind == item ? 1.25 : 0.85,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      item.icon,
                                      size: 14,
                                      color: kind == item
                                          ? tokens.brandAccent
                                          : tokens.textSecondary,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      item.label(isVi),
                                      style: JotlookTypography.label(
                                        kind == item
                                            ? tokens.textPrimary
                                            : tokens.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: JotlookSpacing.s16),
                    JotlookTextField(
                      controller: nameCtrl,
                      labelText: isVi ? 'Tên không gian' : 'Space name',
                      hintText: switch (kind) {
                        JotlookSpaceKind.baby =>
                          isVi ? 'VD: Bé Bơ, Bé Mít' : 'e.g. Baby Leo',
                        JotlookSpaceKind.pet =>
                          isVi ? 'VD: Miu, Đậu' : 'e.g. Mochi',
                        JotlookSpaceKind.travel =>
                          isVi ? 'VD: Đà Lạt 2026' : 'e.g. Kyoto Trip',
                        _ => isVi ? 'VD: Góc Lặng 2026' : 'e.g. Quiet Room',
                      },
                      maxLength: 32,
                      prefixIcon: kind.icon,
                      onChanged: (_) => setModal(() {}),
                      onClear: () {
                        nameCtrl.clear();
                        setModal(() {});
                      },
                    ),
                    const SizedBox(height: JotlookSpacing.s12),
                    _datePickerTile(
                      tokens: tokens,
                      label: switch (kind) {
                        JotlookSpaceKind.baby =>
                          isVi ? 'Ngày sinh của bé' : "Child's birthday",
                        JotlookSpaceKind.pet =>
                          isVi ? 'Ngày sinh thú cưng (tùy chọn)' : 'Pet birthday (optional)',
                        JotlookSpaceKind.travel =>
                          isVi ? 'Ngày khởi hành (Ngày 1)' : 'Departure date (Day 1)',
                        _ => isVi ? 'Ngày mốc (tùy chọn)' : 'Anchor date (optional)',
                      },
                      value: anchorDate,
                      onTap: () => pickDate(false),
                      onClear: () => setModal(() => anchorDate = null),
                    ),
                    if (kind == JotlookSpaceKind.pet) ...[
                      const SizedBox(height: JotlookSpacing.s12),
                      _datePickerTile(
                        tokens: tokens,
                        label: isVi
                            ? 'Ngày đón bé về nhà (Gotcha Day)'
                            : 'Adoption / Gotcha Day',
                        value: secondaryDate,
                        onTap: () => pickDate(true),
                        onClear: () => setModal(() => secondaryDate = null),
                      ),
                    ],
                    const SizedBox(height: JotlookSpacing.s24),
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
                              final trimmed = nameCtrl.text.trim();
                              final finalName = trimmed.isNotEmpty
                                  ? trimmed
                                  : kind.label(isVi);
                              final now =
                                  DateTime.now().toUtc().millisecondsSinceEpoch;
                              final spaces =
                                  ref.read(spacesControllerProvider).value ??
                                      const [];
                              final space = (existing ??
                                      JotlookSpace(
                                        id: 'space_${const Uuid().v4()}',
                                        kind: kind,
                                        name: finalName,
                                        sortOrder: spaces.length,
                                        createdAt: now,
                                        updatedAt: now,
                                      ))
                                  .copyWith(
                                kind: kind,
                                name: finalName,
                                anchorDateYmd: anchorDate,
                                clearAnchorDate: anchorDate == null,
                                secondaryDateYmd: secondaryDate,
                                clearSecondaryDate: secondaryDate == null,
                                updatedAt: now,
                              );
                              await ref
                                  .read(spacesControllerProvider.notifier)
                                  .upsert(space);
                              if (existing == null) {
                                await ref
                                    .read(settingsControllerProvider.notifier)
                                    .setActiveSpace(space);
                              }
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
          );
        },
      ),
    );
    } finally {
      nameCtrl.dispose();
    }
  }

  Widget _datePickerTile({
    required JotlookThemeTokens tokens,
    required String label,
    required String? value,
    required VoidCallback onTap,
    required VoidCallback onClear,
  }) {
    return JotlookTapScale(
      scaleDown: 0.985,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(
          horizontal: JotlookSpacing.s12,
          vertical: JotlookSpacing.s12,
        ),
        decoration: BoxDecoration(
          color: tokens.surfaceSecondary,
          borderRadius: JotlookRadius.brMd,
          border: Border.all(
            color: value != null ? tokens.brandAccent : tokens.hairline,
            width: value != null ? 1.1 : 0.85,
          ),
        ),
        child: Row(
          children: [
            Icon(
              LucideIcons.calendar,
              size: JotlookIconSizes.sm,
              color: value != null ? tokens.brandAccent : tokens.textMuted,
            ),
            const SizedBox(width: JotlookSpacing.s12),
            Expanded(
              child: Text(
                value ?? label,
                style: JotlookTypography.numeric(
                  value != null ? tokens.textPrimary : tokens.textMuted,
                  size: 13.5,
                  weight: value != null ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            if (value != null)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onClear,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    LucideIcons.x,
                    size: JotlookIconSizes.sm,
                    color: tokens.textMuted,
                  ),
                ),
              )
            else
              Icon(
                LucideIcons.chevronRight,
                size: JotlookIconSizes.sm,
                color: tokens.textMuted,
              ),
          ],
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
    final spaces = ref.watch(spacesControllerProvider).value ?? const [];
    final activeSpaces = spaces.where((s) => !s.isArchived).toList();
    final archivedSpaces = spaces.where((s) => s.isArchived).toList();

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
                isVi ? 'Không gian kỷ vật' : 'Keepsake Spaces',
                style: JotlookTypography.title(tokens.textPrimary)
                    .copyWith(fontSize: 16),
              ),
              right: StrokeIconButton(
                icon: LucideIcons.plus,
                tooltip: isVi ? 'Thêm không gian' : 'New Space',
                onTap: () => _openSpaceEditor(l10n: l10n),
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
                    JotlookSpacing.s16,
                    layout.horizontalPadding,
                    JotlookSpacing.s40,
                  ),
                  children: [
                    // Combined All-Spaces deduplicated toggle
                    JotlookSurfaceCard(
                      highlighted: settings.viewAllSpaces,
                      padding: const EdgeInsets.symmetric(
                        horizontal: JotlookSpacing.s16,
                        vertical: JotlookSpacing.s12,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: tokens.surfaceSecondary,
                              borderRadius: JotlookRadius.brSm,
                            ),
                            child: Icon(
                              LucideIcons.layers,
                              size: JotlookIconSizes.sm,
                              color: settings.viewAllSpaces
                                  ? tokens.brandAccent
                                  : tokens.textPrimary,
                            ),
                          ),
                          const SizedBox(width: JotlookSpacing.s12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isVi
                                      ? 'Xem chung mọi không gian'
                                      : 'Combined All-Spaces View',
                                  style: JotlookTypography.body(
                                    tokens.textPrimary,
                                  ).copyWith(fontWeight: FontWeight.w600),
                                ),
                                Text(
                                  isVi
                                      ? 'Mỗi kỷ niệm dùng chung chỉ tính một lần'
                                      : 'Each shared memory is counted once',
                                  style: JotlookTypography.caption(
                                    tokens.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          JotlookSwitch(
                            value: settings.viewAllSpaces,
                            onChanged: (v) => ref
                                .read(settingsControllerProvider.notifier)
                                .setViewAllSpaces(v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: JotlookSpacing.s20),
                    Text(
                      (isVi ? 'KHÔNG GIAN ĐANG HOẠT ĐỘNG' : 'ACTIVE SPACES'),
                      style: JotlookTypography.caption(tokens.textMuted)
                          .copyWith(fontWeight: FontWeight.w600, letterSpacing: 1),
                    ),
                    const SizedBox(height: JotlookSpacing.s12),
                    for (final s in activeSpaces)
                      _buildSpaceTile(
                        space: s,
                        isSelected:
                            !settings.viewAllSpaces && settings.activeSpaceId == s.id,
                        tokens: tokens,
                        l10n: l10n,
                      ),
                    if (archivedSpaces.isNotEmpty) ...[
                      const SizedBox(height: JotlookSpacing.s20),
                      Text(
                        (isVi ? 'ĐÃ LƯU TRỮ' : 'ARCHIVED'),
                        style: JotlookTypography.caption(tokens.textMuted)
                            .copyWith(fontWeight: FontWeight.w600, letterSpacing: 1),
                      ),
                      const SizedBox(height: JotlookSpacing.s12),
                      for (final s in archivedSpaces)
                        _buildSpaceTile(
                          space: s,
                          isSelected: false,
                          tokens: tokens,
                          l10n: l10n,
                        ),
                    ],
                    const SizedBox(height: JotlookSpacing.s20),
                    JotlookButton(
                      label: isVi ? 'Tạo thêm không gian mới' : 'Add another Space',
                      icon: LucideIcons.plus,
                      variant: JotlookButtonVariant.primary,
                      fullWidth: true,
                      onPressed: () => _openSpaceEditor(l10n: l10n),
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

  Widget _buildSpaceTile({
    required JotlookSpace space,
    required bool isSelected,
    required JotlookThemeTokens tokens,
    required AppL10n l10n,
  }) {
    final isVi = l10n.isVi;
    final milestone = space.formatMilestoneForLocalDate(
      formatLocalDate(DateTime.now()),
      isVi: isVi,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: JotlookSpacing.s12),
      child: JotlookTapScale(
        scaleDown: 0.985,
        onTap: space.isArchived
            ? () async {
                await ref
                    .read(spacesControllerProvider.notifier)
                    .setArchived(space.id, false);
              }
            : () async {
                HapticFeedback.selectionClick();
                await ref
                    .read(settingsControllerProvider.notifier)
                    .setActiveSpace(space, viewAll: false);
                if (mounted) Navigator.of(context).pop(true);
              },
        child: JotlookSurfaceCard(
          highlighted: isSelected,
          padding: const EdgeInsets.symmetric(
            horizontal: JotlookSpacing.s16,
            vertical: JotlookSpacing.s12,
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected
                      ? tokens.brandAccent.withValues(
                          alpha: tokens.isDark ? 0.16 : 0.10,
                        )
                      : tokens.surfaceSecondary,
                  borderRadius: JotlookRadius.brMd,
                ),
                child: Icon(
                  space.kind.icon,
                  size: JotlookIconSizes.md,
                  color: isSelected ? tokens.brandAccent : tokens.textPrimary,
                ),
              ),
              const SizedBox(width: JotlookSpacing.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      space.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: JotlookTypography.body(tokens.textPrimary)
                          .copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      milestone ?? space.kind.label(isVi),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: JotlookTypography.caption(tokens.textSecondary),
                    ),
                  ],
                ),
              ),
              StrokeIconButton(
                icon: LucideIcons.pencil,
                size: 16,
                color: tokens.textSecondary,
                tooltip: isVi ? 'Chỉnh sửa' : 'Edit',
                onTap: () => _openSpaceEditor(l10n: l10n, existing: space),
              ),
              if (space.id != JotlookSpace.defaultSpaceId)
                StrokeIconButton(
                  icon: space.isArchived
                      ? LucideIcons.archiveRestore
                      : LucideIcons.archive,
                  size: 16,
                  color: tokens.textMuted,
                  tooltip: space.isArchived
                      ? (isVi ? 'Khôi phục' : 'Restore')
                      : (isVi ? 'Lưu trữ' : 'Archive'),
                  onTap: () async {
                    final nextArchived = !space.isArchived;
                    await ref
                        .read(spacesControllerProvider.notifier)
                        .setArchived(space.id, nextArchived);
                    // Never leave activeSpaceId pointing at an archived Space!
                    final settings = ref.read(settingsControllerProvider);
                    if (nextArchived && settings.activeSpaceId == space.id) {
                      final spaces =
                          ref.read(spacesControllerProvider).value ?? const [];
                      final fallback = spaces
                              .where(
                                (s) => s.id == JotlookSpace.defaultSpaceId,
                              )
                              .firstOrNull ??
                          JotlookSpace(
                            id: JotlookSpace.defaultSpaceId,
                            kind: JotlookSpaceKind.soul,
                            name: isVi ? 'Góc Lặng' : 'Quiet Corner',
                            createdAt: DateTime.now()
                                .toUtc()
                                .millisecondsSinceEpoch,
                            updatedAt: DateTime.now()
                                .toUtc()
                                .millisecondsSinceEpoch,
                          );
                      await ref
                          .read(settingsControllerProvider.notifier)
                          .setActiveSpace(fallback);
                    }
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
