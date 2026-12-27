import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/security/memory_access_policy.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../data/models/jotlook_space.dart';
import '../../data/models/moment.dart';
import '../../state/app_providers.dart';
import '../camera/camera_home_screen.dart';

enum _CompareMode { sideBySide, splitSlider, overlay }

/// Unified "Chụp lại cùng góc & So sánh" screen (V4.0 Section C):
/// Combines Then & Now + Time Window into one intuitive flow:
/// - 1 photo -> Re-shoot same angle with non-destructive ghost camera overlay.
/// - 2 distinct photos (`a.id != b.id`) -> Compare side-by-side, split slider,
///   or ghost overlay + GPS-stripped PNG share.
/// - NEVER defaults both comparison slots to the exact same photo!
class ThenAndNowScreen extends ConsumerStatefulWidget {
  const ThenAndNowScreen({
    super.key,
    this.anchorMoment,
    this.comparisonMoment,
  });

  final Moment? anchorMoment;
  final Moment? comparisonMoment;

  @override
  ConsumerState<ThenAndNowScreen> createState() => _ThenAndNowScreenState();
}

class _ThenAndNowScreenState extends ConsumerState<ThenAndNowScreen> {
  final GlobalKey _exportKey = GlobalKey();
  Moment? _thenMoment;
  Moment? _nowMoment;
  _CompareMode _mode = _CompareMode.sideBySide;
  double _splitFraction = 0.5;
  double _overlayOpacity = 0.45;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _thenMoment = widget.anchorMoment;
    if (widget.comparisonMoment != null &&
        widget.comparisonMoment!.id != widget.anchorMoment?.id) {
      _nowMoment = widget.comparisonMoment;
    }
  }

  Future<void> _pickMoment({
    required bool isThen,
    required List<Moment> candidates,
    required String? excludeId,
    required bool isVi,
  }) async {
    final tokens = context.tokens;
    final filtered =
        candidates.where((m) => excludeId == null || m.id != excludeId).toList();
    if (filtered.isEmpty) return;

    final picked = await showJotlookFrostedSheet<Moment>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            JotlookSpacing.s16,
            JotlookSpacing.s12,
            JotlookSpacing.s16,
            JotlookSpacing.s24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const JotlookSheetHandle(),
              Text(
                isThen
                    ? (isVi ? 'Chọn ảnh trước' : 'Choose earlier photo')
                    : (isVi ? 'Chọn ảnh sau' : 'Choose newer photo'),
                style: JotlookTypography.title(tokens.textPrimary),
              ),
              const SizedBox(height: JotlookSpacing.s12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: GridView.builder(
                  shrinkWrap: true,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (_, idx) {
                    final m = filtered[idx];
                    return GestureDetector(
                      onTap: () => Navigator.pop(ctx, m),
                      child: ClipRRect(
                        borderRadius: JotlookRadius.brMd,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            RelativeImage(
                              relativePath: m.thumbPath,
                              cacheWidth: 240,
                            ),
                            Positioned(
                              left: 4,
                              right: 4,
                              bottom: 4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.62),
                                  borderRadius: JotlookRadius.brXs,
                                ),
                                child: Text(
                                  m.localDate,
                                  textAlign: TextAlign.center,
                                  style: JotlookTypography.numeric(
                                    Colors.white,
                                    size: 9.5,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        if (isThen) {
          _thenMoment = picked;
        } else {
          _nowMoment = picked;
        }
      });
    }
  }

  Future<void> _openGhostCamera(Moment anchor) async {
    HapticFeedback.selectionClick();
    final captured = await Navigator.of(context).push<Moment>(
      JotlookPageRoute(
        direction: JotlookSlideDirection.fromBottom,
        builder: (_) => CameraHomeScreen(ghostOverlayMoment: anchor),
      ),
    );
    if (captured != null && mounted) {
      setState(() {
        _thenMoment = anchor;
        _nowMoment = captured;
        _mode = _CompareMode.splitSlider;
      });
    }
  }

  Future<void> _shareExport() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final boundary =
          _exportKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return;
      final dir = await getTemporaryDirectory();
      final out = File(
        p.join(
          dir.path,
          'jotlook_compare_${DateTime.now().millisecondsSinceEpoch}.png',
        ),
      );
      await out.writeAsBytes(data.buffer.asUint8List(), flush: true);
      await SharePlus.instance.share(ShareParams(files: [XFile(out.path)]));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final layout = JotlookLayoutInfo.of(context);
    final settings = ref.watch(settingsControllerProvider);
    final l10n = AppL10n.of(context, settings.language);
    final isVi = l10n.isVi;

    final unlocked = MemoryAccessPolicy.filterVisible(
      ref.watch(momentsControllerProvider).value ?? const [],
      MemoryAccessContext(isAppLocked: false),
    )..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    final Moment? thenM =
        _thenMoment ?? (unlocked.isNotEmpty ? unlocked.first : null);
    // NEVER default both sides to the exact same photo!
    Moment? nowM = _nowMoment;
    if (nowM == null && thenM != null && unlocked.length >= 2) {
      final candidate = unlocked.lastWhere(
        (m) => m.id != thenM.id,
        orElse: () => thenM,
      );
      if (candidate.id != thenM.id) {
        nowM = candidate;
      }
    }
    if (nowM != null && thenM != null && nowM.id == thenM.id) {
      nowM = null;
    }

    final hasDistinctPair = thenM != null && nowM != null && thenM.id != nowM.id;
    final daysBetween = hasDistinctPair
        ? JotlookSpace.civilDaysBetween(
            parseLocalDate(thenM.localDate),
            parseLocalDate(nowM.localDate),
          ).abs()
        : 0;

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
                hasDistinctPair
                    ? (isVi ? 'So sánh & Chụp cùng góc' : 'Compare & Same Angle')
                    : (isVi ? 'Chụp lại cùng góc' : 'Reshoot Same Angle'),
                style: JotlookTypography.title(tokens.textPrimary)
                    .copyWith(fontSize: 16),
              ),
            ),
            Divider(height: 1, thickness: 0.75, color: tokens.hairline),
            Expanded(
              child: JotlookResponsiveBody(
                child: thenM == null
                    ? JotlookEmptyState(
                        icon: LucideIcons.camera,
                        title: isVi ? 'Chưa có ảnh nào' : 'No photos yet',
                        subtitle: isVi
                            ? 'Chụp một bức ảnh trước để chụp lại cùng góc hoặc so sánh theo thời gian.'
                            : 'Capture a photo first to reshoot the same angle or compare over time.',
                      )
                    : !hasDistinctPair
                        // Single-photo flow -> Re-shoot same angle with Ghost Camera!
                        ? ListView(
                            physics: const BouncingScrollPhysics(
                              parent: AlwaysScrollableScrollPhysics(),
                            ),
                            padding: EdgeInsets.all(layout.horizontalPadding),
                            children: [
                              ClipRRect(
                                borderRadius: JotlookRadius.brLg,
                                child: AspectRatio(
                                  aspectRatio: 1.0,
                                  child: RelativeImage(
                                    relativePath: thenM.imagePath,
                                    cacheWidth: 960,
                                  ),
                                ),
                              ),
                              const SizedBox(height: JotlookSpacing.s16),
                              Text(
                                isVi
                                    ? 'Dùng ảnh này làm lớp mờ hướng dẫn trên máy ảnh để chụp lại đúng khung hình cũ.'
                                    : 'Use this photo as a faint guide on your camera to line up the exact same shot.',
                                style: JotlookTypography.body(
                                  tokens.textSecondary,
                                ),
                              ),
                              const SizedBox(height: JotlookSpacing.s20),
                              JotlookButton(
                                label: isVi
                                    ? 'Mở máy ảnh chụp lại cùng góc'
                                    : 'Open Camera to Reshoot',
                                icon: LucideIcons.camera,
                                fullWidth: true,
                                onPressed: () => _openGhostCamera(thenM),
                              ),
                            ],
                          )
                        // Two distinct photos -> Interactive comparison + reshoot option!
                        : ListView(
                            physics: const BouncingScrollPhysics(
                              parent: AlwaysScrollableScrollPhysics(),
                            ),
                            padding: EdgeInsets.all(layout.horizontalPadding),
                            children: [
                              JotlookSlidingSegment<_CompareMode>(
                                value: _mode,
                                options: [
                                  (
                                    _CompareMode.sideBySide,
                                    isVi ? 'Khung đôi' : 'Side by side',
                                  ),
                                  (
                                    _CompareMode.splitSlider,
                                    isVi ? 'Thanh kéo' : 'Slider',
                                  ),
                                  (
                                    _CompareMode.overlay,
                                    isVi ? 'Chồng mờ' : 'Overlay',
                                  ),
                                ],
                                onChanged: (m) => setState(() => _mode = m),
                              ),
                              const SizedBox(height: JotlookSpacing.s16),
                              RepaintBoundary(
                                key: _exportKey,
                                child: JotlookSurfaceCard(
                                  padding:
                                      const EdgeInsets.all(JotlookSpacing.s12),
                                  child: Column(
                                    children: [
                                      if (_mode == _CompareMode.sideBySide)
                                        Row(
                                          children: [
                                            Expanded(
                                              child: _photoPanel(
                                                moment: thenM,
                                                tag: isVi ? 'TRƯỚC' : 'BEFORE',
                                                tokens: tokens,
                                              ),
                                            ),
                                            const SizedBox(
                                              width: JotlookSpacing.s8,
                                            ),
                                            Expanded(
                                              child: _photoPanel(
                                                moment: nowM,
                                                tag: isVi ? 'SAU' : 'AFTER',
                                                tokens: tokens,
                                                isAccent: true,
                                              ),
                                            ),
                                          ],
                                        )
                                      else if (_mode == _CompareMode.splitSlider)
                                        _buildSplitSlider(
                                          thenM: thenM,
                                          nowM: nowM,
                                          tokens: tokens,
                                        )
                                      else
                                        AspectRatio(
                                          aspectRatio: 1.0,
                                          child: ClipRRect(
                                            borderRadius: JotlookRadius.brMd,
                                            child: Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                RelativeImage(
                                                  relativePath: nowM.imagePath,
                                                  cacheWidth: 960,
                                                ),
                                                Opacity(
                                                  opacity: _overlayOpacity,
                                                  child: RelativeImage(
                                                    relativePath:
                                                        thenM.imagePath,
                                                    cacheWidth: 960,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      const SizedBox(height: JotlookSpacing.s12),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${thenM.localDate} → ${nowM.localDate}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: JotlookTypography.numeric(
                                                tokens.textSecondary,
                                                size: 12,
                                                weight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            isVi
                                                ? '$daysBetween ngày'
                                                : '$daysBetween days',
                                            style: JotlookTypography.caption(
                                              tokens.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (_mode == _CompareMode.overlay) ...[
                                const SizedBox(height: JotlookSpacing.s12),
                                Slider(
                                  value: _overlayOpacity,
                                  min: 0.0,
                                  max: 1.0,
                                  activeColor: tokens.brandAccent,
                                  onChanged: (v) =>
                                      setState(() => _overlayOpacity = v),
                                ),
                              ],
                              const SizedBox(height: JotlookSpacing.s16),
                              Row(
                                children: [
                                  Expanded(
                                    child: JotlookButton(
                                      label: isVi
                                          ? 'Đổi ảnh trước'
                                          : 'Change Before',
                                      variant: JotlookButtonVariant.secondary,
                                      fullWidth: true,
                                      onPressed: () => _pickMoment(
                                        isThen: true,
                                        candidates: unlocked,
                                        excludeId: nowM?.id,
                                        isVi: isVi,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: JotlookSpacing.s12),
                                  Expanded(
                                    child: JotlookButton(
                                      label: isVi
                                          ? 'Đổi ảnh sau'
                                          : 'Change After',
                                      variant: JotlookButtonVariant.secondary,
                                      fullWidth: true,
                                      onPressed: () => _pickMoment(
                                        isThen: false,
                                        candidates: unlocked.reversed.toList(),
                                        excludeId: thenM.id,
                                        isVi: isVi,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: JotlookSpacing.s12),
                              JotlookButton(
                                label: isVi ? 'Chia sẻ ảnh so sánh' : 'Share Comparison',
                                icon: LucideIcons.share2,
                                variant: JotlookButtonVariant.primary,
                                fullWidth: true,
                                loading: _exporting,
                                onPressed: _shareExport,
                              ),
                              const SizedBox(height: JotlookSpacing.s8),
                              JotlookButton(
                                label: isVi
                                    ? 'Chụp thêm ảnh cùng góc'
                                    : 'Reshoot Same Angle',
                                icon: LucideIcons.camera,
                                variant: JotlookButtonVariant.outline,
                                fullWidth: true,
                                onPressed: () => _openGhostCamera(thenM),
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

  Widget _photoPanel({
    required Moment moment,
    required String tag,
    required JotlookThemeTokens tokens,
    bool isAccent = false,
  }) {
    return AspectRatio(
      aspectRatio: 1.0,
      child: ClipRRect(
        borderRadius: JotlookRadius.brMd,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RelativeImage(relativePath: moment.imagePath, cacheWidth: 640),
            Positioned(
              left: 8,
              top: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: isAccent
                      ? tokens.brandAccentAccessible
                      : Colors.black.withValues(alpha: 0.65),
                  borderRadius: JotlookRadius.brXs,
                ),
                child: Text(
                  tag,
                  style: JotlookTypography.numeric(
                    Colors.white,
                    size: 10,
                    weight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSplitSlider({
    required Moment thenM,
    required Moment nowM,
    required JotlookThemeTokens tokens,
  }) {
    return AspectRatio(
      aspectRatio: 1.0,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final splitX = (w * _splitFraction).clamp(24.0, w - 24.0);
          return GestureDetector(
            onHorizontalDragUpdate: (d) {
              setState(() {
                _splitFraction =
                    ((splitX + d.delta.dx) / w).clamp(0.08, 0.92);
              });
            },
            child: ClipRRect(
              borderRadius: JotlookRadius.brMd,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RelativeImage(relativePath: nowM.imagePath, cacheWidth: 720),
                  ClipRect(
                    clipper: _HorizontalSplitClipper(_splitFraction),
                    child: RelativeImage(
                      relativePath: thenM.imagePath,
                      cacheWidth: 720,
                    ),
                  ),
                  Positioned(
                    left: splitX - 1,
                    top: 0,
                    bottom: 0,
                    child: Container(width: 2, color: Colors.white),
                  ),
                  Positioned(
                    left: splitX - 14,
                    top: w / 2 - 14,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        LucideIcons.moveHorizontal,
                        size: 14,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _HorizontalSplitClipper extends CustomClipper<Rect> {
  const _HorizontalSplitClipper(this.fraction);

  final double fraction;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * fraction.clamp(0.0, 1.0), size.height);

  @override
  bool shouldReclip(covariant _HorizontalSplitClipper oldClipper) =>
      (oldClipper.fraction - fraction).abs() > 0.002;
}
