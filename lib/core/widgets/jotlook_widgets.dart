import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../design_system/jotlook_tokens.dart';
import '../theme/jotlook_theme.dart';
import '../../services/audio_bite_service.dart';
import '../../services/media_storage_service.dart';
import 'tactile_artifacts.dart';

/// Pure borderless glyph icon button placed directly on canvas (zero circle,
/// zero border, zero decorative shadow) with accessible >= 48dp hit target.
class StrokeIconButton extends StatefulWidget {
  const StrokeIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.color,
    this.size = 23,
    this.padding = const EdgeInsets.all(10),
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final Color? color;
  final double size;
  final EdgeInsets padding;
  final String? tooltip;

  @override
  State<StrokeIconButton> createState() => _StrokeIconButtonState();
}

class _StrokeIconButtonState extends State<StrokeIconButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final dur = JotlookMotion.resolve(context, JotlookMotion.instant);
    final iconWidget = AnimatedScale(
      scale: _pressed ? 0.88 : 1.0,
      duration: dur,
      curve: kEditorialCurve,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        child: Padding(
          padding: widget.padding,
          child: Center(
            widthFactor: 1.0,
            heightFactor: 1.0,
            child: Icon(
              widget.icon,
              size: widget.size,
              color: widget.color ?? tokens.textPrimary,
            ),
          ),
        ),
      ),
    );

    final child = Semantics(
      button: true,
      enabled: widget.onTap != null,
      label: widget.tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap == null
            ? null
            : () {
                HapticFeedback.lightImpact();
                widget.onTap!();
              },
        child: iconWidget,
      ),
    );

    if (widget.tooltip != null) {
      return Tooltip(message: widget.tooltip!, child: child);
    }
    return child;
  }
}

/// Smooth tactile press-scale wrapper for cards, calendar cells, and interactive rows.
class JotlookTapScale extends StatefulWidget {
  const JotlookTapScale({
    super.key,
    required this.child,
    required this.onTap,
    this.scaleDown = 0.95,
    this.haptic = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scaleDown;
  final bool haptic;

  @override
  State<JotlookTapScale> createState() => _JotlookTapScaleState();
}

class _JotlookTapScaleState extends State<JotlookTapScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) HapticFeedback.lightImpact();
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _down ? widget.scaleDown : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: kEditorialCurve,
        child: widget.child,
      ),
    );
  }
}

/// Liquid-tactile press & quadrupole jelly wobble wrapper for organic photo
/// blobs across Calendar, Grid, and Day Timeline so the entire app shares the
/// exact same surface-tension motion language as the Camera droplets.
class JotlookLiquidTap extends StatefulWidget {
  const JotlookLiquidTap({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.scaleDown = 0.93,
    this.wobbleIntensity = 0.045,
    this.haptic = true,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scaleDown;
  final double wobbleIntensity;
  final bool haptic;

  @override
  State<JotlookLiquidTap> createState() => _JotlookLiquidTapState();
}

class _JotlookLiquidTapState extends State<JotlookLiquidTap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wobbleCtrl;
  bool _down = false;

  @override
  void initState() {
    super.initState();
    _wobbleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 440),
    );
  }

  @override
  void dispose() {
    _wobbleCtrl.dispose();
    super.dispose();
  }

  void _triggerWobble() {
    _wobbleCtrl.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) {
        setState(() => _down = false);
        _triggerWobble();
      },
      onTapCancel: () {
        setState(() => _down = false);
        _triggerWobble();
      },
      onLongPress: widget.onLongPress == null
          ? () {
              if (widget.haptic) HapticFeedback.selectionClick();
              setState(() => _down = false);
              _triggerWobble();
            }
          : () {
              if (widget.haptic) HapticFeedback.mediumImpact();
              setState(() => _down = false);
              _triggerWobble();
              widget.onLongPress!();
            },
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) HapticFeedback.lightImpact();
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _down ? widget.scaleDown : 1.0,
        duration: const Duration(milliseconds: 115),
        curve: kEditorialCurve,
        child: AnimatedBuilder(
          animation: _wobbleCtrl,
          child: widget.child,
          builder: (_, child) {
            final t = _wobbleCtrl.value;
            if (t <= 0.0 || t >= 1.0) return child!;
            final decay = math.exp(-5.0 * t) * (1.0 - t);
            final wave =
                widget.wobbleIntensity * decay * math.sin(t * math.pi * 2.8);
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.diagonal3Values(
                1.0 + wave,
                1.0 - wave * 0.88,
                1.0,
              ),
              child: child,
            );
          },
        ),
      ),
    );
  }
}

/// Mathematically centered symmetrical editorial top bar (OCD-aligned).
/// Matches CameraHomeScreen's exact 56dp height, 14dp horizontal padding,
/// and strict 48x48 corner icon slots so transitions have ZERO pixel jump!
class JotlookTopBar extends StatelessWidget {
  const JotlookTopBar({
    super.key,
    this.left,
    required this.center,
    this.right,
  });

  final Widget? left;
  final Widget center;
  final Widget? right;

  static const double height = 56.0;
  static const double horizontalPadding = 14.0;
  static const double iconSlotSize = 48.0;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (left != null)
              Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: iconSlotSize,
                    minHeight: iconSlotSize,
                  ),
                  child: left,
                ),
              ),
            Center(child: center),
            if (right != null)
              Align(
                alignment: Alignment.centerRight,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: iconSlotSize,
                    minHeight: iconSlotSize,
                  ),
                  child: right,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Uniform geometric drag handle for every frosted modal bottom sheet.
class JotlookSheetHandle extends StatelessWidget {
  const JotlookSheetHandle({super.key, this.bottomMargin = 16});

  final double bottomMargin;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Center(
      child: Container(
        width: 36,
        height: 3.5,
        margin: EdgeInsets.only(bottom: bottomMargin),
        decoration: BoxDecoration(
          color: tokens.isDark
              ? Colors.white.withValues(alpha: 0.22)
              : tokens.hairline,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

/// Optical Frosted Glass capsule matching the Floating Bottom Dock & Composer.
class JotlookFrostedPill extends StatelessWidget {
  const JotlookFrostedPill({
    super.key,
    required this.child,
    this.borderRadius = 20.0,
    this.padding = const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
    this.blurSigma = 18.0,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry padding;
  final double blurSigma;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final radius = BorderRadius.circular(borderRadius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: tokens.isDark ? 0.24 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: tokens.isDark
                  ? tokens.surface.withValues(alpha: 0.84)
                  : tokens.surface.withValues(alpha: 0.92),
              borderRadius: radius,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Mathematically aligned sliding liquid segmented selector with mercury
/// stretch thumb motion (replaces stiff color-fade segmented controls).
class JotlookSlidingSegment<T> extends StatefulWidget {
  const JotlookSlidingSegment({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.height = 40.0,
    this.borderRadius = 12.0,
  });

  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;
  final double height;
  final double borderRadius;

  @override
  State<JotlookSlidingSegment<T>> createState() =>
      _JotlookSlidingSegmentState<T>();
}

class _JotlookSlidingSegmentState<T> extends State<JotlookSlidingSegment<T>>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  double _fromIdx = 0.0;
  double _toIdx = 0.0;

  int get _selectedIndex {
    final idx = widget.options.indexWhere((e) => e.$1 == widget.value);
    return idx < 0 ? 0 : idx;
  }

  @override
  void initState() {
    super.initState();
    final initial = _selectedIndex.toDouble();
    _fromIdx = initial;
    _toIdx = initial;
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    )..value = 1.0;
  }

  @override
  void didUpdateWidget(covariant JotlookSlidingSegment<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextIdx = _selectedIndex.toDouble();
    if (nextIdx != _toIdx) {
      _fromIdx = ui.lerpDouble(
        _fromIdx,
        _toIdx,
        kEditorialCurve.transform(_ctrl.value),
      )!;
      _toIdx = nextIdx;
      _ctrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    const pad = 3.5;
    final innerRadius = (widget.borderRadius - 3.0).clamp(6.0, 20.0);

    return Container(
      height: widget.height,
      padding: const EdgeInsets.all(pad),
      decoration: BoxDecoration(
        color: tokens.slotEmpty,
        borderRadius: BorderRadius.circular(widget.borderRadius),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final count = widget.options.length;
          if (count == 0) return const SizedBox.shrink();
          final itemW = constraints.maxWidth / count;

          return Stack(
            children: [
              AnimatedBuilder(
                animation: _ctrl,
                builder: (_, _) {
                  final t = _ctrl.value;
                  final leadT = kEditorialCurve.transform(t);
                  final trailT = Curves.easeInOutCubic.transform(
                    ((t - 0.10) / 0.90).clamp(0.0, 1.0),
                  );
                  final movingRight = _toIdx >= _fromIdx;
                  final leftIdx = ui.lerpDouble(
                    _fromIdx,
                    _toIdx,
                    movingRight ? trailT : leadT,
                  )!;
                  final rightIdx = ui.lerpDouble(
                    _fromIdx + 1.0,
                    _toIdx + 1.0,
                    movingRight ? leadT : trailT,
                  )!;
                  final leftPx = leftIdx * itemW;
                  final widthPx = ((rightIdx - leftIdx) * itemW)
                      .clamp(itemW, constraints.maxWidth);
                  final stretch = ((widthPx / itemW) - 1.0).clamp(0.0, 1.0);
                  final vInset = (stretch * 1.4).clamp(0.0, 1.6);

                  return Positioned(
                    left: leftPx,
                    top: vInset,
                    bottom: vInset,
                    width: widthPx,
                    child: Container(
                      decoration: BoxDecoration(
                        color: tokens.isDark
                            ? tokens.surfaceElevated
                            : tokens.surface,
                        borderRadius: BorderRadius.circular(innerRadius),
                        boxShadow: tokens.isDark
                            ? null
                            : [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.05),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                      ),
                    ),
                  );
                },
              ),
              Row(
                children: [
                  for (final (opt, label) in widget.options)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (opt == widget.value) return;
                          HapticFeedback.selectionClick();
                          widget.onChanged(opt);
                        },
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 180),
                              curve: kEditorialCurve,
                              style: TextStyle(
                                color: opt == widget.value
                                    ? tokens.textPrimary
                                    : tokens.textMuted,
                                fontSize: 12.5,
                                fontWeight: opt == widget.value
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                              ),
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                softWrap: false,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Ultra-thin 1.5dp monochrome shimmer progress hairline (zero layout shift).
class JotlookHairlineProgress extends StatefulWidget {
  const JotlookHairlineProgress({super.key, required this.active});

  final bool active;

  @override
  State<JotlookHairlineProgress> createState() =>
      _JotlookHairlineProgressState();
}

class _JotlookHairlineProgressState extends State<JotlookHairlineProgress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    if (widget.active) _ctrl.repeat();
  }

  @override
  void didUpdateWidget(covariant JotlookHairlineProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!widget.active && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return SizedBox(
      height: 1.5,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: tokens.hairline.withValues(alpha: 0.65)),
          if (widget.active)
            AnimatedBuilder(
              animation: _ctrl,
              builder: (_, _) {
                final x = _ctrl.value * 2.4 - 0.7;
                return FractionallySizedBox(
                  alignment: Alignment(x.clamp(-1.0, 1.0) * 1.4, 0),
                  widthFactor: 0.36,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          tokens.brandAccent.withValues(alpha: 0.0),
                          tokens.brandAccent,
                          tokens.brandAccent.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

/// Refined minimalist monochrome pill switch (replaces chunky default Material switch).
class JotlookSwitch extends StatelessWidget {
  const JotlookSwitch({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final enabled = onChanged != null;
    final dur = JotlookMotion.resolve(context, JotlookMotion.micro);

    return Semantics(
      toggled: value,
      enabled: enabled,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 44),
        child: Center(
          widthFactor: 1.0,
          heightFactor: 1.0,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: enabled
                ? () {
                    HapticFeedback.selectionClick();
                    onChanged!(!value);
                  }
                : null,
            child: Opacity(
              opacity: enabled ? 1.0 : 0.4,
              child: AnimatedContainer(
                duration: dur,
                curve: kEditorialCurve,
                width: 46,
                height: 26,
                padding: const EdgeInsets.all(3.0),
                decoration: BoxDecoration(
                  borderRadius: JotlookRadius.brFull,
                  color: value ? tokens.brandAccent : tokens.surfaceSecondary,
                ),
                child: AnimatedAlign(
                  duration: dur,
                  curve: kEditorialCurve,
                  alignment:
                      value ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: value
                          ? tokens.accentForeground
                          : (tokens.isDark
                              ? tokens.textSecondary
                              : Colors.white),
                      boxShadow: tokens.isDark
                          ? null
                          : [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.10),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Soft horizontal alpha dissolve mask so scrollable strips & dials melt into
/// the obsidian canvas instead of clipping harshly at screen edges.
class JotlookEdgeFade extends StatelessWidget {
  const JotlookEdgeFade({
    super.key,
    required this.child,
    this.leftFade = 0.0,
    this.rightFade = 0.08,
  });

  final Widget child;
  final double leftFade;
  final double rightFade;

  @override
  Widget build(BuildContext context) {
    final l = leftFade.clamp(0.0, 0.35);
    final r = rightFade.clamp(0.0, 0.35);
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          if (l > 0) Colors.transparent,
          Colors.white,
          Colors.white,
          if (r > 0) Colors.transparent,
        ],
        stops: [
          if (l > 0) 0.0,
          l,
          1.0 - r,
          if (r > 0) 1.0,
        ],
      ).createShader(bounds),
      child: child,
    );
  }
}

/// Displays an image stored at a relative path inside the app documents directory.
/// Resolves synchronously via cached docs path, uses medium filter quality for
/// razor-sharp downscaling on high-DPI OLED displays, and gently fades in only
/// on initial cold disk decodes (zero flicker when already cached).
class RelativeImage extends StatelessWidget {
  const RelativeImage({
    super.key,
    required this.relativePath,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.borderRadius,
    this.cacheWidth,
    this.fadeIn = true,
  });

  final String relativePath;
  final BoxFit fit;
  final AlignmentGeometry alignment;
  final BorderRadius? borderRadius;
  final int? cacheWidth;
  final bool fadeIn;

  Widget _buildImage(File file, JotlookThemeTokens tokens) {
    return Image.file(
      file,
      fit: fit,
      alignment: alignment,
      cacheWidth: cacheWidth,
      filterQuality: FilterQuality.medium,
      isAntiAlias: true,
      gaplessPlayback: true,
      frameBuilder: !fadeIn
          ? null
          : (context, child, frame, wasSynchronouslyLoaded) {
              if (wasSynchronouslyLoaded) return child;
              return AnimatedOpacity(
                opacity: frame == null ? 0.0 : 1.0,
                duration: const Duration(milliseconds: 160),
                curve: kEditorialCurve,
                child: child,
              );
            },
      errorBuilder: (_, _, _) => Container(color: tokens.slotEmpty),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final syncFile = MediaStorageService.instance.resolveFileSync(relativePath);

    Widget wrap(Widget child) {
      if (borderRadius != null) {
        return ClipRRect(borderRadius: borderRadius!, child: child);
      }
      return child;
    }

    if (syncFile != null) {
      return wrap(_buildImage(syncFile, tokens));
    }

    return FutureBuilder<File>(
      future: MediaStorageService.instance.resolveFile(relativePath),
      builder: (context, snapshot) {
        final file = snapshot.data;
        if (file != null && file.existsSync()) {
          return wrap(_buildImage(file, tokens));
        }
        return wrap(Container(color: tokens.slotEmpty));
      },
    );
  }
}

/// Minimalist frosted audio wave pill to replay a moment's 4–5s ambient sound
/// bite with gently breathing sound bars while playing.
class JotlookAudioWavePill extends StatefulWidget {
  const JotlookAudioWavePill({
    super.key,
    required this.momentId,
    required this.relativeAudioPath,
    required this.isVi,
    this.compact = false,
    this.onDarkBackdrop = false,
  });

  final String momentId;
  final String relativeAudioPath;
  final bool isVi;
  final bool compact;
  final bool onDarkBackdrop;

  @override
  State<JotlookAudioWavePill> createState() => _JotlookAudioWavePillState();
}

class _JotlookAudioWavePillState extends State<JotlookAudioWavePill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _waveCtrl;

  @override
  void initState() {
    super.initState();
    _waveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 780),
    );
    AudioBiteService.instance.playingMomentId.addListener(_syncAnim);
    _syncAnim();
  }

  void _syncAnim() {
    final active =
        AudioBiteService.instance.playingMomentId.value == widget.momentId;
    if (active && !_waveCtrl.isAnimating) {
      _waveCtrl.repeat(reverse: true);
    } else if (!active && _waveCtrl.isAnimating) {
      _waveCtrl.stop();
      _waveCtrl.value = 0.0;
    }
  }

  @override
  void dispose() {
    AudioBiteService.instance.playingMomentId.removeListener(_syncAnim);
    _waveCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ValueListenableBuilder<String?>(
      valueListenable: AudioBiteService.instance.playingMomentId,
      builder: (_, activeId, _) {
        final playing = activeId == widget.momentId;
        final fg = widget.onDarkBackdrop
            ? Colors.white
            : (playing ? tokens.brandAccent : tokens.textSecondary);
        final bg = widget.onDarkBackdrop
            ? Colors.white.withValues(alpha: playing ? 0.28 : 0.14)
            : (playing ? tokens.selectedSurface : tokens.surfaceSecondary);

        return JotlookTapScale(
          scaleDown: 0.93,
          onTap: () {
            AudioBiteService.instance.togglePlayback(
              momentId: widget.momentId,
              relativeAudioPath: widget.relativeAudioPath,
            );
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: kEditorialCurve,
            padding: EdgeInsets.symmetric(
              horizontal: widget.compact ? 9 : 11,
              vertical: widget.compact ? 5 : 6,
            ),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: _waveCtrl,
                  builder: (_, _) {
                    final t = _waveCtrl.value;
                    final h1 = playing
                        ? 5.0 + 6.5 * math.sin(t * math.pi).abs()
                        : 5.0;
                    final h2 = playing
                        ? 5.0 + 7.5 * math.cos(t * math.pi).abs()
                        : 9.5;
                    final h3 = playing
                        ? 5.0 + 6.0 * math.sin((t + 0.35) * math.pi).abs()
                        : 6.5;
                    return SizedBox(
                      height: 12,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          for (final h in [h1, h2, h3])
                            Container(
                              width: 2.0,
                              height: h,
                              margin: const EdgeInsets.symmetric(horizontal: 1),
                              decoration: BoxDecoration(
                                color: fg,
                                borderRadius: BorderRadius.circular(1.5),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
                if (!widget.compact) ...[
                  const SizedBox(width: 6),
                  Text(
                    playing
                        ? (widget.isVi ? 'Đang phát' : 'Playing')
                        : (widget.isVi ? 'Âm thanh' : 'Sound'),
                    style: TextStyle(
                      color: fg,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Physical archival wax-seal envelope veil sealing a Time-Locked memory until
/// its future unlock date. Delegates to [WaxSealEnvelopeOverlay].
class JotlookSealedOverlay extends StatelessWidget {
  const JotlookSealedOverlay({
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
  Widget build(BuildContext context) {
    return WaxSealEnvelopeOverlay(
      unlockDate: unlockDate,
      isVi: isVi,
      isReadyToUnseal: isReadyToUnseal,
      compact: compact,
      onUnsealCompleted: onUnsealCompleted,
    );
  }
}
