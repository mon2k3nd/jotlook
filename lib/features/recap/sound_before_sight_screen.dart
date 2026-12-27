import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/security/memory_access_policy.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/organic_blob.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../data/models/moment.dart';
import '../../data/repositories/chain_fusion_repository.dart';
import '../../services/audio_bite_service.dart';
import '../../state/app_providers.dart';
import '../calendar/day_timeline_screen.dart';

/// V2 Section 11 & T28 — Sound Before Sight ("Nghe trước khi nhìn"):
/// - Never auto-plays audio on open (user explicitly taps Play).
/// - Never reveals locked, sealed, trashed, or hidden-from-memories moments.
/// - Saves new feelings as separate dated [MemoryReflection] rows without ever
///   overwriting the original `moment.caption`.
class SoundBeforeSightScreen extends ConsumerStatefulWidget {
  const SoundBeforeSightScreen({super.key});

  @override
  ConsumerState<SoundBeforeSightScreen> createState() =>
      _SoundBeforeSightScreenState();
}

class _SoundBeforeSightScreenState
    extends ConsumerState<SoundBeforeSightScreen> {
  static const List<String> _promptsVi = [
    'Bạn còn nhớ âm thanh này không?',
    'Bạn đã ở đâu khi nghe thấy điều này?',
    'Một khoảnh khắc đang chờ bạn nhớ lại.',
    'Nếu trở lại ngày hôm ấy, bạn muốn nói điều gì?',
  ];
  static const List<String> _promptsEn = [
    'Do you still remember this sound?',
    'Where were you when you heard this?',
    'A quiet moment is waiting to be remembered.',
    'If you could step back to that day, what would you say?',
  ];

  int _cursor = 0;
  bool _revealed = false;
  List<MemoryReflection> _reflections = const [];
  final TextEditingController _reflectionCtrl = TextEditingController();

  @override
  void dispose() {
    unawaited(AudioBiteService.instance.stopPlayback());
    _reflectionCtrl.dispose();
    super.dispose();
  }

  List<Moment> _eligible(List<Moment> all) {
    final ctx = MemoryAccessContext(isAppLocked: false);
    return all
        .where(
          (m) =>
              m.hasAudio &&
              MemoryAccessPolicy.canShowInMemoriesSurface(m, ctx),
        )
        .toList();
  }

  Future<void> _loadReflections(String momentId) async {
    final list = await ref
        .read(chainFusionRepositoryProvider)
        .getReflectionsForMoment(momentId);
    if (mounted) setState(() => _reflections = list);
  }

  Future<void> _togglePlay(Moment m) async {
    if (!m.hasAudio) return;
    HapticFeedback.selectionClick();
    await AudioBiteService.instance.togglePlayback(
      momentId: m.id,
      relativeAudioPath: m.audioPath!,
    );
  }

  Future<void> _saveReflection(Moment m, bool isVi) async {
    final body = _reflectionCtrl.text.trim();
    if (body.isEmpty) return;
    HapticFeedback.lightImpact();
    await ref.read(chainFusionRepositoryProvider).addReflection(
          MemoryReflection(
            id: const Uuid().v4(),
            momentId: m.id,
            body: body,
            createdAt: DateTime.now().toUtc().millisecondsSinceEpoch,
          ),
        );
    _reflectionCtrl.clear();
    await _loadReflections(m.id);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isVi
                ? 'Đã lưu cảm nhận mới (giữ nguyên ghi chú gốc).'
                : 'Reflection saved (original note preserved).',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final layout = JotlookLayoutInfo.of(context);
    final settings = ref.watch(settingsControllerProvider);
    final l10n = AppL10n.of(context, settings.language);
    final isVi = l10n.isVi;
    final all = ref.watch(momentsControllerProvider).value ?? const [];
    final eligible = _eligible(all);

    final current =
        eligible.isEmpty ? null : eligible[_cursor % eligible.length];
    final promptList = isVi ? _promptsVi : _promptsEn;
    final prompt = promptList[_cursor % promptList.length];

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
                isVi ? 'Nghe trước khi nhìn' : 'Sound Before Sight',
                style: JotlookTypography.title(tokens.textPrimary)
                    .copyWith(fontSize: 16),
              ),
              right: eligible.length > 1
                  ? StrokeIconButton(
                      icon: LucideIcons.skipForward,
                      tooltip: isVi ? 'Kỷ niệm khác' : 'Next sound',
                      onTap: () async {
                        await AudioBiteService.instance.stopPlayback();
                        if (!mounted) return;
                        setState(() {
                          _cursor = (_cursor + 1) % eligible.length;
                          _revealed = false;
                          _reflections = const [];
                        });
                      },
                    )
                  : null,
            ),
            Divider(height: 1, thickness: 0.75, color: tokens.hairline),
            Expanded(
              child: JotlookResponsiveBody(
                child: current == null
                    ? JotlookEmptyState(
                        icon: LucideIcons.headphones,
                        title: isVi
                            ? 'Chưa có kỷ niệm âm thanh đủ điều kiện'
                            : 'No eligible sound memories yet',
                        subtitle: isVi
                            ? 'Nhấn giữ nút chụp để lưu 5 giây âm thanh không gian. Kỷ niệm đang khóa hoặc ẩn sẽ không xuất hiện tại đây.'
                            : 'Hold the shutter to capture 5s ambient sound. Locked or hidden memories never appear here.',
                      )
                    : ListView(
                        physics: const BouncingScrollPhysics(
                          parent: AlwaysScrollableScrollPhysics(),
                        ),
                        padding: EdgeInsets.fromLTRB(
                          layout.horizontalPadding,
                          JotlookSpacing.s24,
                          layout.horizontalPadding,
                          JotlookSpacing.s40,
                        ),
                        children: [
                          Text(
                            prompt,
                            textAlign: TextAlign.center,
                            style: JotlookTypography.h2(tokens.textPrimary)
                                .copyWith(fontSize: 21),
                          ),
                          const SizedBox(height: JotlookSpacing.s24),
                          ValueListenableBuilder<String?>(
                            valueListenable:
                                AudioBiteService.instance.playingMomentId,
                            builder: (_, playingId, _) {
                              final isPlayingNow = playingId == current.id;
                              return Column(
                                children: [
                                  Center(
                                    child: SizedBox(
                                      width: 248,
                                      height: 248,
                                      child: ClipPath(
                                        clipper: OrganicBlobClipper(
                                          current.effectiveMemoryDna
                                              .effectiveBlobSpec,
                                        ),
                                        child: _revealed
                                            ? RelativeImage(
                                                relativePath: current.imagePath,
                                                cacheWidth: 720,
                                              )
                                            : Container(
                                                color: Color(
                                                  current.dominantColor ??
                                                      0xFF398BC8,
                                                ).withValues(alpha: 0.22),
                                                alignment: Alignment.center,
                                                child: Column(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      isPlayingNow
                                                          ? LucideIcons
                                                              .audioLines
                                                          : LucideIcons
                                                              .headphones,
                                                      size: 40,
                                                      color:
                                                          tokens.brandAccent,
                                                    ),
                                                    const SizedBox(height: 12),
                                                    _SoundWaveBars(
                                                      seed: current
                                                          .effectiveMemoryDna
                                                          .shapeSeed,
                                                      active: isPlayingNow,
                                                      color: tokens.textPrimary,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: JotlookSpacing.s24),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: JotlookButton(
                                          label: isPlayingNow
                                              ? (isVi ? 'Dừng nghe' : 'Stop')
                                              : (isVi
                                                  ? 'Nghe âm thanh'
                                                  : 'Play Sound'),
                                          icon: isPlayingNow
                                              ? LucideIcons.square
                                              : LucideIcons.play,
                                          variant:
                                              JotlookButtonVariant.primary,
                                          onPressed: () =>
                                              _togglePlay(current),
                                        ),
                                      ),
                                      const SizedBox(width: JotlookSpacing.s12),
                                      Expanded(
                                        child: JotlookButton(
                                          label: _revealed
                                              ? (isVi
                                                  ? 'Xem ngày này'
                                                  : 'Open Day')
                                              : (isVi
                                                  ? 'Mở bức ảnh'
                                                  : 'Reveal Photo'),
                                          icon: _revealed
                                              ? LucideIcons.calendar
                                              : LucideIcons.eye,
                                          variant:
                                              JotlookButtonVariant.secondary,
                                          onPressed: () {
                                            if (!_revealed) {
                                              HapticFeedback.mediumImpact();
                                              setState(() => _revealed = true);
                                              unawaited(
                                                _loadReflections(current.id),
                                              );
                                            } else {
                                              Navigator.of(context).push(
                                                JotlookPageRoute(
                                                  direction:
                                                      JotlookSlideDirection
                                                          .fromRight,
                                                  builder: (_) =>
                                                      DayTimelineScreen(
                                                    initialLocalDate:
                                                        current.localDate,
                                                  ),
                                                ),
                                              );
                                            }
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              );
                            },
                          ),
                          if (_revealed) ...[
                            const SizedBox(height: JotlookSpacing.s20),
                            JotlookSurfaceCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${current.localDate} · ${formatTimeHm(current.createdDateTime)}',
                                    style: JotlookTypography.numeric(
                                      tokens.brandAccent,
                                      size: 12.5,
                                      weight: FontWeight.w600,
                                    ),
                                  ),
                                  if (current.caption.trim().isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      current.caption.trim(),
                                      style: JotlookTypography.body(
                                        tokens.textPrimary,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: JotlookSpacing.s16),
                                  TextField(
                                    controller: _reflectionCtrl,
                                    maxLines: 2,
                                    decoration: InputDecoration(
                                      hintText: isVi
                                          ? 'Viết thêm cảm nhận hôm nay (không ghi đè ghi chú cũ)...'
                                          : 'Add today’s reflection (keeps original note intact)...',
                                    ),
                                  ),
                                  const SizedBox(height: JotlookSpacing.s12),
                                  JotlookButton(
                                    label: isVi
                                        ? 'Lưu cảm nhận mới'
                                        : 'Save Reflection',
                                    icon: LucideIcons.feather,
                                    size: JotlookButtonSize.sm,
                                    fullWidth: true,
                                    onPressed: () =>
                                        _saveReflection(current, isVi),
                                  ),
                                  if (_reflections.isNotEmpty) ...[
                                    const SizedBox(height: JotlookSpacing.s12),
                                    Divider(
                                      height: 16,
                                      color: tokens.hairline,
                                    ),
                                    for (final r in _reflections)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 8),
                                        child: Text(
                                          '• ${r.body}',
                                          style: JotlookTypography.caption(
                                            tokens.textSecondary,
                                          ),
                                        ),
                                      ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: JotlookSpacing.s16),
                          Center(
                            child: JotlookButton(
                              label: isVi
                                  ? 'Không gợi ý lại kỷ niệm này'
                                  : 'Never suggest this memory again',
                              icon: LucideIcons.eyeOff,
                              variant: JotlookButtonVariant.ghost,
                              size: JotlookButtonSize.sm,
                              onPressed: () async {
                                await AudioBiteService.instance.stopPlayback();
                                await ref
                                    .read(momentsControllerProvider.notifier)
                                    .updateMoment(
                                      current.copyWith(
                                        hideFromMemories: true,
                                        updatedAt: DateTime.now()
                                            .toUtc()
                                            .millisecondsSinceEpoch,
                                      ),
                                    );
                                if (!mounted) return;
                                setState(() {
                                  _revealed = false;
                                });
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

class _SoundWaveBars extends StatelessWidget {
  const _SoundWaveBars({
    required this.seed,
    required this.active,
    required this.color,
  });

  final int seed;
  final bool active;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final rng = math.Random(seed);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(15, (i) {
        final h = 10.0 + rng.nextDouble() * (active ? 30.0 : 18.0);
        return Container(
          width: 3.5,
          height: h,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: active ? 0.85 : 0.40),
            borderRadius: BorderRadius.circular(2),
          ),
        );
      }),
    );
  }
}
