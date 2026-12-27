import 'dart:math' as math;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/jotlook_tokens.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../data/models/journey.dart';

/// Calm, fixed concentric Camera Shutter Row (V4.0 Section C & Directive 05).
///
/// Replaces the overloaded multi-gesture horizontal Tag Ring carousel with a
/// clean, predictable 3-slot camera control bar:
/// - Left: Import from Gallery button (or latest thumbnail slot)
/// - Center: Fixed 78×78 precision shutter (tap to shoot/LIVE; hold for 5s
///   ambient sound photo on supported platforms, plus accessible tap mic toggle)
/// - Right: Switch Camera lens button (and accessible sound-capture toggle when
///   not in LIVE mode)
class TikTokTagShutterBar extends StatefulWidget {
  const TikTokTagShutterBar({
    super.key,
    this.journeys = const [],
    this.selectedIndex = 0,
    required this.isVi,
    this.suggestedJourneyId,
    this.capturePulseSeq = 0,
    this.isLiveMode = false,
    this.liveClipProgress = 0.0,
    this.soundRecordProgress = 0.0,
    this.soundAmplitude = 0.0,
    this.canSwitchCamera = true,
    this.supportsSoundCapture = false,
    this.isRecordingSound = false,
    this.flipSpinTurns = 0.0,
    this.leftSlot,
    this.onSelectedIndexChanged,
    required this.onCapture,
    this.onManageTags,
    this.onOneHandZoomDelta,
    this.onSoundCaptureStart,
    this.onSoundCaptureEnd,
    this.onToggleSoundCapture,
    this.onSwitchCamera,
    this.onImportPhoto,
  });

  final List<Journey> journeys;
  final int selectedIndex;
  final bool isVi;
  final String? suggestedJourneyId;
  final int capturePulseSeq;
  final bool isLiveMode;
  final double liveClipProgress;
  final double soundRecordProgress;
  final double soundAmplitude;
  final bool canSwitchCamera;
  final bool supportsSoundCapture;
  final bool isRecordingSound;
  final double flipSpinTurns;
  final Widget? leftSlot;
  final ValueChanged<int>? onSelectedIndexChanged;
  final VoidCallback onCapture;
  final VoidCallback? onManageTags;
  final ValueChanged<double>? onOneHandZoomDelta;
  final VoidCallback? onSoundCaptureStart;
  final VoidCallback? onSoundCaptureEnd;
  final VoidCallback? onToggleSoundCapture;
  final VoidCallback? onSwitchCamera;
  final VoidCallback? onImportPhoto;

  @override
  State<TikTokTagShutterBar> createState() => _TikTokTagShutterBarState();
}

class _TikTokTagShutterBarState extends State<TikTokTagShutterBar>
    with SingleTickerProviderStateMixin {
  static const double _kBarHeight = 84.0;
  static const double _kRingSize = 76.0;
  static const double _kCoreSize = 62.0;

  late final AnimationController _capturePulseController;
  bool _shutterPressed = false;

  @override
  void initState() {
    super.initState();
    _capturePulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
  }

  @override
  void didUpdateWidget(covariant TikTokTagShutterBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.capturePulseSeq != oldWidget.capturePulseSeq) {
      _capturePulseController.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _capturePulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isRecordingLive = widget.liveClipProgress > 0.004;
    final isRecordingSound =
        widget.isRecordingSound || widget.soundRecordProgress > 0.005;

    return SizedBox(
      height: _kBarHeight,
      width: double.infinity,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: JotlookSpacing.s16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Left: Latest photo thumbnail or quick gallery import (>= 48dp target)
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: widget.leftSlot ??
                    StrokeIconButton(
                      icon: LucideIcons.imagePlus,
                      color: tokens.textPrimary,
                      size: 22,
                      tooltip: widget.isVi
                          ? 'Chọn ảnh từ máy'
                          : 'Import from library',
                      onTap: widget.onImportPhoto ?? () {},
                    ),
              ),
            ),

            // Center: Fixed concentric precision shutter button (zero horizontal swipe!)
            Semantics(
              button: true,
              label: isRecordingLive
                  ? (widget.isVi ? 'Dừng quay LIVE' : 'Stop LIVE recording')
                  : (widget.isLiveMode
                      ? (widget.isVi ? 'Quay clip LIVE 3 giây' : 'Record 3s LIVE')
                      : (widget.isVi ? 'Chụp ảnh' : 'Take photo')),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (_) => setState(() => _shutterPressed = true),
                onTapUp: (_) => setState(() => _shutterPressed = false),
                onTapCancel: () => setState(() => _shutterPressed = false),
                onLongPressStart:
                    (!widget.isLiveMode && widget.supportsSoundCapture)
                        ? (_) {
                            setState(() => _shutterPressed = true);
                            widget.onSoundCaptureStart?.call();
                          }
                        : null,
                onLongPressEnd:
                    (!widget.isLiveMode && widget.supportsSoundCapture)
                        ? (_) {
                            setState(() => _shutterPressed = false);
                            widget.onSoundCaptureEnd?.call();
                          }
                        : null,
                onLongPressCancel:
                    (!widget.isLiveMode && widget.supportsSoundCapture)
                        ? () {
                            setState(() => _shutterPressed = false);
                            widget.onSoundCaptureEnd?.call();
                          }
                        : null,
                onTap: () {
                  if (isRecordingSound && widget.onToggleSoundCapture != null) {
                    widget.onToggleSoundCapture!();
                  } else {
                    widget.onCapture();
                  }
                },
                child: SizedBox(
                  width: _kBarHeight,
                  height: _kBarHeight,
                  child: AnimatedBuilder(
                    animation: _capturePulseController,
                    builder: (_, _) {
                      final pt = _capturePulseController.value;
                      final pulseScale = (pt <= 0.0 || pt >= 1.0)
                          ? 1.0
                          : 1.0 -
                              0.06 *
                                  math.exp(-4.6 * pt) *
                                  math.sin(pt * math.pi * 2.1);
                      final pressScale = _shutterPressed ? 0.92 : 1.0;

                      return Stack(
                        alignment: Alignment.center,
                        children: [
                          if (isRecordingLive)
                            CustomPaint(
                              size: const Size(_kBarHeight, _kBarHeight),
                              painter: _RingProgressPainter(
                                progress: widget.liveClipProgress,
                                amplitude: 0.25,
                                ringDiameter: _kRingSize,
                                color: tokens.brandAccent,
                              ),
                            )
                          else if (isRecordingSound)
                            CustomPaint(
                              size: const Size(_kBarHeight, _kBarHeight),
                              painter: _RingProgressPainter(
                                progress: widget.soundRecordProgress,
                                amplitude: widget.soundAmplitude,
                                ringDiameter: _kRingSize,
                                color: tokens.brandAccent,
                              ),
                            ),
                          AnimatedScale(
                            scale: pressScale,
                            duration: const Duration(milliseconds: 95),
                            curve: kEditorialCurve,
                            child: Transform.scale(
                              scale: pulseScale,
                              child: Container(
                                width: _kRingSize,
                                height: _kRingSize,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: (isRecordingLive || isRecordingSound)
                                        ? tokens.brandAccent
                                            .withValues(alpha: 0.45)
                                        : tokens.textPrimary
                                            .withValues(alpha: 0.88),
                                    width: 2.4,
                                  ),
                                ),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 140),
                                  curve: kEditorialCurve,
                                  width: _kCoreSize,
                                  height: _kCoreSize,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: tokens.textPrimary,
                                  ),
                                  child: widget.isLiveMode
                                      ? AnimatedContainer(
                                          duration: const Duration(
                                            milliseconds: 160,
                                          ),
                                          width: isRecordingLive ? 20.0 : 14.0,
                                          height: isRecordingLive ? 20.0 : 14.0,
                                          decoration: BoxDecoration(
                                            color: tokens.brandAccent,
                                            borderRadius: BorderRadius.circular(
                                              isRecordingLive ? 5.0 : 12.0,
                                            ),
                                          ),
                                        )
                                      : (isRecordingSound
                                          ? Container(
                                              width: 18,
                                              height: 18,
                                              decoration: BoxDecoration(
                                                color: tokens.brandAccent,
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                              ),
                                            )
                                          : null),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),

            // Right: Accessible tap-to-record-sound alternative + Switch Lens
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!widget.isLiveMode &&
                      widget.supportsSoundCapture &&
                      widget.onToggleSoundCapture != null)
                    StrokeIconButton(
                      icon: isRecordingSound
                          ? LucideIcons.square
                          : LucideIcons.mic,
                      color: isRecordingSound
                          ? tokens.brandAccent
                          : tokens.textSecondary,
                      size: 19,
                      tooltip: isRecordingSound
                          ? (widget.isVi
                              ? 'Dừng ghi âm & chụp'
                              : 'Stop sound & capture')
                          : (widget.isVi
                              ? 'Chụp kèm âm thanh'
                              : 'Capture with sound'),
                      onTap: widget.onToggleSoundCapture!,
                    ),
                  if (widget.canSwitchCamera && widget.onSwitchCamera != null)
                    AnimatedRotation(
                      turns: widget.flipSpinTurns,
                      duration: const Duration(milliseconds: 340),
                      curve: kEditorialCurve,
                      child: StrokeIconButton(
                        icon: LucideIcons.refreshCw,
                        color: tokens.textPrimary,
                        size: 21,
                        tooltip: widget.isVi ? 'Đổi camera' : 'Switch camera',
                        onTap: widget.onSwitchCamera!,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RingProgressPainter extends CustomPainter {
  const _RingProgressPainter({
    required this.progress,
    required this.amplitude,
    required this.ringDiameter,
    required this.color,
  });

  final double progress;
  final double amplitude;
  final double ringDiameter;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final r = ringDiameter / 2.0;
    final p = progress.clamp(0.0, 1.0);
    if (p <= 0.002) return;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: r),
      -math.pi / 2.0,
      math.pi * 2.0 * p,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0 + 1.2 * amplitude.clamp(0.0, 1.0)
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _RingProgressPainter oldDelegate) =>
      (oldDelegate.progress - progress).abs() > 0.004 ||
      (oldDelegate.amplitude - amplitude).abs() > 0.04;
}
