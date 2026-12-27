import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/audio_bite_service.dart';
import '../../services/tactile_sfx_service.dart';
import '../design_system/jotlook_tokens.dart';
import '../theme/jotlook_theme.dart';
import 'jotlook_widgets.dart';
import 'tag_icon_widget.dart';

/// Clean architectural obsidian (`#08090D`) / crisp light (`#F6F7F9`) canvas
/// synced to the official Jotlook Design System (zero muddy brown noise).
class TactileDeskBackdrop extends StatelessWidget {
  const TactileDeskBackdrop({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ColoredBox(
      color: tokens.background,
      child: child,
    );
  }
}

/// Swiss geometric archival date & milestone badge replacing decorative vintage
/// postage stamps while keeping date, milestone (baby age / pet day / trip #),
/// and tag iconography razor-sharp at a glance.
class PostageStampBadge extends StatelessWidget {
  const PostageStampBadge({
    super.key,
    required this.dayNumber,
    required this.monthLabel,
    this.badgeFooter,
    this.locationLabel,
    this.tagIconName,
    this.accentColor,
    this.seed = 0,
  });

  final String dayNumber;
  final String monthLabel;
  final String? badgeFooter;
  final String? locationLabel;
  final String? tagIconName;
  final Color? accentColor;
  final int seed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final place = locationLabel?.trim();
    final hasPlace = place != null && place.isNotEmpty;
    final footerText = (badgeFooter?.trim().isNotEmpty == true)
        ? badgeFooter!.trim()
        : (hasPlace ? place : null);
    final accent = accentColor ?? tokens.brandAccent;

    return Container(
      width: 60,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
      decoration: BoxDecoration(
        color: tokens.isDark
            ? tokens.surfaceElevated.withValues(alpha: 0.94)
            : tokens.surface.withValues(alpha: 0.96),
        borderRadius: JotlookRadius.brMd,
        border: Border.all(color: tokens.hairline, width: 0.9),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: tokens.isDark ? 0.40 : 0.10),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                monthLabel.toUpperCase(),
                style: JotlookTypography.numeric(
                  tokens.brandAccent,
                  size: 8.5,
                  weight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
              if (tagIconName != null)
                TagIconGlyph(
                  iconName: tagIconName!,
                  size: 10.5,
                  color: tokens.textPrimary,
                )
              else
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: accent,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 1),
          Text(
            dayNumber,
            style: JotlookTypography.numeric(
              tokens.textPrimary,
              size: 18,
              weight: FontWeight.w700,
              height: 1.05,
            ),
          ),
          if (footerText != null) ...[
            const SizedBox(height: 2),
            Text(
              footerText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: JotlookTypography.numeric(
                badgeFooter?.trim().isNotEmpty == true
                    ? tokens.textSecondary
                    : tokens.textMuted,
                size: 8.0,
                weight: FontWeight.w600,
                letterSpacing: 0.15,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Precision industrial audio tape player with twin spinning sprockets and
/// signature Brand Red (`#FF2D22`) active transport LED.
class TactileCassettePlayer extends StatefulWidget {
  const TactileCassettePlayer({
    super.key,
    required this.momentId,
    required this.relativeAudioPath,
    required this.isVi,
    this.compact = false,
  });

  final String momentId;
  final String relativeAudioPath;
  final bool isVi;
  final bool compact;

  @override
  State<TactileCassettePlayer> createState() => _TactileCassettePlayerState();
}

class _TactileCassettePlayerState extends State<TactileCassettePlayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spinCtrl;

  @override
  void initState() {
    super.initState();
    _spinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    );
    AudioBiteService.instance.playingMomentId.addListener(_syncPlayback);
    _syncPlayback();
  }

  void _syncPlayback() {
    final active =
        AudioBiteService.instance.playingMomentId.value == widget.momentId;
    if (active && !_spinCtrl.isAnimating) {
      _spinCtrl.repeat();
    } else if (!active && _spinCtrl.isAnimating) {
      _spinCtrl.stop();
    }
  }

  @override
  void dispose() {
    AudioBiteService.instance.playingMomentId.removeListener(_syncPlayback);
    _spinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduceMotion = JotlookMotion.reduceMotion(context);

    return ValueListenableBuilder<String?>(
      valueListenable: AudioBiteService.instance.playingMomentId,
      builder: (_, activeId, _) {
        final playing = activeId == widget.momentId;
        return Semantics(
          button: true,
          label: playing
              ? (widget.isVi ? 'Dừng phát âm thanh' : 'Stop ambient sound')
              : (widget.isVi ? 'Phát âm thanh thật' : 'Play ambient sound'),
          child: JotlookTapScale(
            scaleDown: 0.98,
            onTap: () {
              TactileSfxService.instance.playPaperTap();
              AudioBiteService.instance.togglePlayback(
                momentId: widget.momentId,
                relativeAudioPath: widget.relativeAudioPath,
              );
            },
            child: AnimatedContainer(
              duration: JotlookMotion.resolve(context, JotlookMotion.micro),
              curve: kEditorialCurve,
              padding: EdgeInsets.symmetric(
                horizontal: widget.compact ? 10 : 12,
                vertical: widget.compact ? 8 : 10,
              ),
              decoration: BoxDecoration(
                color: playing
                    ? tokens.selectedSurface
                    : tokens.surfaceSecondary,
                borderRadius: JotlookRadius.brLg,
              ),
              child: Row(
                children: [
                  Container(
                    width: widget.compact ? 56 : 66,
                    height: widget.compact ? 26 : 30,
                    decoration: BoxDecoration(
                      color: tokens.background,
                      borderRadius: JotlookRadius.brSm,
                      border: Border.all(color: tokens.hairline, width: 0.7),
                    ),
                    child: AnimatedBuilder(
                      animation: _spinCtrl,
                      builder: (_, _) => CustomPaint(
                        painter: _CassetteReelsPainter(
                          angleRad: reduceMotion
                              ? 0.0
                              : _spinCtrl.value * math.pi * 2.0,
                          playing: playing,
                          accentColor: tokens.brandAccent,
                          hubColor: tokens.textPrimary,
                          trackColor: tokens.hairline,
                          bgColor: tokens.background,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: JotlookSpacing.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: playing
                                    ? tokens.brandAccent
                                    : tokens.textMuted,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                playing
                                    ? (widget.isVi
                                        ? 'Đang phát âm thanh...'
                                        : 'Playing ambient audio...')
                                    : (widget.isVi
                                        ? 'Âm thanh thật'
                                        : 'Ambient audio'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: JotlookTypography.label(
                                  tokens.textPrimary,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          playing
                              ? (widget.isVi ? 'Chạm để dừng' : 'Tap to stop')
                              : (widget.isVi
                                  ? 'Chạm để nghe lại khoảnh khắc'
                                  : 'Tap to listen back'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: JotlookTypography.caption(tokens.textMuted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: JotlookSpacing.s8),
                  SizedBox(
                    width: 34,
                    height: 34,
                    child: Center(
                      child: Icon(
                        playing ? LucideIcons.square : LucideIcons.play,
                        size: playing ? 14 : 17,
                        color: playing
                            ? tokens.brandAccent
                            : tokens.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CassetteReelsPainter extends CustomPainter {
  const _CassetteReelsPainter({
    required this.angleRad,
    required this.playing,
    required this.accentColor,
    required this.hubColor,
    required this.trackColor,
    required this.bgColor,
  });

  final double angleRad;
  final bool playing;
  final Color accentColor;
  final Color hubColor;
  final Color trackColor;
  final Color bgColor;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2.0;
    final leftC = Offset(size.width * 0.28, cy);
    final rightC = Offset(size.width * 0.72, cy);
    final r = (size.height * 0.34).clamp(6.0, 10.0);

    canvas.drawLine(
      Offset(leftC.dx, cy + r * 0.85),
      Offset(rightC.dx, cy + r * 0.85),
      Paint()
        ..color = trackColor
        ..strokeWidth = 1.6,
    );

    void drawSpool(Offset c, double packR) {
      canvas.drawCircle(c, packR, Paint()..color = trackColor.withValues(alpha: 0.55));
      final fg = playing ? accentColor : hubColor.withValues(alpha: 0.82);
      canvas.drawCircle(
        c,
        r * 0.65,
        Paint()
          ..color = fg
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.35,
      );
      final spokePaint = Paint()
        ..color = fg
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 3; i++) {
        final a = angleRad + i * (math.pi * 2.0 / 3.0);
        canvas.drawLine(
          c + Offset(math.cos(a) * r * 0.22, math.sin(a) * r * 0.22),
          c + Offset(math.cos(a) * r * 0.60, math.sin(a) * r * 0.60),
          spokePaint,
        );
      }
      canvas.drawCircle(c, r * 0.20, Paint()..color = bgColor);
    }

    drawSpool(leftC, r * 1.0);
    drawSpool(rightC, r * 0.84);
  }

  @override
  bool shouldRepaint(covariant _CassetteReelsPainter oldDelegate) =>
      (oldDelegate.angleRad - angleRad).abs() > 0.01 ||
      oldDelegate.playing != playing;
}

/// Precision geometric sealed Time Capsule overlay with signature Brand Red
/// (`#FF2D22`) seal ring and 0.82s hold-to-unseal progress ritual.
class WaxSealEnvelopeOverlay extends StatefulWidget {
  const WaxSealEnvelopeOverlay({
    super.key,
    required this.unlockDate,
    required this.isVi,
    this.isReadyToUnseal = false,
    this.compact = false,
    this.onUnsealCompleted,
  });

  final DateTime? unlockDate;
  final bool isVi;
  final bool isReadyToUnseal;
  final bool compact;
  final VoidCallback? onUnsealCompleted;

  @override
  State<WaxSealEnvelopeOverlay> createState() => _WaxSealEnvelopeOverlayState();
}

class _WaxSealEnvelopeOverlayState extends State<WaxSealEnvelopeOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _holdCtrl;
  Offset? _downPos;
  int _lastHapticStep = 0;
  bool _completed = false;

  bool get _supportsHoldRitual =>
      widget.isReadyToUnseal &&
      !widget.compact &&
      widget.onUnsealCompleted != null;

  @override
  void initState() {
    super.initState();
    _holdCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 820),
      reverseDuration: const Duration(milliseconds: 220),
    )
      ..addListener(_onHoldTick)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed && !_completed) {
          _completed = true;
          HapticFeedback.heavyImpact();
          TactileSfxService.instance.playWaxCrack();
          widget.onUnsealCompleted?.call();
        }
      });
  }

  void _onHoldTick() {
    if (!_holdCtrl.isAnimating || _holdCtrl.status != AnimationStatus.forward) {
      return;
    }
    final v = _holdCtrl.value;
    final step = v >= 0.72 ? 3 : (v >= 0.46 ? 2 : (v >= 0.20 ? 1 : 0));
    if (step > _lastHapticStep) {
      _lastHapticStep = step;
      if (step == 3) {
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.selectionClick();
      }
    }
  }

  void _startHold(Offset pos) {
    if (!_supportsHoldRitual || _completed) return;
    _downPos = pos;
    _lastHapticStep = 0;
    HapticFeedback.lightImpact();
    _holdCtrl.forward();
  }

  void _cancelHold() {
    _downPos = null;
    if (!_completed && _holdCtrl.value > 0.0) {
      _holdCtrl.reverse();
    }
  }

  @override
  void dispose() {
    _holdCtrl.dispose();
    super.dispose();
  }

  String _countdownLabel() {
    if (widget.isReadyToUnseal || widget.unlockDate == null) {
      if (_supportsHoldRitual) {
        return widget.isVi
            ? 'Nhấn giữ để mở khóa niêm phong'
            : 'Hold seal to unlock memory';
      }
      return widget.isVi ? 'Chạm để mở niêm phong' : 'Tap to unlock capsule';
    }
    final days = widget.unlockDate!.difference(DateTime.now()).inDays + 1;
    final dd = widget.unlockDate!.day.toString().padLeft(2, '0');
    final mm = widget.unlockDate!.month.toString().padLeft(2, '0');
    final yy = widget.unlockDate!.year;
    if (days <= 1) {
      return widget.isVi
          ? 'Mở vào ngày mai · $dd/$mm/$yy'
          : 'Opens tomorrow · $dd/$mm/$yy';
    }
    return widget.isVi
        ? 'Mở sau $days ngày · $dd/$mm/$yy'
        : 'Opens in ${days}d · $dd/$mm/$yy';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    if (widget.compact) {
      return ClipRect(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 12.0, sigmaY: 12.0),
          child: CustomPaint(
            painter: _VaultEnvelopePainter(
              bgColor: tokens.isDark
                  ? const Color(0xEC1A2939)
                  : const Color(0xF5FBF8F1),
              flapColor: tokens.isDark
                  ? const Color(0xF2213447)
                  : const Color(0xFAFFFDF7),
              lineColor: tokens.isDark
                  ? tokens.hairline
                  : const Color(0xFFE6E0D4),
              openProgress: 0.0,
            ),
            child: Center(
              child: Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: widget.isReadyToUnseal
                        ? [tokens.brandAccent, tokens.bubbleLavender]
                        : [tokens.bubbleSky, tokens.bubbleLavender],
                  ),
                ),
                child: Icon(
                  widget.isReadyToUnseal
                      ? LucideIcons.lockOpen
                      : LucideIcons.lock,
                  size: 11,
                  color: widget.isReadyToUnseal
                      ? tokens.accentForeground
                      : tokens.textPrimary,
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget content = AnimatedBuilder(
      animation: _holdCtrl,
      builder: (_, _) {
        final t = _holdCtrl.value;
        final melt = Curves.easeInOutCubic.transform(t);
        final sigma = (18.0 * (1.0 - melt)).clamp(0.1, 18.0);
        final labelOpacity = (1.0 - (t * 1.4).clamp(0.0, 1.0));

        return ClipRect(
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: Opacity(
              opacity: (1.0 - melt * 0.86).clamp(0.0, 1.0),
              child: CustomPaint(
                painter: _VaultEnvelopePainter(
                  bgColor: tokens.isDark
                      ? const Color(0xEE1A2939)
                      : const Color(0xF6FBF8F1),
                  flapColor: tokens.isDark
                      ? const Color(0xF4213447)
                      : const Color(0xFAFFFDF7),
                  lineColor: tokens.isDark
                      ? tokens.hairline
                      : const Color(0xFFE6E0D4),
                  openProgress: melt,
                ),
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Transform.scale(
                          scale: 1.0 + 0.12 * melt,
                          child: SizedBox(
                            width: 68,
                            height: 68,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                if (t > 0.005)
                                  CustomPaint(
                                    size: const Size(68, 68),
                                    painter: _SealHoldRingPainter(
                                      progress: t,
                                      color: tokens.brandAccent,
                                      trackColor: tokens.hairline,
                                    ),
                                  ),
                                Container(
                                  width: 50,
                                  height: 50,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: widget.isReadyToUnseal
                                          ? [
                                              tokens.brandAccent,
                                              tokens.bubbleSky,
                                            ]
                                          : [
                                              tokens.bubbleSky
                                                  .withValues(alpha: 0.72),
                                              tokens.bubbleLavender
                                                  .withValues(alpha: 0.82),
                                            ],
                                    ),
                                  ),
                                  child: Icon(
                                    widget.isReadyToUnseal
                                        ? LucideIcons.lockOpen
                                        : LucideIcons.lock,
                                    size: 20,
                                    color: widget.isReadyToUnseal
                                        ? tokens.accentForeground
                                        : const Color(0xFF253849),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: JotlookSpacing.s16),
                        Opacity(
                          opacity: labelOpacity,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.isReadyToUnseal
                                    ? (widget.isVi
                                        ? 'Hộp thời gian đã sẵn sàng'
                                        : 'Time Capsule ready')
                                    : (widget.isVi
                                        ? 'Đang niêm phong cho tương lai'
                                        : 'Sealed for the future'),
                                textAlign: TextAlign.center,
                                style: JotlookTypography.label(
                                  tokens.textPrimary,
                                  weight: FontWeight.w600,
                                ).copyWith(fontSize: 14),
                              ),
                              const SizedBox(height: JotlookSpacing.s4),
                              Text(
                                _countdownLabel(),
                                textAlign: TextAlign.center,
                                style: JotlookTypography.numeric(
                                  tokens.textSecondary,
                                  size: 12,
                                  weight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    if (!_supportsHoldRitual) return content;

    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => _startHold(e.position),
      onPointerMove: (e) {
        if (_downPos != null && (e.position - _downPos!).distance > 18.0) {
          _cancelHold();
        }
      },
      onPointerUp: (_) => _cancelHold(),
      onPointerCancel: (_) => _cancelHold(),
      child: content,
    );
  }
}

class _VaultEnvelopePainter extends CustomPainter {
  const _VaultEnvelopePainter({
    required this.bgColor,
    required this.flapColor,
    required this.lineColor,
    required this.openProgress,
  });

  final Color bgColor;
  final Color flapColor;
  final Color lineColor;
  final double openProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = bgColor);

    final cx = w * 0.5;
    final cy = h * 0.48;
    final stroke = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;

    canvas.drawLine(Offset(0, h), Offset(cx, cy), stroke);
    canvas.drawLine(Offset(w, h), Offset(cx, cy), stroke);

    final tipY = cy - openProgress * (h * 0.24);
    final flap = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(cx, tipY)
      ..close();
    canvas.drawPath(flap, Paint()..color = flapColor);
    canvas.drawPath(flap, stroke);
  }

  @override
  bool shouldRepaint(covariant _VaultEnvelopePainter oldDelegate) =>
      oldDelegate.bgColor != bgColor ||
      oldDelegate.flapColor != flapColor ||
      (oldDelegate.openProgress - openProgress).abs() > 0.006;
}

class _SealHoldRingPainter extends CustomPainter {
  const _SealHoldRingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  final double progress;
  final Color color;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final r = size.width / 2.0 - 2.0;
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r),
      -math.pi / 2.0,
      2.0 * math.pi * progress.clamp(0.0, 1.0),
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SealHoldRingPainter oldDelegate) =>
      (oldDelegate.progress - progress).abs() > 0.005;
}

/// Precision 35mm Cinema Reel Bar synced with Swiss Obsidian & Brand Red tokens.
class ArchivalFilmStripBar extends StatelessWidget {
  const ArchivalFilmStripBar({
    super.key,
    required this.title,
    required this.subtitle,
    required this.previewThumbs,
    required this.onPlay,
  });

  final String title;
  final String subtitle;
  final List<String> previewThumbs;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    return Semantics(
      button: true,
      label: title,
      child: JotlookTapScale(
        scaleDown: 0.985,
        onTap: () {
          TactileSfxService.instance.playReelStop();
          onPlay();
        },
        child: Container(
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: JotlookRadius.brLg,
            border: Border.all(color: tokens.hairline, width: 0.9),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: JotlookSpacing.s12,
              vertical: JotlookSpacing.s12,
            ),
            child: Row(
              children: [
                SizedBox(
                  width: previewThumbs.length > 1 ? 56 : 40,
                  height: 40,
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      for (var i = math.min(previewThumbs.length, 3) - 1;
                          i >= 0;
                          i--)
                        Positioned(
                          left: i * 8.0,
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              borderRadius: JotlookRadius.brSm,
                              border: Border.all(
                                color: tokens.surface,
                                width: 1.8,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: RelativeImage(
                                relativePath: previewThumbs[i],
                                cacheWidth: 110,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: JotlookSpacing.s12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: JotlookTypography.label(
                          tokens.textPrimary,
                          weight: FontWeight.w600,
                        ).copyWith(fontSize: 14),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: JotlookTypography.numeric(
                          tokens.textSecondary,
                          size: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: JotlookSpacing.s12),
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: tokens.brandAccentAccessible,
                  ),
                  child: const Icon(
                    LucideIcons.play,
                    size: 15,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
