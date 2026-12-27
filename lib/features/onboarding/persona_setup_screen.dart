import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/jotlook_persona.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../core/widgets/tag_icon_widget.dart';
import '../../services/tactile_sfx_service.dart';
import '../../state/app_providers.dart';
import '../../state/root_nav_provider.dart';

/// First-run welcome screen & optional Space customization (V4.0 Section B & 11).
///
/// - On first launch (`isInitialOnboarding == true`): quiet editorial minimalism
///   with Logo + 1 short line + two clean actions (`Chụp ảnh` / `Chọn ảnh từ máy`).
///   NEVER forces Persona setup, permissions, or duplicate start buttons!
/// - When opened later from Space Manager (`isInitialOnboarding == false`):
///   clean customization for journal name, style, and anchor date.
class PersonaSetupScreen extends ConsumerStatefulWidget {
  const PersonaSetupScreen({
    super.key,
    this.isInitialOnboarding = false,
  });

  final bool isInitialOnboarding;

  @override
  ConsumerState<PersonaSetupScreen> createState() => _PersonaSetupScreenState();
}

class _PersonaSetupScreenState extends ConsumerState<PersonaSetupScreen> {
  late JotlookPersona _selected;
  late TextEditingController _nameController;
  DateTime? _anchorDate;
  bool _applyTailoredTags = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final current = ref.read(settingsControllerProvider).personaProfile;
    _selected = current.persona;
    _nameController = TextEditingController(text: current.subjectName);
    _anchorDate = current.anchorDate;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  PersonaProfile get _draftProfile => PersonaProfile(
        persona: _selected,
        onboarded: true,
        subjectName: _nameController.text.trim(),
        anchorDateYmd:
            _anchorDate != null ? formatLocalDate(_anchorDate!) : null,
      );

  Future<void> _pickAnchorDate(bool isVi) async {
    HapticFeedback.selectionClick();
    final now = DateTime.now();
    final fallbackInit = switch (_selected) {
      JotlookPersona.baby => DateTime(now.year - 1, now.month, now.day),
      JotlookPersona.pet => DateTime(now.year - 1, now.month, now.day),
      _ => now,
    };
    final picked = await showDatePicker(
      context: context,
      initialDate: _anchorDate ?? fallbackInit,
      firstDate: DateTime(1995),
      lastDate: DateTime(now.year + 2, 12, 31),
      builder: (dCtx, child) => Theme(
        data: jotlookPickerTheme(dCtx),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _anchorDate = picked);
    }
  }

  Future<void> _commitSelection(bool isVi) async {
    if (_saving) return;
    setState(() => _saving = true);
    HapticFeedback.mediumImpact();
    TactileSfxService.instance.playReelStop();
    try {
      await ref.read(settingsControllerProvider.notifier).savePersonaProfile(
            _draftProfile,
            isVi: isVi,
            applyTailoredTags:
                widget.isInitialOnboarding ? true : _applyTailoredTags,
          );
      if (mounted && !widget.isInitialOnboarding) {
        Navigator.of(context).pop(true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _startFirstRun({
    required bool openImport,
    required bool isVi,
  }) async {
    if (_saving) return;
    setState(() => _saving = true);
    HapticFeedback.mediumImpact();
    try {
      const defaultProfile = PersonaProfile(
        persona: JotlookPersona.soul,
        onboarded: true,
      );
      await ref.read(settingsControllerProvider.notifier).savePersonaProfile(
            defaultProfile,
            isVi: isVi,
            applyTailoredTags: false,
          );
      if (openImport) {
        ref.read(rootNavControllerProvider.notifier).openMemories(
              viewMode: MemoriesViewMode.feed,
              triggerImport: true,
            );
      } else {
        ref.read(rootNavControllerProvider.notifier).openCamera();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _buildMinimalFirstRun(
    BuildContext context,
    JotlookThemeTokens tokens,
    JotlookLayoutInfo layout,
    bool isVi,
  ) {
    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: JotlookResponsiveBody(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: layout.horizontalPadding + 8,
                        vertical: JotlookSpacing.s24,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Spacer(flex: 2),
                          const Center(child: JotlookBrandMark(size: 64)),
                          const SizedBox(height: JotlookSpacing.s24),
                          Text(
                            'Jotlook',
                            textAlign: TextAlign.center,
                            style: JotlookTypography.h1(tokens.textPrimary)
                                .copyWith(fontSize: 30, letterSpacing: -0.6),
                          ),
                          const SizedBox(height: JotlookSpacing.s12),
                          Text(
                            isVi
                                ? 'Mỗi ký ức đều có một hình dáng riêng.'
                                : 'Every memory has its own shape.',
                            textAlign: TextAlign.center,
                            style: JotlookTypography.bodyLarge(
                              tokens.textSecondary,
                            ),
                          ),
                          const SizedBox(height: JotlookSpacing.s8),
                          Text(
                            isVi
                                ? 'Ảnh của bạn được lưu riêng tư ngay trên máy.'
                                : 'Your photos stay privately on your device.',
                            textAlign: TextAlign.center,
                            style: JotlookTypography.caption(tokens.textMuted),
                          ),
                          const SizedBox(height: JotlookSpacing.s24),
                          const Spacer(flex: 3),
                          JotlookButton(
                            label: isVi ? 'Chụp ảnh' : 'Take Photo',
                            icon: LucideIcons.camera,
                            variant: JotlookButtonVariant.primary,
                            size: JotlookButtonSize.lg,
                            fullWidth: true,
                            loading: _saving,
                            onPressed: _saving
                                ? null
                                : () => _startFirstRun(
                                      openImport: false,
                                      isVi: isVi,
                                    ),
                          ),
                          const SizedBox(height: JotlookSpacing.s12),
                          JotlookButton(
                            label: isVi
                                ? 'Chọn ảnh từ máy'
                                : 'Choose from Photos',
                            icon: LucideIcons.imagePlus,
                            variant: JotlookButtonVariant.secondary,
                            size: JotlookButtonSize.lg,
                            fullWidth: true,
                            onPressed: _saving
                                ? null
                                : () => _startFirstRun(
                                      openImport: true,
                                      isVi: isVi,
                                    ),
                          ),
                          const SizedBox(height: JotlookSpacing.s16),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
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
    if (widget.isInitialOnboarding) {
      return _buildMinimalFirstRun(context, tokens, layout, isVi);
    }
    final draft = _draftProfile;
    final previewMilestone = draft.formatMilestoneForDate(
      DateTime.now(),
      isVi: isVi,
    );
    final lockPresets = draft.timeLockPresets(DateTime.now(), isVi: isVi);

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Column(
          children: [
            if (!widget.isInitialOnboarding) ...[
              JotlookTopBar(
                left: StrokeIconButton(
                  icon: LucideIcons.arrowLeft,
                  tooltip: isVi ? 'Quay lại' : 'Back',
                  onTap: () => Navigator.of(context).pop(),
                ),
                center: Text(
                  isVi ? 'Không gian kỷ vật' : 'Keepsake Space',
                  style: JotlookTypography.title(tokens.textPrimary)
                      .copyWith(fontSize: 16),
                ),
              ),
              Divider(height: 1, thickness: 0.75, color: tokens.hairline),
            ] else
              Padding(
                padding: EdgeInsets.fromLTRB(
                  layout.horizontalPadding,
                  JotlookSpacing.s8,
                  layout.horizontalPadding,
                  0,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    JotlookButton(
                      label: isVi ? 'Bắt đầu ngay' : 'Start Now',
                      variant: JotlookButtonVariant.ghost,
                      size: JotlookButtonSize.sm,
                      onPressed: _saving ? null : () => _commitSelection(isVi),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: JotlookResponsiveBody(
                wide: !layout.isCompact,
                child: ListView(
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  padding: EdgeInsets.fromLTRB(
                    layout.horizontalPadding,
                    widget.isInitialOnboarding
                        ? JotlookSpacing.s24
                        : JotlookSpacing.s20,
                    layout.horizontalPadding,
                    JotlookSpacing.s24,
                  ),
                  children: [
                    if (widget.isInitialOnboarding) ...[
                      Row(
                        children: [
                          const JotlookBrandMark(size: 36),
                          const SizedBox(width: JotlookSpacing.s12),
                          Text(
                            'JOTLOOK',
                            style: JotlookTypography.numeric(
                              tokens.textSecondary,
                              size: 12,
                              weight: FontWeight.w700,
                              letterSpacing: 2.2,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: JotlookSpacing.s20),
                    ],
                    Text(
                      widget.isInitialOnboarding
                          ? (isVi
                              ? 'Jotlook hôm nay\ndành cho ai?'
                              : 'Who is this\nkeepsake desk for?')
                          : (isVi
                              ? 'Chọn không gian phù hợp nhất với bạn'
                              : 'Tailor Jotlook to your life'),
                      style: widget.isInitialOnboarding
                          ? JotlookTypography.h1(tokens.textPrimary)
                              .copyWith(fontSize: 28)
                          : JotlookTypography.h2(tokens.textPrimary)
                              .copyWith(fontSize: 21),
                    ),
                    const SizedBox(height: JotlookSpacing.s8),
                    Text(
                      isVi
                          ? '4 nút Camera, con tem tự tính tuổi/số ngày, lời gợi ý và hộp thời gian sẽ được đo ni đóng giày riêng — 100% offline trên máy bạn.'
                          : 'Your 4 Camera buttons, smart date/age stamps, daily prompts, and sealed time capsules adapt automatically — 100% private offline.',
                      style: JotlookTypography.body(tokens.textSecondary),
                    ),
                    const SizedBox(height: JotlookSpacing.s24),

                    // Responsive 1-col (phone) or intrinsic-height 2-col (tablet/wide)
                    // Avoids fixed childAspectRatio clipping at 600-900dp & 200% Dynamic Type!
                    if (layout.isCompact)
                      for (final persona in JotlookPersona.values)
                        Padding(
                          padding:
                              const EdgeInsets.only(bottom: JotlookSpacing.s12),
                          child: _buildPersonaCard(
                            persona: persona,
                            selected: _selected == persona,
                            tokens: tokens,
                            isVi: isVi,
                          ),
                        )
                    else
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final cardW =
                              (constraints.maxWidth - JotlookSpacing.s12) / 2;
                          return Wrap(
                            spacing: JotlookSpacing.s12,
                            runSpacing: JotlookSpacing.s12,
                            children: [
                              for (final persona in JotlookPersona.values)
                                SizedBox(
                                  width: cardW,
                                  child: _buildPersonaCard(
                                    persona: persona,
                                    selected: _selected == persona,
                                    tokens: tokens,
                                    isVi: isVi,
                                  ),
                                ),
                            ],
                          );
                        },
                      ),

                    const SizedBox(height: JotlookSpacing.s12),

                    // Inline Personalization Surface
                    JotlookSurfaceCard(
                      highlighted: true,
                      padding: const EdgeInsets.all(JotlookSpacing.s16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: tokens.brandAccent.withValues(
                                    alpha: tokens.isDark ? 0.14 : 0.09,
                                  ),
                                  borderRadius: JotlookRadius.brSm,
                                ),
                                child: Icon(
                                  _selected.icon,
                                  size: JotlookIconSizes.sm,
                                  color: tokens.brandAccent,
                                ),
                              ),
                              const SizedBox(width: JotlookSpacing.s12),
                              Expanded(
                                child: Text(
                                  isVi
                                      ? 'Cá nhân hóa ${_selected.shortBadge(true)}'
                                      : 'Personalize ${_selected.shortBadge(false)}',
                                  style: JotlookTypography.title(
                                    tokens.textPrimary,
                                  ).copyWith(fontSize: 15),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: JotlookSpacing.s16),
                          JotlookTextField(
                            controller: _nameController,
                            hintText: _selected.subjectFieldLabel(isVi),
                            maxLength: 28,
                            prefixIcon: LucideIcons.penLine,
                            onChanged: (_) => setState(() {}),
                            onClear: () {
                              _nameController.clear();
                              setState(() {});
                            },
                          ),
                          if (_selected.showsAnchorDatePicker) ...[
                            const SizedBox(height: JotlookSpacing.s12),
                            Semantics(
                              button: true,
                              label: _selected.anchorDateLabel(isVi),
                              child: JotlookTapScale(
                                scaleDown: 0.985,
                                onTap: () => _pickAnchorDate(isVi),
                                child: Container(
                                  constraints:
                                      const BoxConstraints(minHeight: 48),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: JotlookSpacing.s12,
                                    vertical: JotlookSpacing.s12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: tokens.surfaceSecondary,
                                    borderRadius: JotlookRadius.brMd,
                                    border: Border.all(
                                      color: _anchorDate != null
                                          ? tokens.brandAccent
                                          : tokens.hairline,
                                      width: _anchorDate != null ? 1.15 : 0.85,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        LucideIcons.calendarHeart,
                                        size: JotlookIconSizes.sm,
                                        color: _anchorDate != null
                                            ? tokens.brandAccent
                                            : tokens.textMuted,
                                      ),
                                      const SizedBox(width: JotlookSpacing.s12),
                                      Expanded(
                                        child: Text(
                                          _anchorDate != null
                                              ? '${_anchorDate!.day.toString().padLeft(2, '0')}/${_anchorDate!.month.toString().padLeft(2, '0')}/${_anchorDate!.year}'
                                              : _selected.anchorDateLabel(isVi),
                                          style: JotlookTypography.numeric(
                                            _anchorDate != null
                                                ? tokens.textPrimary
                                                : tokens.textMuted,
                                            size: 13.5,
                                            weight: _anchorDate != null
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                          ),
                                        ),
                                      ),
                                      if (_anchorDate != null)
                                        GestureDetector(
                                          behavior: HitTestBehavior.opaque,
                                          onTap: () => setState(
                                            () => _anchorDate = null,
                                          ),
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
                              ),
                            ),
                          ],
                          const SizedBox(height: JotlookSpacing.s12),
                          Wrap(
                            spacing: JotlookSpacing.s8,
                            runSpacing: JotlookSpacing.s8,
                            children: [
                              if (previewMilestone != null)
                                JotlookBadge(
                                  icon: LucideIcons.stamp,
                                  label: previewMilestone,
                                  tone: JotlookBadgeTone.brand,
                                ),
                              JotlookBadge(
                                icon: LucideIcons.lock,
                                label:
                                    '${isVi ? 'Niêm phong' : 'Time-Lock'}: ${lockPresets.map((e) => e.shortLabel).join(' · ')}',
                                tone: JotlookBadgeTone.neutral,
                              ),
                            ],
                          ),
                          if (!widget.isInitialOnboarding) ...[
                            const SizedBox(height: JotlookSpacing.s16),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    isVi
                                        ? 'Đổi 4 nút Tag trên Camera theo không gian này'
                                        : 'Update 4 Camera Tags for this space',
                                    style: JotlookTypography.label(
                                      tokens.textSecondary,
                                      weight: FontWeight.w400,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: JotlookSpacing.s12),
                                JotlookSwitch(
                                  value: _applyTailoredTags,
                                  onChanged: (v) =>
                                      setState(() => _applyTailoredTags = v),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Sticky Primary CTA
            JotlookResponsiveBody(
              wide: !layout.isCompact,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  layout.horizontalPadding,
                  JotlookSpacing.s8,
                  layout.horizontalPadding,
                  JotlookSpacing.s16,
                ),
                child: JotlookButton(
                  label: widget.isInitialOnboarding
                      ? (isVi
                          ? 'Bắt đầu với ${_selected.shortBadge(true)}'
                          : 'Start ${_selected.shortBadge(false)}')
                      : (isVi ? 'Áp dụng không gian này' : 'Apply this space'),
                  trailingIcon: LucideIcons.arrowRight,
                  variant: JotlookButtonVariant.primary,
                  size: JotlookButtonSize.lg,
                  fullWidth: true,
                  loading: _saving,
                  onPressed: _saving ? null : () => _commitSelection(isVi),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPersonaCard({
    required JotlookPersona persona,
    required bool selected,
    required JotlookThemeTokens tokens,
    required bool isVi,
  }) {
    final dur = JotlookMotion.resolve(context, JotlookMotion.component);

    return Semantics(
      button: true,
      selected: selected,
      label: '${persona.title(isVi)} — ${persona.tagline(isVi)}',
      child: JotlookTapScale(
        scaleDown: 0.985,
        onTap: () {
          HapticFeedback.selectionClick();
          TactileSfxService.instance.playPaperTap();
          setState(() {
            if (_selected != persona) {
              _selected = persona;
              if (!persona.showsAnchorDatePicker) {
                _anchorDate = null;
              }
            }
          });
        },
        child: AnimatedContainer(
          duration: dur,
          curve: kEditorialCurve,
          padding: const EdgeInsets.all(JotlookSpacing.s16),
          decoration: BoxDecoration(
            color: selected ? tokens.surfaceElevated : tokens.surface,
            borderRadius: JotlookRadius.brLg,
            border: Border.all(
              color: selected ? tokens.brandAccent : tokens.hairline,
              width: selected ? 1.35 : 0.85,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? tokens.brandAccent.withValues(
                              alpha: tokens.isDark ? 0.16 : 0.10,
                            )
                          : tokens.surfaceSecondary,
                      borderRadius: JotlookRadius.brMd,
                    ),
                    child: Icon(
                      persona.icon,
                      size: JotlookIconSizes.md,
                      color:
                          selected ? tokens.brandAccent : tokens.textSecondary,
                    ),
                  ),
                  const SizedBox(width: JotlookSpacing.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          persona.title(isVi),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: JotlookTypography.title(tokens.textPrimary)
                              .copyWith(fontSize: 15),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          persona.tagline(isVi),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: JotlookTypography.caption(
                            tokens.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: JotlookSpacing.s8),
                  AnimatedContainer(
                    duration: dur,
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color:
                          selected ? tokens.brandAccent : Colors.transparent,
                      border: Border.all(
                        color: selected ? tokens.brandAccent : tokens.hairline,
                        width: 1.4,
                      ),
                    ),
                    child: selected
                        ? const Icon(
                            LucideIcons.check,
                            size: 13,
                            color: Colors.white,
                          )
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: JotlookSpacing.s12),
              Wrap(
                spacing: JotlookSpacing.s8,
                runSpacing: JotlookSpacing.s4,
                children: [
                  for (final tag in persona.tagSeeds)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: JotlookSpacing.s8,
                        vertical: JotlookSpacing.s4,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.surfaceSecondary,
                        borderRadius: JotlookRadius.brSm,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TagIconGlyph(
                            iconName: tag.iconName,
                            size: 12,
                            color: selected
                                ? tokens.textPrimary
                                : tokens.textSecondary,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              tag.label(isVi),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: JotlookTypography.caption(
                                selected
                                    ? tokens.textPrimary
                                    : tokens.textSecondary,
                              ).copyWith(fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
