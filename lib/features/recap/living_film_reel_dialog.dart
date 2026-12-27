import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_l10n.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/jotlook_persona.dart';
import '../../core/utils/organic_blob.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../core/widgets/living_video_player.dart';
import '../../data/models/moment.dart';
import '../../services/audio_bite_service.dart';

/// Fullscreen Living Film Reel player:
/// Seamlessly intercuts 1-tap 3s Living Motion Clips (with real synchronized
/// video + audio via hardware-decoded [LivingVideoPlayer]) and still photos
/// (with Ken Burns motion + 4.5s ambient sound bites) over a real-color
/// darkroom cinema backdrop.
class LivingFilmReelDialog extends StatefulWidget {
  const LivingFilmReelDialog({
    super.key,
    required this.moments,
    required this.l10n,
    this.personaProfile = const PersonaProfile(),
    this.initialIndex = 0,
    this.canExportMp4 = false,
    this.onExportMp4,
  });

  final List<Moment> moments;
  final AppL10n l10n;
  final PersonaProfile personaProfile;
  final int initialIndex;
  final bool canExportMp4;
  final VoidCallback? onExportMp4;

  @override
  State<LivingFilmReelDialog> createState() => _LivingFilmReelDialogState();
}

class _LivingFilmReelDialogState extends State<LivingFilmReelDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slideCtrl;
  late int _index;
  bool _paused = false;
  bool _muted = false;

  Moment get _current => widget.moments[_index];

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.moments.length - 1);
    _slideCtrl = AnimationController(vsync: this)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          _advance(1, wrap: true);
        }
      });
    _playCurrentSlide();
  }

  @override
  void dispose() {
    unawaited(AudioBiteService.instance.stopPlayback());
    _slideCtrl.dispose();
    super.dispose();
  }

  void _playCurrentSlide() {
    final m = _current;
    unawaited(AudioBiteService.instance.stopPlayback());
    if (!m.hasVideo && m.hasAudio && !_muted) {
      unawaited(
        AudioBiteService.instance.togglePlayback(
          momentId: m.id,
          relativeAudioPath: m.audioPath!,
        ),
      );
    }
    final durationMs = m.hasVideo
        ? 3600
        : ((m.hasAudio && !_muted) ? 4300 : 2400);
    _slideCtrl
      ..duration = Duration(milliseconds: durationMs)
      ..forward(from: 0.0);
  }

  void _toggleMute() {
    HapticFeedback.selectionClick();
    final nextMuted = !_muted;
    setState(() => _muted = nextMuted);
    if (nextMuted) {
      unawaited(AudioBiteService.instance.stopPlayback());
    } else if (!_current.hasVideo && _current.hasAudio && !_paused) {
      unawaited(
        AudioBiteService.instance.togglePlayback(
          momentId: _current.id,
          relativeAudioPath: _current.audioPath!,
        ),
      );
    }
  }

  void _advance(int delta, {bool wrap = false}) {
    if (widget.moments.isEmpty) return;
    var next = _index + delta;
    if (next < 0) {
      next = 0;
    } else if (next >= widget.moments.length) {
      if (wrap) {
        next = 0;
      } else {
        Navigator.of(context).pop();
        return;
      }
    }
    HapticFeedback.selectionClick();
    setState(() {
      _index = next;
      _paused = false;
    });
    _playCurrentSlide();
  }

  void _setPaused(bool paused) {
    if (_paused == paused) return;
    setState(() => _paused = paused);
    if (paused) {
      _slideCtrl.stop();
      unawaited(AudioBiteService.instance.stopPlayback());
    } else {
      _slideCtrl.forward();
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = _current;
    final blob = m.effectiveBlobSpec;
    final glowColor = Color(m.dominantColor ?? 0xFF5A4636);
    final pad = MediaQuery.paddingOf(context);
    final count = widget.moments.length;
    final hasAnySoundSource =
        widget.moments.any((x) => x.hasAudio || x.hasVideo);
    final milestoneLabel = widget.personaProfile.formatMilestoneForDate(
      parseLocalDate(m.localDate),
      isVi: widget.l10n.isVi,
    );

    return Scaffold(
      backgroundColor: JotlookBrandTokens.primary,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) {
          final w = MediaQuery.sizeOf(context).width;
          if (details.localPosition.dx < w * 0.30) {
            _advance(-1);
          } else {
            _advance(1);
          }
        },
        onLongPressStart: (_) => _setPaused(true),
        onLongPressEnd: (_) => _setPaused(false),
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) > 340) {
            Navigator.of(context).pop();
          }
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Smooth real-color cinema ambient backdrop
            AnimatedContainer(
              duration: const Duration(milliseconds: 620),
              curve: kEditorialCurve,
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.0, -0.10),
                  radius: 0.98,
                  colors: [
                    glowColor.withValues(alpha: 0.24),
                    glowColor.withValues(alpha: 0.08),
                    JotlookBrandTokens.primary,
                  ],
                  stops: const [0.0, 0.52, 1.0],
                ),
              ),
            ),

            // Top segmented story progress + header actions
            Positioned(
              top: pad.top + 10,
              left: 16,
              right: 16,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedBuilder(
                    animation: _slideCtrl,
                    builder: (_, _) {
                      if (count > 24) {
                        final overall = ((_index + _slideCtrl.value) / count)
                            .clamp(0.0, 1.0);
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(
                            value: overall,
                            minHeight: 2.5,
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.16),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              Color(0xFFF5EFE6),
                            ),
                          ),
                        );
                      }
                      return Row(
                        children: [
                          for (var i = 0; i < count; i++) ...[
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(2),
                                child: LinearProgressIndicator(
                                  value: i < _index
                                      ? 1.0
                                      : (i == _index ? _slideCtrl.value : 0.0),
                                  minHeight: 2.4,
                                  backgroundColor:
                                      Colors.white.withValues(alpha: 0.18),
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(
                                    Color(0xFFF5EFE6),
                                  ),
                                ),
                              ),
                            ),
                            if (i < count - 1) const SizedBox(width: 4),
                          ],
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (m.hasVideo) ...[
                        Container(
                          width: 6.5,
                          height: 6.5,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: JotlookBrandTokens.brandPrimary,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Expanded(
                        child: Text(
                          milestoneLabel != null
                              ? '$milestoneLabel · ${_index + 1}/$count'
                              : '${m.localDate} · ${_index + 1}/$count',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: jotlookNumericStyle(
                            color: Colors.white.withValues(alpha: 0.84),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (hasAnySoundSource) ...[
                        StrokeIconButton(
                          icon: _muted
                              ? LucideIcons.volumeX
                              : LucideIcons.volume2,
                          size: 18,
                          color: Colors.white.withValues(
                            alpha: _muted ? 0.55 : 0.94,
                          ),
                          tooltip: _muted
                              ? (widget.l10n.isVi ? 'Bật tiếng' : 'Unmute')
                              : (widget.l10n.isVi ? 'Tắt tiếng' : 'Mute'),
                          onTap: _toggleMute,
                        ),
                        const SizedBox(width: 4),
                      ],
                      if (widget.canExportMp4 && widget.onExportMp4 != null)
                        JotlookTapScale(
                          onTap: widget.onExportMp4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  LucideIcons.clapperboard,
                                  size: 13,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'MP4',
                                  style: jotlookNumericStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(width: 6),
                      StrokeIconButton(
                        icon: LucideIcons.x,
                        color: Colors.white,
                        tooltip: widget.l10n.isVi ? 'Đóng' : 'Close',
                        onTap: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Centerpiece organic droplet: real 3s Living Motion Video OR Ken Burns still
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 380),
                      switchInCurve: kEditorialCurve,
                      switchOutCurve: Curves.easeOut,
                      child: SizedBox(
                        key: ValueKey('reel_${m.id}'),
                        width: 318,
                        height: 318,
                        child: m.hasVideo
                            ? Stack(
                                fit: StackFit.expand,
                                children: [
                                  ClipPath(
                                    clipper: OrganicBlobClipper(blob),
                                    child: LivingVideoPlayer(
                                      relativeVideoPath: m.videoPath!,
                                      coverRelativePath: m.imagePath,
                                      muted: _muted,
                                      looping: false,
                                      playing: !_paused,
                                      onCompleted: () {
                                        if (mounted && !_paused) {
                                          _advance(1, wrap: true);
                                        }
                                      },
                                    ),
                                  ),
                                  IgnorePointer(
                                    child: CustomPaint(
                                      painter: OrganicBlobBorderPainter(
                                        spec: blob,
                                        color: Colors.white
                                            .withValues(alpha: 0.24),
                                        strokeWidth: 0.9,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : AnimatedBuilder(
                                animation: _slideCtrl,
                                builder: (_, child) => Transform.scale(
                                  scale: 1.0 + 0.036 * _slideCtrl.value,
                                  child: child,
                                ),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    ClipPath(
                                      clipper: OrganicBlobClipper(blob),
                                      child: RelativeImage(
                                        relativePath: m.imagePath,
                                        cacheWidth: 1080,
                                      ),
                                    ),
                                    IgnorePointer(
                                      child: CustomPaint(
                                        painter: OrganicBlobBorderPainter(
                                          spec: blob,
                                          color: Colors.white
                                              .withValues(alpha: 0.24),
                                          strokeWidth: 0.9,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 280),
                      child: Column(
                        key: ValueKey('meta_${m.id}'),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (m.caption.trim().isNotEmpty)
                            Text(
                              m.caption.trim(),
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFFF5EFE6),
                                fontSize: 15.5,
                                fontWeight: FontWeight.w500,
                                height: 1.4,
                              ),
                            ),
                          if (!m.hideLocation &&
                              (m.locationLabel ?? '').isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              m.locationLabel!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.62),
                                fontSize: 12,
                              ),
                            ),
                          ],
                          if (!m.hasVideo && m.hasAudio) ...[
                            const SizedBox(height: 12),
                            JotlookAudioWavePill(
                              momentId: m.id,
                              relativeAudioPath: m.audioPath!,
                              isVi: widget.l10n.isVi,
                              onDarkBackdrop: true,
                            ),
                          ],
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
