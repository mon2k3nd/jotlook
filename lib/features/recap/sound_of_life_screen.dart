import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/security/memory_access_policy.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../data/models/moment.dart';
import '../../services/audio_bite_service.dart';
import '../../state/app_providers.dart';
import '../calendar/day_timeline_screen.dart';

/// Sound of Life gallery (Section 10 & Wave E 1.1):
/// Chronological archive of all unlocked ambient sound bites with waveform
/// indicators and sequential Play-All / Stop queue (never plays sealed audio!).
class SoundOfLifeScreen extends ConsumerStatefulWidget {
  const SoundOfLifeScreen({super.key});

  @override
  ConsumerState<SoundOfLifeScreen> createState() => _SoundOfLifeScreenState();
}

class _SoundOfLifeScreenState extends ConsumerState<SoundOfLifeScreen> {
  bool _playingSequence = false;
  int _seqIndex = -1;
  List<Moment> _queue = const [];

  @override
  void initState() {
    super.initState();
    AudioBiteService.instance.playingMomentId.addListener(_onAudioStateChanged);
  }

  @override
  void dispose() {
    AudioBiteService.instance.playingMomentId
        .removeListener(_onAudioStateChanged);
    unawaited(AudioBiteService.instance.stopPlayback());
    super.dispose();
  }

  void _onAudioStateChanged() {
    if (!mounted || !_playingSequence) return;
    if (AudioBiteService.instance.playingMomentId.value == null) {
      final next = _seqIndex + 1;
      if (next < _queue.length) {
        _playQueueItem(next);
      } else {
        setState(() {
          _playingSequence = false;
          _seqIndex = -1;
        });
      }
    }
  }

  Future<void> _playQueueItem(int index) async {
    if (index < 0 || index >= _queue.length) {
      if (mounted) {
        setState(() {
          _playingSequence = false;
          _seqIndex = -1;
        });
      }
      return;
    }
    final m = _queue[index];
    setState(() {
      _playingSequence = true;
      _seqIndex = index;
    });
    await AudioBiteService.instance.togglePlayback(
      momentId: m.id,
      relativeAudioPath: m.audioPath!,
    );
    // If file was missing or failed to start playback, advance cleanly instead
    // of stalling the Play-All queue forever!
    if (mounted &&
        _playingSequence &&
        AudioBiteService.instance.playingMomentId.value != m.id) {
      await _playQueueItem(index + 1);
    }
  }

  Future<void> _stopSequence() async {
    setState(() {
      _playingSequence = false;
      _seqIndex = -1;
    });
    await AudioBiteService.instance.stopPlayback();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final layout = JotlookLayoutInfo.of(context);
    final settings = ref.watch(settingsControllerProvider);
    final l10n = AppL10n.of(context, settings.language);
    final isVi = l10n.isVi;

    final ctx = MemoryAccessContext(isAppLocked: false);
    final audioMoments = MemoryAccessPolicy.filterVisible(
      ref.watch(momentsControllerProvider).value ?? const [],
      ctx,
    ).where((m) => m.hasAudio).toList();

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
                isVi ? 'Âm Thanh Cuộc Sống' : 'Sound of Life',
                style: JotlookTypography.title(tokens.textPrimary)
                    .copyWith(fontSize: 16),
              ),
            ),
            Divider(height: 1, thickness: 0.75, color: tokens.hairline),
            Expanded(
              child: JotlookResponsiveBody(
                child: audioMoments.isEmpty
                    ? JotlookEmptyState(
                        icon: LucideIcons.audioLines,
                        title: isVi
                            ? 'Chưa có âm thanh không gian nào'
                            : 'No ambient sound bites yet',
                        subtitle: isVi
                            ? 'Nhấn giữ nút chụp ở chế độ Ảnh hoặc chạm biểu tượng micro khi viết ghi chú để lưu 5 giây âm thanh thật.'
                            : 'Hold the Photo shutter or tap the mic while editing a note to preserve 5s of real ambient sound.',
                      )
                    : ListView(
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
                          JotlookSurfaceCard(
                            highlighted: _playingSequence,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        isVi
                                            ? '${audioMoments.length} đoạn âm thanh thật'
                                            : '${audioMoments.length} ambient clips',
                                        style: JotlookTypography.title(
                                          tokens.textPrimary,
                                        ).copyWith(fontSize: 15),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        isVi
                                            ? 'Phát tuần tự toàn bộ tiếng động của những ngày đã qua'
                                            : 'Play every saved sound bite sequentially',
                                        style: JotlookTypography.caption(
                                          tokens.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: JotlookSpacing.s12),
                                JotlookButton(
                                  label: _playingSequence
                                      ? (isVi ? 'Dừng' : 'Stop')
                                      : (isVi ? 'Phát hết' : 'Play All'),
                                  icon: _playingSequence
                                      ? LucideIcons.square
                                      : LucideIcons.play,
                                  variant: JotlookButtonVariant.primary,
                                  size: JotlookButtonSize.sm,
                                  onPressed: () {
                                    HapticFeedback.lightImpact();
                                    if (_playingSequence) {
                                      _stopSequence();
                                    } else {
                                      _queue = audioMoments;
                                      _playQueueItem(0);
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: JotlookSpacing.s16),
                          ValueListenableBuilder<String?>(
                            valueListenable:
                                AudioBiteService.instance.playingMomentId,
                            builder: (_, playingId, _) => Column(
                              children: [
                                for (final m in audioMoments)
                                  JotlookSurfaceCard(
                                    highlighted: playingId == m.id,
                                    margin: const EdgeInsets.only(
                                      bottom: JotlookSpacing.s12,
                                    ),
                                    padding: const EdgeInsets.all(
                                      JotlookSpacing.s12,
                                    ),
                                    child: Row(
                                      children: [
                                        GestureDetector(
                                          onTap: () => Navigator.of(context).push(
                                            JotlookPageRoute(
                                              direction: JotlookSlideDirection
                                                  .fromRight,
                                              builder: (_) => DayTimelineScreen(
                                                initialLocalDate: m.localDate,
                                              ),
                                            ),
                                          ),
                                          child: ClipRRect(
                                            borderRadius: JotlookRadius.brMd,
                                            child: SizedBox(
                                              width: 52,
                                              height: 52,
                                              child: RelativeImage(
                                                relativePath: m.thumbPath,
                                                cacheWidth: 160,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(
                                          width: JotlookSpacing.s12,
                                        ),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                m.caption.trim().isNotEmpty
                                                    ? m.caption.trim()
                                                    : m.localDate,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: JotlookTypography.body(
                                                  tokens.textPrimary,
                                                ).copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                '${m.localDate} · ${formatTimeHm(m.createdDateTime)}'
                                                '${!m.hideLocation && (m.locationLabel ?? '').isNotEmpty ? ' · ${m.locationLabel}' : ''}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style:
                                                    JotlookTypography.numeric(
                                                  tokens.textSecondary,
                                                  size: 11.5,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(
                                          width: JotlookSpacing.s8,
                                        ),
                                        StrokeIconButton(
                                          icon: playingId == m.id
                                              ? LucideIcons.square
                                              : LucideIcons.play,
                                          size: 18,
                                          color: playingId == m.id
                                              ? tokens.brandAccent
                                              : tokens.textPrimary,
                                          tooltip: playingId == m.id
                                              ? (isVi ? 'Dừng' : 'Stop')
                                              : (isVi ? 'Phát' : 'Play'),
                                          onTap: () {
                                            setState(
                                              () => _playingSequence = false,
                                            );
                                            AudioBiteService.instance
                                                .togglePlayback(
                                              momentId: m.id,
                                              relativeAudioPath: m.audioPath!,
                                            );
                                          },
                                        ),
                                      ],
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
