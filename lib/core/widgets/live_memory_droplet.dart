import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models/moment.dart';
import '../design_system/jotlook_tokens.dart';
import '../graphics/living_bubble_painter.dart';
import '../theme/jotlook_theme.dart';
import '../utils/organic_blob.dart';
import 'jotlook_widgets.dart';
import 'living_video_player.dart';

/// Organic photo droplet with true iPhone-style hold-to-play Live Photo:
/// - Renders a lightweight static organic droplet at rest (zero video decoders)
/// - When [moment.hasVideo] is true and not sealed, pressing and holding
///   gently scales the droplet and wakes [LivingVideoPlayer] WITH real sound;
///   releasing or completion smoothly returns to the crisp still frame.
class LiveMemoryDroplet extends StatefulWidget {
  const LiveMemoryDroplet({
    super.key,
    required this.moment,
    required this.isVi,
    this.onTap,
    this.cacheWidth = 900,
    this.rimThickness = 1.7,
    this.rimIntensity = 0.82,
    this.showLiveBadge = true,
    this.showOneTimeHoldHint = false,
    this.allowHoldToPlay = true,
    this.externalPlaying = false,
    this.onLiveHoldStarted,
    this.onPlaybackFinished,
  });

  final Moment moment;
  final bool isVi;
  final VoidCallback? onTap;
  final int cacheWidth;
  final double rimThickness;
  final double rimIntensity;
  final bool showLiveBadge;
  final bool showOneTimeHoldHint;
  final bool allowHoldToPlay;
  final bool externalPlaying;
  final VoidCallback? onLiveHoldStarted;
  final VoidCallback? onPlaybackFinished;

  @override
  State<LiveMemoryDroplet> createState() => _LiveMemoryDropletState();
}

class _LiveMemoryDropletState extends State<LiveMemoryDroplet> {
  bool _holdingLive = false;

  bool get _canPlayLive =>
      !widget.moment.isSealed &&
      widget.moment.hasVideo &&
      widget.moment.videoPath != null;

  bool get _isLivePlaying =>
      _canPlayLive && (_holdingLive || widget.externalPlaying);

  void _startHoldLive() {
    if (!widget.allowHoldToPlay || !_canPlayLive) return;
    HapticFeedback.lightImpact();
    widget.onLiveHoldStarted?.call();
    setState(() => _holdingLive = true);
  }

  void _stopHoldLive() {
    if (!_holdingLive) return;
    setState(() => _holdingLive = false);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final m = widget.moment;
    final sealed = m.isSealed;
    final spec = m.effectiveMemoryDna.effectiveBlobSpec;
    final playing = _isLivePlaying;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onLongPressStart: _canPlayLive && widget.allowHoldToPlay
          ? (_) => _startHoldLive()
          : null,
      onLongPressEnd: _canPlayLive && widget.allowHoldToPlay
          ? (_) => _stopHoldLive()
          : null,
      onLongPressCancel: _canPlayLive && widget.allowHoldToPlay
          ? _stopHoldLive
          : null,
      child: AnimatedScale(
        scale: playing ? 1.026 : 1.0,
        duration: JotlookMotion.resolve(
          context,
          const Duration(milliseconds: 220),
        ),
        curve: kEditorialCurve,
        child: LayoutBuilder(
          builder: (_, box) {
            final path = OrganicBlobPathGenerator.buildPath(box.biggest, spec);

            if (sealed) {
              return Stack(
                fit: StackFit.expand,
                children: [
                  ClipPath(
                    clipper: OrganicBlobClipper(spec),
                    child: Container(
                      color: tokens.isDark
                          ? const Color(0xFF1A2939)
                          : const Color(0xFFFBF8F1),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  tokens.bubbleSky,
                                  tokens.bubbleLavender,
                                ],
                              ),
                            ),
                            child: const Icon(
                              LucideIcons.lock,
                              size: 20,
                              color: Color(0xFF253849),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            widget.isVi ? 'Thư hẹn giờ' : 'Time Capsule',
                            style: JotlookTypography.body(tokens.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IgnorePointer(
                    child: CustomPaint(
                      painter: LivingBubbleOverlayPainter(
                        path: path,
                        tokens: tokens,
                        rimThickness: widget.rimThickness,
                        intensity: widget.rimIntensity * 0.85,
                      ),
                    ),
                  ),
                ],
              );
            }

            return Stack(
              fit: StackFit.expand,
              children: [
                ClipPath(
                  clipper: OrganicBlobClipper(spec),
                  child: playing
                      ? LivingVideoPlayer(
                          key: ValueKey('live_${m.id}'),
                          relativeVideoPath: m.videoPath!,
                          coverRelativePath: m.imagePath,
                          muted: false,
                          looping: false,
                          playing: true,
                          onCompleted: () {
                            if (mounted) {
                              setState(() => _holdingLive = false);
                            }
                            widget.onPlaybackFinished?.call();
                          },
                        )
                      : RelativeImage(
                          relativePath: m.imagePath,
                          cacheWidth: widget.cacheWidth,
                        ),
                ),
                IgnorePointer(
                  child: CustomPaint(
                    painter: LivingBubbleOverlayPainter(
                      path: path,
                      tokens: tokens,
                      rimThickness:
                          playing ? widget.rimThickness + 0.5 : widget.rimThickness,
                      intensity: playing ? 1.0 : widget.rimIntensity,
                    ),
                  ),
                ),
                if (widget.showLiveBadge && _canPlayLive)
                  Positioned(
                    top: 16,
                    left: 18,
                    child: IgnorePointer(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: playing
                              ? tokens.brandAccent.withValues(alpha: 0.88)
                              : Colors.black.withValues(alpha: 0.34),
                          borderRadius: JotlookRadius.brFull,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CustomPaint(
                              size: const Size(12, 12),
                              painter: _TinyLiveEmblemPainter(
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Text(
                              'LIVE',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (widget.showOneTimeHoldHint && _canPlayLive && !playing)
                  Positioned(
                    bottom: 18,
                    left: 24,
                    right: 24,
                    child: IgnorePointer(
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.36),
                            borderRadius: JotlookRadius.brFull,
                          ),
                          child: Text(
                            widget.isVi
                                ? 'Chạm giữ để xem Live'
                                : 'Press & hold for Live',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TinyLiveEmblemPainter extends CustomPainter {
  const _TinyLiveEmblemPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final outerR = size.shortestSide * 0.45;
    final midR = size.shortestSide * 0.25;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round;
    const n = 6;
    final rect = Rect.fromCircle(center: c, radius: outerR);
    for (var i = 0; i < n; i++) {
      canvas.drawArc(
        rect,
        (math.pi * 2 * i / n) + 0.15,
        (math.pi * 2 / n) * 0.46,
        false,
        p,
      );
    }
    canvas.drawCircle(c, midR, p);
    canvas.drawCircle(c, size.shortestSide * 0.10, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _TinyLiveEmblemPainter oldDelegate) =>
      oldDelegate.color != color;
}
