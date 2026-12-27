import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/graphics/living_bubble_painter.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/organic_blob.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../core/widgets/living_video_player.dart';
import '../../data/models/moment.dart';
import '../../services/story_share_service.dart';

class _JarBody {
  _JarBody({
    required this.moment,
    required this.pos,
    required this.vel,
    required this.radius,
  });

  final Moment moment;
  Offset pos;
  Offset vel;
  double radius;
  bool dragging = false;
}

/// Monthly Living Memory Jar — Soft Sky Minimal Glass Vessel.
///
/// Renders the selected month's memories as organic iridescent droplets settling
/// naturally inside a delicate rounded glass vessel with real 2D gravity,
/// elastic bubble-to-bubble collisions, native device-tilt sway, finger stir,
/// hold-to-play Live Photo previews, and 1-tap 9:16 Poster export.
class MemoryJarView extends StatefulWidget {
  final int year;
  final int month;
  final List<Moment> monthMoments;
  final AppL10n l10n;
  final bool enableGyroscope;
  final bool showOneTimeTiltHint;
  final VoidCallback? onDismissTiltHint;
  final VoidCallback onPrevMonth;
  final VoidCallback onNextMonth;
  final ValueChanged<Moment> onOpenMoment;
  final VoidCallback onCaptureNow;

  const MemoryJarView({
    super.key,
    required this.year,
    required this.month,
    required this.monthMoments,
    required this.l10n,
    required this.enableGyroscope,
    this.showOneTimeTiltHint = false,
    this.onDismissTiltHint,
    required this.onPrevMonth,
    required this.onNextMonth,
    required this.onOpenMoment,
    required this.onCaptureNow,
  });

  @override
  State<MemoryJarView> createState() => _MemoryJarViewState();
}

class _MemoryJarViewState extends State<MemoryJarView>
    with SingleTickerProviderStateMixin {
  static const EventChannel _gravityCh =
      EventChannel('com.phd.jotlook/gravity_tilt');

  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;
  Size _jarSize = Size.zero;
  final List<_JarBody> _bodies = [];
  StreamSubscription<dynamic>? _gravitySub;
  Offset _gravity = const Offset(0.0, 1.0);
  double _idleSec = 0.0;
  String? _holdingLiveId;
  bool _exportingPoster = false;
  bool _dismissedTiltHintLocally = false;

  static const int _kMaxJarDrops = 32;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _syncGravitySubscription();
  }

  @override
  void didUpdateWidget(covariant MemoryJarView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enableGyroscope != widget.enableGyroscope) {
      _syncGravitySubscription();
    }
    if (oldWidget.year != widget.year ||
        oldWidget.month != widget.month ||
        !_sameMomentList(oldWidget.monthMoments, widget.monthMoments)) {
      _holdingLiveId = null;
      _rebuildBodies();
    }
  }

  bool _sameMomentList(List<Moment> a, List<Moment> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].videoPath != b[i].videoPath ||
          a[i].unlockAt != b[i].unlockAt) {
        return false;
      }
    }
    return true;
  }

  void _syncGravitySubscription() {
    _gravitySub?.cancel();
    _gravitySub = null;
    if (!widget.enableGyroscope || !Platform.isAndroid) {
      _gravity = const Offset(0.0, 1.0);
      return;
    }
    try {
      _gravitySub = _gravityCh.receiveBroadcastStream().listen(
        (event) {
          if (!mounted) return;
          if (event is List && event.length >= 2) {
            final gx = (event[0] as num).toDouble().clamp(-1.0, 1.0);
            final gy = (event[1] as num).toDouble().clamp(-0.6, 1.2);
            final next = Offset(gx, gy.abs() < 0.25 ? 0.55 : gy);
            if ((next - _gravity).distance > 0.06) {
              _gravity = Offset.lerp(_gravity, next, 0.35)!;
              _wakePhysics();
              if ((gx.abs() > 0.28) && !_dismissedTiltHintLocally) {
                _dismissTiltHint();
              }
            }
          }
        },
        onError: (_) {},
      );
    } catch (_) {}
  }

  void _dismissTiltHint() {
    if (_dismissedTiltHintLocally) return;
    _dismissedTiltHintLocally = true;
    widget.onDismissTiltHint?.call();
    if (mounted) setState(() {});
  }

  void _wakePhysics() {
    _idleSec = 0.0;
    if (!_ticker.isActive && _bodies.isNotEmpty) {
      _lastTick = Duration.zero;
      _ticker.start();
    }
  }

  void _rebuildBodies() {
    if (_jarSize.width <= 40 || _jarSize.height <= 40) return;
    final visible = widget.monthMoments.take(_kMaxJarDrops).toList();
    if (visible.isEmpty) {
      _bodies.clear();
      _ticker.stop();
      return;
    }

    final count = visible.length;
    final baseRadius = count <= 4
        ? (_jarSize.width * 0.145).clamp(36.0, 50.0)
        : count <= 10
            ? (_jarSize.width * 0.122).clamp(30.0, 42.0)
            : count <= 20
                ? (_jarSize.width * 0.102).clamp(25.0, 35.0)
                : (_jarSize.width * 0.088).clamp(22.0, 30.0);

    final prevById = {for (final b in _bodies) b.moment.id: b};
    final next = <_JarBody>[];
    final rng = math.Random(widget.year * 100 + widget.month);

    for (var i = 0; i < visible.length; i++) {
      final m = visible[i];
      final existing = prevById[m.id];
      final r = (baseRadius * (0.90 + (m.id.hashCode.abs() % 21) * 0.01))
          .clamp(21.0, 54.0);
      if (existing != null) {
        next.add(
          _JarBody(
            moment: m,
            pos: Offset(
              existing.pos.dx.clamp(r + 10, _jarSize.width - r - 10),
              existing.pos.dy.clamp(r + 10, _jarSize.height - r - 10),
            ),
            vel: existing.vel,
            radius: r,
          ),
        );
      } else {
        // Stagger initial drop positions cleanly from the upper jar so bubbles
        // cascade gently down and nestle together on first open.
        final cols = math.max(2, (_jarSize.width / (r * 2.25)).floor());
        final col = i % cols;
        final row = i ~/ cols;
        final colSpan = (_jarSize.width - 28 - r * 2) / math.max(1, cols - 1);
        final x = cols == 1
            ? _jarSize.width / 2
            : (14 + r + col * colSpan + (rng.nextDouble() - 0.5) * 14)
                .clamp(r + 12, _jarSize.width - r - 12);
        final y = (_jarSize.height - r - 18 - row * (r * 1.95))
            .clamp(r + 16, _jarSize.height - r - 12);
        next.add(
          _JarBody(
            moment: m,
            pos: Offset(x, y),
            vel: Offset((rng.nextDouble() - 0.5) * 28, 30 + rng.nextDouble() * 40),
            radius: r,
          ),
        );
      }
    }

    _bodies
      ..clear()
      ..addAll(next);

    // Run 8 fast settle iterations immediately so static renders & Reduce Motion
    // look naturally packed on frame 1 without overlap!
    for (var k = 0; k < 8; k++) {
      _stepPhysics(1 / 60);
    }

    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (!reduceMotion) {
      _wakePhysics();
    }
  }

  void _onTick(Duration elapsed) {
    if (!mounted || _bodies.isEmpty || _jarSize.isEmpty) {
      _ticker.stop();
      return;
    }
    final dt = _lastTick == Duration.zero
        ? (1.0 / 60.0)
        : ((elapsed - _lastTick).inMicroseconds / 1e6).clamp(0.004, 0.033);
    _lastTick = elapsed;

    final maxSpeed = _stepPhysics(dt);
    if (maxSpeed < 4.5) {
      _idleSec += dt;
      if (_idleSec > 1.8 && _holdingLiveId == null) {
        _ticker.stop();
      }
    } else {
      _idleSec = 0.0;
    }
    setState(() {});
  }

  double _stepPhysics(double dt) {
    final w = _jarSize.width;
    final h = _jarSize.height;
    if (w <= 20 || h <= 20) return 0.0;

    final gVec = _gravity * 540.0;
    final damping = math.pow(0.92, dt * 60.0).toDouble();

    for (final b in _bodies) {
      if (b.dragging) continue;
      b.vel = (b.vel + gVec * dt) * damping;
      b.pos += b.vel * dt;
    }

    // 2 passes of elastic bubble-to-bubble collision + curved vessel wall bounce
    for (var pass = 0; pass < 2; pass++) {
      for (var i = 0; i < _bodies.length; i++) {
        final a = _bodies[i];
        for (var j = i + 1; j < _bodies.length; j++) {
          final b = _bodies[j];
          final delta = b.pos - a.pos;
          final dist = delta.distance;
          final minDist = a.radius + b.radius + 3.0;
          if (dist < minDist) {
            final dir = dist > 1e-3 ? delta / dist : const Offset(1, 0);
            final overlap = (minDist - dist) * 0.5;
            if (!a.dragging) a.pos -= dir * overlap;
            if (!b.dragging) b.pos += dir * overlap;

            final relVel = b.vel - a.vel;
            final approach = relVel.dx * dir.dx + relVel.dy * dir.dy;
            if (approach < 0) {
              const restitution = 0.34;
              final imp = -(1 + restitution) * approach * 0.5;
              if (!a.dragging) a.vel -= dir * imp;
              if (!b.dragging) b.vel += dir * imp;
            }
          }
        }
      }

      // Rounded jar wall containment (narrower curved bottom corners)
      const pad = 12.0;
      const bottomCornerR = 54.0;
      for (final b in _bodies) {
        final r = b.radius;
        final minX = pad + r;
        final maxX = math.max(minX, w - pad - r);
        final minY = pad + r;
        final maxY = math.max(minY, h - pad - r);

        if (b.pos.dx < minX) {
          b.pos = Offset(minX, b.pos.dy);
          if (b.vel.dx < 0) b.vel = Offset(-b.vel.dx * 0.36, b.vel.dy);
        } else if (b.pos.dx > maxX) {
          b.pos = Offset(maxX, b.pos.dy);
          if (b.vel.dx > 0) b.vel = Offset(-b.vel.dx * 0.36, b.vel.dy);
        }

        if (b.pos.dy < minY) {
          b.pos = Offset(b.pos.dx, minY);
          if (b.vel.dy < 0) b.vel = Offset(b.vel.dx, -b.vel.dy * 0.32);
        } else if (b.pos.dy > maxY) {
          b.pos = Offset(b.pos.dx, maxY);
          if (b.vel.dy > 0) b.vel = Offset(b.vel.dx * 0.92, -b.vel.dy * 0.28);
        }

        // Smooth bottom corner arc nudge so droplets nestle along curved glass
        if (b.pos.dy > h - pad - bottomCornerR) {
          final leftCornerCenter =
              Offset(pad + bottomCornerR, h - pad - bottomCornerR);
          final rightCornerCenter =
              Offset(w - pad - bottomCornerR, h - pad - bottomCornerR);
          final maxCornerDist = math.max(8.0, bottomCornerR - r);
          if (b.pos.dx < leftCornerCenter.dx) {
            final v = b.pos - leftCornerCenter;
            if (v.distance > maxCornerDist && v.distance > 1e-3) {
              final n = v / v.distance;
              b.pos = leftCornerCenter + n * maxCornerDist;
            }
          } else if (b.pos.dx > rightCornerCenter.dx) {
            final v = b.pos - rightCornerCenter;
            if (v.distance > maxCornerDist && v.distance > 1e-3) {
              final n = v / v.distance;
              b.pos = rightCornerCenter + n * maxCornerDist;
            }
          }
        }
      }
    }

    var maxSpeed = 0.0;
    for (final b in _bodies) {
      final s = b.vel.distance;
      if (s > maxSpeed) maxSpeed = s;
    }
    return maxSpeed;
  }

  Future<void> _exportPoster(bool isDark) async {
    if (_exportingPoster || _bodies.isEmpty || _jarSize.isEmpty) return;
    setState(() => _exportingPoster = true);
    HapticFeedback.lightImpact();
    try {
      final isVi = widget.l10n.isVi;
      final liveCount =
          widget.monthMoments.where((m) => !m.isSealed && m.hasVideo).length;
      final summary = liveCount > 0
          ? (isVi
              ? '${widget.monthMoments.length} kỷ niệm · $liveCount Live'
              : '${widget.monthMoments.length} memories · $liveCount Live')
          : (isVi
              ? '${widget.monthMoments.length} kỷ niệm'
              : '${widget.monthMoments.length} memories');

      final drops = _bodies
          .map(
            (b) => JarPosterDrop(
              moment: b.moment,
              nx: (b.pos.dx / _jarSize.width).clamp(0.08, 0.92),
              ny: (b.pos.dy / _jarSize.height).clamp(0.08, 0.92),
              nRadius: (b.radius / _jarSize.width).clamp(0.06, 0.22),
            ),
          )
          .toList(growable: false);

      await StoryShareService.instance.shareJarPoster(
        monthTitle: widget.l10n.monthYearTitle(widget.year, widget.month),
        countSummary: summary,
        drops: drops,
        isDark: isDark,
      );
    } finally {
      if (mounted) setState(() => _exportingPoster = false);
    }
  }

  @override
  void dispose() {
    _gravitySub?.cancel();
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final layout = JotlookLayoutInfo.of(context);
    final isVi = widget.l10n.isVi;
    final total = widget.monthMoments.length;
    final liveCount =
        widget.monthMoments.where((m) => !m.isSealed && m.hasVideo).length;
    final palette = widget.monthMoments
        .where((m) => !m.isSealed && m.dominantColor != null)
        .map((m) => Color(m.dominantColor!))
        .take(5)
        .toList();

    final heldLiveMoment = _holdingLiveId == null
        ? null
        : widget.monthMoments
            .where((m) => m.id == _holdingLiveId && m.hasVideo && !m.isSealed)
            .firstOrNull;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        layout.horizontalPadding,
        2,
        layout.horizontalPadding,
        6,
      ),
      child: Column(
        children: [
          // Month selector + 1-tap Share Jar Poster borderless glyph
          Row(
            children: [
              StrokeIconButton(
                icon: LucideIcons.chevronLeft,
                tooltip: isVi ? 'Tháng trước' : 'Previous month',
                onTap: widget.onPrevMonth,
              ),
              Expanded(
                child: Text(
                  widget.l10n.monthYearTitle(widget.year, widget.month),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: JotlookTypography.title(tokens.textPrimary),
                ),
              ),
              StrokeIconButton(
                icon: LucideIcons.chevronRight,
                tooltip: isVi ? 'Tháng sau' : 'Next month',
                onTap: widget.onNextMonth,
              ),
              if (total > 0)
                _exportingPoster
                    ? SizedBox(
                        width: 48,
                        height: 48,
                        child: Center(
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.8,
                              color: tokens.brandAccent,
                            ),
                          ),
                        ),
                      )
                    : StrokeIconButton(
                        icon: LucideIcons.share2,
                        color: tokens.brandAccent,
                        size: 20,
                        tooltip: isVi
                            ? 'Chia sẻ Poster Lọ tháng này'
                            : 'Share Monthly Jar Poster',
                        onTap: () => _exportPoster(tokens.isDark),
                      ),
            ],
          ),
          const SizedBox(height: 8),

          // Main Minimal Soft-Glass Memory Jar Vessel
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: LayoutBuilder(
                  builder: (_, constraints) {
                    final nextSize = Size(
                      constraints.maxWidth,
                      constraints.maxHeight.clamp(220.0, 560.0),
                    );
                    if ((nextSize.width - _jarSize.width).abs() > 2 ||
                        (nextSize.height - _jarSize.height).abs() > 2) {
                      _jarSize = nextSize;
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) {
                          _rebuildBodies();
                          setState(() {});
                        }
                      });
                    }

                    final jarRRect = RRect.fromRectAndCorners(
                      Offset.zero & nextSize,
                      topLeft: const Radius.circular(42),
                      topRight: const Radius.circular(42),
                      bottomLeft: const Radius.circular(60),
                      bottomRight: const Radius.circular(60),
                    );
                    final jarPath = Path()..addRRect(jarRRect);

                    return SizedBox(
                      width: nextSize.width,
                      height: nextSize.height,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // Subtle translucent glass vessel body
                          ClipPath(
                            clipper: _RRectPathClipper(jarPath),
                            child: Container(
                              color: tokens.isDark
                                  ? tokens.surface.withValues(alpha: 0.52)
                                  : tokens.surface.withValues(alpha: 0.72),
                              child: total == 0
                                  ? Center(
                                      child: Padding(
                                        padding: const EdgeInsets.all(24),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              LucideIcons.droplets,
                                              size: 32,
                                              color: tokens.brandAccent
                                                  .withValues(alpha: 0.7),
                                            ),
                                            const SizedBox(height: 12),
                                            Text(
                                              isVi
                                                  ? 'Lọ tháng này còn trống'
                                                  : 'This month\'s jar is empty',
                                              textAlign: TextAlign.center,
                                              style: JotlookTypography.body(
                                                tokens.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              isVi
                                                  ? 'Chụp một khoảnh khắc để thả giọt đầu tiên.'
                                                  : 'Capture a moment to drop your first bubble.',
                                              textAlign: TextAlign.center,
                                              style: JotlookTypography.caption(
                                                tokens.textSecondary,
                                              ),
                                            ),
                                            const SizedBox(height: 16),
                                            JotlookButton(
                                              label: isVi
                                                  ? 'Chụp ngay'
                                                  : 'Capture now',
                                              size: JotlookButtonSize.sm,
                                              onPressed: widget.onCaptureNow,
                                            ),
                                          ],
                                        ),
                                      ),
                                    )
                                  : Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        // Subtle inner glass reflection arc at top-left
                                        Positioned.fill(
                                          child: IgnorePointer(
                                            child: CustomPaint(
                                              painter: _JarInnerSheenPainter(
                                                isDark: tokens.isDark,
                                              ),
                                            ),
                                          ),
                                        ),
                                        if (widget.showOneTimeTiltHint &&
                                            !_dismissedTiltHintLocally &&
                                            total <= 8)
                                          Positioned(
                                            top: 24,
                                            left: 24,
                                            right: 24,
                                            child: IgnorePointer(
                                              child: Text(
                                                isVi
                                                    ? 'Nghiêng máy hoặc kéo để khuấy lọ'
                                                    : 'Tilt or drag to stir your jar',
                                                textAlign: TextAlign.center,
                                                style: JotlookTypography.caption(
                                                  tokens.textSecondary
                                                      .withValues(alpha: 0.72),
                                                ),
                                              ),
                                            ),
                                          ),
                                        for (final b in _bodies)
                                          _buildJarBubble(tokens, b),
                                      ],
                                    ),
                            ),
                          ),

                          // Pure-vector Fresnel rim around the glass jar
                          IgnorePointer(
                            child: CustomPaint(
                              size: nextSize,
                              painter: LivingBubbleOverlayPainter(
                                path: jarPath,
                                tokens: tokens,
                                rimThickness: 1.6,
                                intensity: 0.80,
                                advancedReflections: true,
                              ),
                            ),
                          ),

                          // Hold-to-play floating Live Photo preview bubble right over the Jar!
                          if (heldLiveMoment != null)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: Center(
                                  child: SizedBox(
                                    width: math.min(nextSize.width * 0.72, 260),
                                    height:
                                        math.min(nextSize.width * 0.72, 260),
                                    child: ClipPath(
                                      clipper: OrganicBlobClipper(
                                        heldLiveMoment.effectiveBlobSpec,
                                      ),
                                      child: LivingVideoPlayer(
                                        key: ValueKey(
                                          'jar_live_${heldLiveMoment.id}',
                                        ),
                                        relativeVideoPath:
                                            heldLiveMoment.videoPath!,
                                        coverRelativePath:
                                            heldLiveMoment.imagePath,
                                        muted: false,
                                        looping: false,
                                        playing: true,
                                        onCompleted: () {
                                          if (mounted) {
                                            setState(
                                              () => _holdingLiveId = null,
                                            );
                                          }
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),

          // Quiet single-line month palette & memory count beneath the jar
          if (total > 0)
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 2),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final c in palette)
                    Container(
                      width: 7,
                      height: 7,
                      margin: const EdgeInsets.only(right: 5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c,
                      ),
                    ),
                  if (palette.isNotEmpty) const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      liveCount > 0
                          ? (isVi
                              ? '$total kỷ niệm · $liveCount Live'
                              : '$total memories · $liveCount Live')
                          : (isVi
                              ? '$total kỷ niệm'
                              : '$total memories'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: JotlookTypography.numeric(
                        tokens.textSecondary,
                        size: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildJarBubble(JotlookThemeTokens tokens, _JarBody body) {
    final m = body.moment;
    final diameter = body.radius * 2;
    final spec = m.effectiveBlobSpec;
    final isSealed = m.isSealed;
    final canLive = !isSealed && m.hasVideo && m.videoPath != null;

    return Positioned(
      left: body.pos.dx - body.radius,
      top: body.pos.dy - body.radius,
      width: diameter,
      height: diameter,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onOpenMoment(m);
        },
        onLongPressStart: canLive
            ? (_) {
                HapticFeedback.lightImpact();
                setState(() => _holdingLiveId = m.id);
              }
            : null,
        onLongPressEnd: canLive
            ? (_) {
                if (_holdingLiveId == m.id) {
                  setState(() => _holdingLiveId = null);
                }
              }
            : null,
        onLongPressCancel: canLive
            ? () {
                if (_holdingLiveId == m.id) {
                  setState(() => _holdingLiveId = null);
                }
              }
            : null,
        onPanStart: (_) {
          body.dragging = true;
          _dismissTiltHint();
          _wakePhysics();
        },
        onPanUpdate: (d) {
          body.pos = Offset(
            (body.pos.dx + d.delta.dx).clamp(
              body.radius + 10,
              math.max(body.radius + 10, _jarSize.width - body.radius - 10),
            ),
            (body.pos.dy + d.delta.dy).clamp(
              body.radius + 10,
              math.max(body.radius + 10, _jarSize.height - body.radius - 10),
            ),
          );
          body.vel = d.delta * 26.0;
          _wakePhysics();
        },
        onPanEnd: (d) {
          body.dragging = false;
          body.vel = Offset(
            d.velocity.pixelsPerSecond.dx.clamp(-420.0, 420.0),
            d.velocity.pixelsPerSecond.dy.clamp(-420.0, 420.0),
          );
          _wakePhysics();
        },
        onPanCancel: () {
          body.dragging = false;
          _wakePhysics();
        },
        child: LayoutBuilder(
          builder: (_, box) {
            final path = OrganicBlobPathGenerator.buildPath(box.biggest, spec);
            return Stack(
              fit: StackFit.expand,
              children: [
                ClipPath(
                  clipper: OrganicBlobClipper(spec),
                  child: isSealed
                      ? Container(
                          color: tokens.isDark
                              ? const Color(0xFF1A2939)
                              : const Color(0xFFFBF8F1),
                          alignment: Alignment.center,
                          child: Icon(
                            LucideIcons.lock,
                            size: (diameter * 0.28).clamp(12.0, 18.0),
                            color: tokens.brandAccent,
                          ),
                        )
                      : RelativeImage(
                          relativePath: m.thumbPath,
                          cacheWidth: 200,
                          fadeIn: false,
                        ),
                ),
                IgnorePointer(
                  child: CustomPaint(
                    painter: LivingBubbleOverlayPainter(
                      path: path,
                      tokens: tokens,
                      rimThickness: 1.25,
                      intensity: 0.78,
                      advancedReflections: false,
                    ),
                  ),
                ),
                if (canLive)
                  Positioned(
                    right: 5,
                    bottom: 5,
                    child: IgnorePointer(
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tokens.brandPrimary,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.9),
                            width: 1.2,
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

class _JarInnerSheenPainter extends CustomPainter {
  const _JarInnerSheenPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.white.withValues(alpha: isDark ? 0.08 : 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    final arc = Path()
      ..moveTo(22, 68)
      ..quadraticBezierTo(22, 22, 64, 22);
    canvas.drawPath(arc, p);
  }

  @override
  bool shouldRepaint(covariant _JarInnerSheenPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

class _RRectPathClipper extends CustomClipper<Path> {
  const _RRectPathClipper(this.path);

  final Path path;

  @override
  Path getClip(Size size) => path;

  @override
  bool shouldReclip(covariant _RRectPathClipper oldClipper) =>
      oldClipper.path != path;
}
