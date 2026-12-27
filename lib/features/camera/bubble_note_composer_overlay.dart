import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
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
import '../../data/models/journey.dart';
import '../../services/audio_bite_service.dart';
import 'organic_photo_bubbles.dart';

/// V5.0 Minimal Quick Note Composer:
/// Morphs a tapped floating memory bubble into an airy Soft Sky / Moonlight
/// overlay with:
/// - Expanded iridescent organic bubble preview (tap to zoom full-bleed)
/// - Borderless, card-free "Viết vài điều..." caption input
/// - Single minimal bottom row: Mic glyph | More glyph | Done (`Xong`)
class BubbleNoteComposerOverlay extends StatefulWidget {
  const BubbleNoteComposerOverlay({
    super.key,
    required this.bubble,
    required this.originSlot,
    required this.initialText,
    this.locationLabel,
    this.initialAudioPath,
    this.initialUnlockAt,
    this.personaProfile = const PersonaProfile(),
    required this.journey,
    required this.journeys,
    required this.l10n,
    required this.onJourneyChanged,
    required this.onRotateQuarterTurn,
    this.onAudioChanged,
    this.onUnlockAtChanged,
    required this.onCancelledReturn,
    required this.onSavedWithText,
    required this.onDeleted,
  });

  final CapturedPhotoBubble bubble;
  final BubbleArcSlot originSlot;
  final String initialText;
  final String? locationLabel;
  final String? initialAudioPath;
  final int? initialUnlockAt;
  final PersonaProfile personaProfile;
  final Journey? journey;
  final List<Journey> journeys;
  final AppL10n l10n;

  final ValueChanged<String?> onJourneyChanged;
  final VoidCallback onRotateQuarterTurn;
  final ValueChanged<String?>? onAudioChanged;
  final ValueChanged<int?>? onUnlockAtChanged;
  final VoidCallback onCancelledReturn;
  final void Function(String caption, Offset heroCenter, double heroSize)
      onSavedWithText;
  final void Function(Offset heroCenter, double heroSize) onDeleted;

  @override
  State<BubbleNoteComposerOverlay> createState() =>
      _BubbleNoteComposerOverlayState();
}

class _BubbleNoteComposerOverlayState extends State<BubbleNoteComposerOverlay>
    with TickerProviderStateMixin {
  late final AnimationController _morphController;
  late final Animation<double> _morphAnim;
  late final AnimationController _saveBloomController;
  late final AnimationController _zoomController;
  late final Animation<double> _zoomAnim;
  late final TextEditingController _textController;
  late final FocusNode _focusNode;

  bool _closing = false;
  bool _savingPulse = false;
  bool _isHeroZoomed = false;

  String? _audioPath;
  bool _recordingAudio = false;
  int _recordSeconds = 0;
  Timer? _recordTicker;
  int? _unlockAt;

  static const double _kHeroSize = 188.0;

  @override
  void initState() {
    super.initState();
    _audioPath = widget.initialAudioPath;
    _unlockAt = widget.initialUnlockAt;
    _textController = TextEditingController(text: widget.initialText);
    _focusNode = FocusNode();

    _morphController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
      reverseDuration: const Duration(milliseconds: 280),
    );
    _morphAnim = CurvedAnimation(
      parent: _morphController,
      curve: kEditorialCurve,
      reverseCurve: Curves.easeInCubic,
    );

    _saveBloomController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );

    _zoomController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      reverseDuration: const Duration(milliseconds: 240),
    );
    _zoomAnim = CurvedAnimation(
      parent: _zoomController,
      curve: kEditorialCurve,
      reverseCurve: Curves.easeInOutCubic,
    );

    _morphController.forward();
    Future.delayed(const Duration(milliseconds: 140), () {
      if (mounted && !_closing && !_isHeroZoomed) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _recordTicker?.cancel();
    if (_recordingAudio) {
      unawaited(AudioBiteService.instance.stopRecording());
    }
    unawaited(AudioBiteService.instance.stopPlayback());
    _morphController.dispose();
    _saveBloomController.dispose();
    _zoomController.dispose();
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _toggleAudioRecord() async {
    if (_closing || _savingPulse) return;
    if (_recordingAudio) {
      await _finishAudioRecord();
      return;
    }
    if (_audioPath != null && _audioPath!.isNotEmpty) {
      HapticFeedback.selectionClick();
      await AudioBiteService.instance.togglePlayback(
        momentId: widget.bubble.momentId,
        relativeAudioPath: _audioPath!,
      );
      return;
    }
    HapticFeedback.mediumImpact();
    final started =
        await AudioBiteService.instance.startRecording(widget.bubble.momentId);
    if (started == null || !mounted) return;
    setState(() {
      _recordingAudio = true;
      _recordSeconds = 1;
    });
    _recordTicker?.cancel();
    _recordTicker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || !_recordingAudio) {
        t.cancel();
        return;
      }
      if (_recordSeconds >= 5) {
        t.cancel();
        unawaited(_finishAudioRecord());
      } else {
        setState(() => _recordSeconds++);
      }
    });
  }

  Future<void> _finishAudioRecord() async {
    _recordTicker?.cancel();
    final saved = await AudioBiteService.instance.stopRecording();
    if (!mounted) return;
    HapticFeedback.lightImpact();
    setState(() {
      _recordingAudio = false;
      _recordSeconds = 0;
      if (saved != null) _audioPath = saved;
    });
    if (saved != null) {
      widget.onAudioChanged?.call(saved);
    }
  }

  Future<void> _pickUnlockDate() async {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final initial = _unlockAt != null
        ? DateTime.fromMillisecondsSinceEpoch(_unlockAt!, isUtc: true).toLocal()
        : DateTime(now.year, now.month + 3, now.day);
    final safeInitial = initial.isBefore(tomorrow) ? tomorrow : initial;
    final picked = await showDatePicker(
      context: context,
      initialDate: safeInitial,
      firstDate: tomorrow,
      lastDate: DateTime(now.year + 25, 12, 31),
      builder: (dCtx, child) => Theme(
        data: jotlookPickerTheme(dCtx),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    final nextUnlock = DateTime(picked.year, picked.month, picked.day, 9, 0)
        .toUtc()
        .millisecondsSinceEpoch;
    HapticFeedback.selectionClick();
    setState(() => _unlockAt = nextUnlock);
    widget.onUnlockAtChanged?.call(nextUnlock);
  }

  Future<void> _openMoreSheet(Size layoutSize, double keyboardBottom) async {
    if (_closing || _savingPulse) return;
    HapticFeedback.selectionClick();
    _focusNode.unfocus();
    final tokens = context.tokens;
    final isVi = widget.l10n.isVi;
    final j = widget.journey;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: tokens.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const JotlookSheetHandle(bottomMargin: 12),
                if (widget.journeys.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      isVi ? 'Nhãn' : 'Label',
                      style: JotlookTypography.label(tokens.textSecondary),
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildMoreTagOption(
                        tokens: tokens,
                        selected: j == null,
                        label: isVi ? 'Không nhãn' : 'None',
                        onTap: () {
                          widget.onJourneyChanged(null);
                          Navigator.of(sheetCtx).pop();
                        },
                      ),
                      for (final item in widget.journeys)
                        _buildMoreTagOption(
                          tokens: tokens,
                          selected: j?.id == item.id,
                          iconName: item.iconName,
                          label: item.name,
                          onTap: () {
                            widget.onJourneyChanged(item.id);
                            Navigator.of(sheetCtx).pop();
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Divider(height: 1, thickness: 0.6, color: tokens.hairline),
                ],
                _buildSheetActionRow(
                  tokens: tokens,
                  icon: LucideIcons.rotateCw,
                  label: isVi ? 'Xoay ảnh 90°' : 'Rotate 90°',
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    widget.onRotateQuarterTurn();
                  },
                ),
                _buildSheetActionRow(
                  tokens: tokens,
                  icon: LucideIcons.lock,
                  label: _unlockAt != null
                      ? (isVi ? 'Gỡ khóa Hộp thời gian' : 'Remove Time Capsule')
                      : (isVi ? 'Niêm phong Hộp thời gian' : 'Seal as Time Capsule'),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    if (_unlockAt != null) {
                      setState(() => _unlockAt = null);
                      widget.onUnlockAtChanged?.call(null);
                    } else {
                      unawaited(_pickUnlockDate());
                    }
                  },
                ),
                if (_audioPath != null && _audioPath!.isNotEmpty)
                  _buildSheetActionRow(
                    tokens: tokens,
                    icon: LucideIcons.volumeX,
                    label: isVi ? 'Gỡ âm thanh đã ghi' : 'Remove audio note',
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      unawaited(AudioBiteService.instance.stopPlayback());
                      setState(() => _audioPath = null);
                      widget.onAudioChanged?.call(null);
                    },
                  ),
                Divider(height: 1, thickness: 0.6, color: tokens.hairline),
                _buildSheetActionRow(
                  tokens: tokens,
                  icon: LucideIcons.trash2,
                  label: isVi ? 'Xóa khoảnh khắc' : 'Delete memory',
                  destructive: true,
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _handleDelete(layoutSize, keyboardBottom);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMoreTagOption({
    required JotlookThemeTokens tokens,
    required bool selected,
    required String label,
    required VoidCallback onTap,
    String? iconName,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? tokens.selectedSurface : tokens.surfaceSecondary,
          borderRadius: JotlookRadius.brFull,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (iconName != null) ...[
              TagIconGlyph(
                iconName: iconName,
                size: 13,
                color: selected ? tokens.brandAccent : tokens.textSecondary,
              ),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected ? tokens.brandAccent : tokens.textPrimary,
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSheetActionRow({
    required JotlookThemeTokens tokens,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool destructive = false,
  }) {
    final fg = destructive ? tokens.error : tokens.textPrimary;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            Icon(icon, size: 20, color: fg),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: JotlookTypography.bodyLarge(fg).copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _toggleHeroZoom() {
    if (_closing || _savingPulse) return;
    if (_isHeroZoomed) {
      _collapseHeroZoom(restoreFocus: true);
      return;
    }
    HapticFeedback.selectionClick();
    _focusNode.unfocus();
    setState(() => _isHeroZoomed = true);
    _zoomController.forward();
  }

  void _collapseHeroZoom({bool restoreFocus = false}) {
    if (!_isHeroZoomed) return;
    HapticFeedback.selectionClick();
    setState(() => _isHeroZoomed = false);
    _zoomController.reverse();
    if (restoreFocus) {
      Future.delayed(const Duration(milliseconds: 160), () {
        if (mounted && !_closing && !_isHeroZoomed) _focusNode.requestFocus();
      });
    }
  }

  Offset _heroCenter(Size layoutSize, double keyboardBottom) {
    final availableH = (layoutSize.height - keyboardBottom).clamp(240.0, 900.0);
    final y = (availableH * 0.36).clamp(124.0, 290.0);
    return Offset(layoutSize.width / 2, y);
  }

  Future<void> _handleCancelReturn() async {
    if (_closing) return;
    _closing = true;
    HapticFeedback.selectionClick();
    _focusNode.unfocus();
    await _morphController.reverse();
    if (mounted) widget.onCancelledReturn();
  }

  bool get _hasSensoryAttachment =>
      _unlockAt != null || (_audioPath != null && _audioPath!.isNotEmpty);

  Future<void> _handleSave(Size layoutSize, double keyboardBottom) async {
    if (_closing) return;
    final caption = _textController.text.trim();
    if (caption.isEmpty && !_hasSensoryAttachment) {
      await _handleCancelReturn();
      return;
    }

    _closing = true;
    _focusNode.unfocus();
    HapticFeedback.lightImpact();
    setState(() => _savingPulse = true);
    await _saveBloomController.forward();
    if (!mounted) return;

    final center = _heroCenter(layoutSize, keyboardBottom);
    widget.onSavedWithText(caption, center, _kHeroSize);
  }

  void _handleDelete(Size layoutSize, double keyboardBottom) {
    if (_closing) return;
    _closing = true;
    _focusNode.unfocus();
    HapticFeedback.mediumImpact();
    final center = _heroCenter(layoutSize, keyboardBottom);
    widget.onDeleted(center, _kHeroSize);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isVi = widget.l10n.isVi;
    final keyboardBottom = MediaQuery.of(context).viewInsets.bottom;

    return Positioned.fill(
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_isHeroZoomed) {
            _collapseHeroZoom(restoreFocus: true);
          } else {
            _handleCancelReturn();
          }
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(constraints.maxWidth, constraints.maxHeight);
            final heroSize = (size.width * 0.50).clamp(146.0, _kHeroSize);
            final heroCenter = _heroCenter(size, keyboardBottom);
            final originCenter = widget.originSlot.center;
            final originSize = widget.originSlot.size;
            final originTilt = widget.originSlot.tiltRad;
            final zoomedCenter = Offset(size.width / 2, size.height * 0.46);
            final zoomedSize = (size.width * 0.84).clamp(220.0, 360.0);

            return AnimatedBuilder(
              animation: Listenable.merge([
                _morphAnim,
                _saveBloomController,
                _zoomAnim,
              ]),
              builder: (context, _) {
                final t = _morphAnim.value;
                final saveT = _saveBloomController.value;
                final zoomT = _zoomAnim.value;
                final fadeOutForSave = (1.0 - saveT * 0.85).clamp(0.0, 1.0);

                final stageCenter = Offset.lerp(originCenter, heroCenter, t)!;
                final currentCenter =
                    Offset.lerp(stageCenter, zoomedCenter, zoomT)!;
                final stageSize =
                    ui.lerpDouble(originSize, heroSize, t)! *
                        (1.0 + 0.05 * saveT);
                final currentSize =
                    ui.lerpDouble(stageSize, zoomedSize, zoomT)!;
                final currentTilt =
                    ui.lerpDouble(originTilt, 0.0, t)! * (1.0 - zoomT);
                final blurSigma =
                    ((12.0 + 4.0 * zoomT) * t * fadeOutForSave).clamp(0.0, 16.0);
                final baseVeilAlpha = tokens.isDark ? 0.90 : 0.93;
                final veilAlpha =
                    (baseVeilAlpha * t * fadeOutForSave).clamp(0.0, 0.95);
                final formOpacity =
                    (t * fadeOutForSave * (1.0 - zoomT * 1.4)).clamp(0.0, 1.0);

                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Soft airy Sky Morning / Moonlight frosted backdrop
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (_isHeroZoomed) {
                            _collapseHeroZoom(restoreFocus: true);
                          } else {
                            _handleCancelReturn();
                          }
                        },
                        child: ClipRect(
                          child: BackdropFilter(
                            filter: ui.ImageFilter.blur(
                              sigmaX: blurSigma,
                              sigmaY: blurSigma,
                            ),
                            child: ColoredBox(
                              color: tokens.background
                                  .withValues(alpha: veilAlpha),
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Subtle borderless Close glyph at top-left
                    Positioned(
                      top: 6,
                      left: 12,
                      child: Opacity(
                        opacity: formOpacity,
                        child: StrokeIconButton(
                          icon: LucideIcons.x,
                          tooltip: isVi ? 'Đóng' : 'Close',
                          onTap: _handleCancelReturn,
                        ),
                      ),
                    ),

                    // Morphing Living Iridescent Organic Photo Bubble
                    Positioned(
                      left: currentCenter.dx - currentSize / 2,
                      top: currentCenter.dy - currentSize / 2,
                      width: currentSize,
                      height: currentSize,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: (_closing || _savingPulse)
                            ? null
                            : _toggleHeroZoom,
                        child: Transform.rotate(
                          angle: currentTilt,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              () {
                                final flightVec = heroCenter - originCenter;
                                final flightAngle = flightVec.distance > 1e-3
                                    ? math.atan2(flightVec.dy, flightVec.dx)
                                    : math.pi / 2;
                                final midMotion =
                                    math.sin(t * math.pi).clamp(0.0, 1.0);
                                final zoomMotion =
                                    math.sin(zoomT * math.pi).clamp(0.0, 1.0);
                                final stageSoftness =
                                    ui.lerpDouble(0.56, 0.22, t)!;
                                return OrganicDepthBubbleVisual(
                                  bubble: widget.bubble,
                                  depth: 1.0,
                                  tokens: tokens,
                                  cacheWidth: 720,
                                  dropletSoftness: ui.lerpDouble(
                                    stageSoftness,
                                    0.08,
                                    zoomT,
                                  )!,
                                  axisAngleRad: flightAngle,
                                  quadrupoleAmp:
                                      0.06 * midMotion + 0.025 * zoomMotion,
                                );
                              }(),
                              if (_savingPulse)
                                IgnorePointer(
                                  child: CustomPaint(
                                    painter: _SaveConfirmRipplePainter(
                                      progress: saveT,
                                      color: tokens.brandAccent,
                                    ),
                                    child: Center(
                                      child: Transform.scale(
                                        scale: 0.72 + 0.34 * saveT,
                                        child: Container(
                                          width: 44,
                                          height: 44,
                                          decoration: BoxDecoration(
                                            color: tokens.brandAccent,
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            LucideIcons.check,
                                            size: 22,
                                            color: tokens.accentForeground,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Minimal borderless Quick Note Composer below the bubble
                    Positioned(
                      left: 24,
                      right: 24,
                      top: heroCenter.dy + heroSize / 2 + 20,
                      bottom: keyboardBottom + 12,
                      child: IgnorePointer(
                        ignoring: _closing || _isHeroZoomed,
                        child: Opacity(
                          opacity: formOpacity,
                          child: Transform.translate(
                            offset: Offset(
                              0,
                              (1.0 - t) * 20.0 + zoomT * 20.0,
                            ),
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 420),
                                child: SingleChildScrollView(
                                  physics: const ClampingScrollPhysics(),
                                  child: _buildMinimalComposer(
                                    tokens: tokens,
                                    isVi: isVi,
                                    layoutSize: size,
                                    keyboardBottom: keyboardBottom,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildMinimalComposer({
    required JotlookThemeTokens tokens,
    required bool isVi,
    required Size layoutSize,
    required double keyboardBottom,
  }) {
    final hasAudio = _audioPath != null && _audioPath!.isNotEmpty;
    final hasLock = _unlockAt != null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Subtle time + optional active attachment line (only when present)
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              formatTimeHm(widget.bubble.createdAt),
              style: jotlookNumericStyle(
                color: tokens.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (widget.journey != null) ...[
              Text(' · ', style: TextStyle(color: tokens.textSecondary)),
              Text(
                widget.journey!.name,
                style: TextStyle(
                  color: tokens.brandAccent,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            if (hasLock) ...[
              Text(' · ', style: TextStyle(color: tokens.textSecondary)),
              Icon(LucideIcons.lock, size: 11, color: tokens.brandAccent),
            ],
          ],
        ),
        const SizedBox(height: 12),

        // Plain borderless caption input — NO heavy card box or outline
        TextField(
          controller: _textController,
          focusNode: _focusNode,
          maxLength: 160,
          maxLines: 3,
          minLines: 1,
          textAlign: TextAlign.center,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _handleSave(layoutSize, keyboardBottom),
          style: TextStyle(
            color: tokens.textPrimary,
            fontSize: 17,
            height: 1.42,
            fontWeight: FontWeight.w400,
          ),
          decoration: InputDecoration(
            counterText: '',
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 8,
            ),
            border: InputBorder.none,
            hintText: isVi ? 'Viết vài điều...' : 'Write a note...',
            hintStyle: TextStyle(
              color: tokens.textSecondary.withValues(alpha: 0.72),
              fontSize: 17,
            ),
          ),
        ),
        const SizedBox(height: 18),

        // Minimal action row: Mic glyph | More glyph | Done (`Xong`)
        Row(
          children: [
            if (AudioBiteService.instance.isSupported)
              ValueListenableBuilder<String?>(
                valueListenable: AudioBiteService.instance.playingMomentId,
                builder: (_, playingId, _) {
                  final playing = playingId == widget.bubble.momentId;
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StrokeIconButton(
                        icon: _recordingAudio
                            ? LucideIcons.square
                            : (hasAudio
                                ? (playing
                                    ? LucideIcons.square
                                    : LucideIcons.volume2)
                                : LucideIcons.mic),
                        color: (_recordingAudio || hasAudio || playing)
                            ? tokens.brandAccent
                            : tokens.textPrimary,
                        size: 22,
                        tooltip: _recordingAudio
                            ? (isVi ? 'Dừng ghi âm' : 'Stop audio')
                            : (hasAudio
                                ? (isVi ? 'Nghe âm thanh' : 'Play audio')
                                : (isVi ? 'Ghi âm 5 giây' : 'Record audio')),
                        onTap: _toggleAudioRecord,
                      ),
                      if (_recordingAudio)
                        Text(
                          '${_recordSeconds}s',
                          style: jotlookNumericStyle(
                            color: tokens.brandAccent,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  );
                },
              ),
            StrokeIconButton(
              icon: LucideIcons.ellipsis,
              color: tokens.textPrimary,
              size: 22,
              tooltip: isVi ? 'Thêm tùy chọn' : 'More options',
              onTap: () => _openMoreSheet(layoutSize, keyboardBottom),
            ),
            const Spacer(),
            JotlookButton(
              label: isVi ? 'Xong' : 'Done',
              size: JotlookButtonSize.sm,
              onPressed: () => _handleSave(layoutSize, keyboardBottom),
            ),
          ],
        ),
      ],
    );
  }
}

class _SaveConfirmRipplePainter extends CustomPainter {
  const _SaveConfirmRipplePainter({
    required this.progress,
    required this.color,
  });

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = size.shortestSide * 0.72;
    final r = maxR * (0.45 + 0.55 * Curves.easeOutCubic.transform(progress));
    final alpha = math.pow((1.0 - progress).clamp(0.0, 1.0), 1.5).toDouble();
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..color = color.withValues(alpha: 0.34 * alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (2.0 * alpha).clamp(0.4, 2.0),
    );
  }

  @override
  bool shouldRepaint(covariant _SaveConfirmRipplePainter oldDelegate) =>
      (oldDelegate.progress - progress).abs() > 0.01;
}
