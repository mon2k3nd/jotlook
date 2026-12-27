import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/security/memory_access_policy.dart';
import '../../core/security/recap_scope_guard.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/organic_blob.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../data/models/moment.dart';
import '../../state/app_providers.dart';
import 'recap_studio_catalog.dart';

enum V2StudioAspect { story9x16, post4x5, square1x1, cinema16x9 }

/// Focused Photo Card Template Studio (V4.0 Section A4 & C):
/// - Strictly honors explicit [selectedMomentIds] (NEVER widens to all moments
///   in `momentsControllerProvider`!).
/// - Re-validates [MemoryAccessPolicy] against fresh SQLite rows right before
///   render AND right before Save/Share (blocks any moment sealed/locked mid-render).
/// - Displays ONLY the 8 genuinely distinct finished layouts (no renamed duplicates
///   hitting a generic fallback, no PDF controls mixed into PNG card creation,
///   and ZERO technical seed/version strings printed on exported artwork!).
class V2RecapTemplatesScreen extends ConsumerStatefulWidget {
  const V2RecapTemplatesScreen({
    super.key,
    this.initialLayout,
    this.selectedMomentIds,
    this.scopeLabel,
  });

  final RecapLayoutId? initialLayout;

  /// Explicit Moment IDs scoped by caller (Recap / Memories multi-select).
  final List<String>? selectedMomentIds;
  final String? scopeLabel;

  @override
  ConsumerState<V2RecapTemplatesScreen> createState() =>
      _V2RecapTemplatesScreenState();
}

class _V2RecapTemplatesScreenState
    extends ConsumerState<V2RecapTemplatesScreen> {
  final GlobalKey _posterKey = GlobalKey();
  late RecapLayoutId _layout;
  V2StudioAspect _aspect = V2StudioAspect.post4x5;
  bool _darkPoster = true;
  bool _showSignature = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final allowedIds =
        RecapStudioCatalog.distinctLayouts.map((e) => e.id).toSet();
    final requested = widget.initialLayout;
    _layout = (requested != null && allowedIds.contains(requested))
        ? requested
        : RecapLayoutId.memoryDnaPoster;
  }

  double get _aspectValue => switch (_aspect) {
        V2StudioAspect.story9x16 => 9 / 16,
        V2StudioAspect.post4x5 => 4 / 5,
        V2StudioAspect.square1x1 => 1.0,
        V2StudioAspect.cinema16x9 => 16 / 9,
      };

  Future<bool> _revalidateStillAllowed(List<Moment> scoped, bool isVi) async {
    final repo = ref.read(momentRepositoryProvider);
    final check = await RecapScopeGuard.revalidateFreshFromRepo(
      momentIds: scoped.map((m) => m.id).toList(),
      repo: repo,
      accessContext: MemoryAccessContext(isAppLocked: false),
    );
    if (check.hasBlocked || check.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isVi
                  ? 'Một số ảnh đã bị khóa hoặc xóa nên không thể xuất.'
                  : 'Some selected photos were locked or removed, export cancelled.',
            ),
          ),
        );
      }
      return false;
    }
    return true;
  }

  Future<File?> _renderPosterPng(List<Moment> scoped, bool isVi) async {
    if (!await _revalidateStillAllowed(scoped, isVi)) return null;
    final boundary =
        _posterKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final img = await boundary.toImage(pixelRatio: 3.0);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return null;
    // Re-validate AGAIN right after render before handing out the PNG!
    if (!await _revalidateStillAllowed(scoped, isVi)) return null;
    final dir = await getTemporaryDirectory();
    final f = File(
      p.join(
        dir.path,
        'jotlook_${_layout.name}_${DateTime.now().millisecondsSinceEpoch}.png',
      ),
    );
    await f.writeAsBytes(data.buffer.asUint8List(), flush: true);
    return f;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final layout = JotlookLayoutInfo.of(context);
    final settings = ref.watch(settingsControllerProvider);
    final l10n = AppL10n.of(context, settings.language);
    final isVi = l10n.isVi;

    final visible = RecapScopeGuard.resolveScopedMoments(
      sourceMoments: ref.watch(momentsControllerProvider).value ?? const [],
      selectedMomentIds: widget.selectedMomentIds,
      accessContext: MemoryAccessContext(isAppLocked: false),
      sortChronological: false,
    );

    final layouts = RecapStudioCatalog.distinctLayouts;
    final spec = layouts.firstWhere(
      (e) => e.id == _layout,
      orElse: () => layouts.first,
    );
    final bg = _darkPoster ? const Color(0xFF111D2B) : const Color(0xFFF5F9FC);
    final ink = _darkPoster ? const Color(0xFFEDF5FC) : const Color(0xFF253849);
    final muted =
        _darkPoster ? const Color(0xFFA4B7C9) : const Color(0xFF617587);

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
                isVi ? 'Chọn mẫu thiệp' : 'Choose Card Layout',
                style: JotlookTypography.title(tokens.textPrimary)
                    .copyWith(fontSize: 16),
              ),
              right: StrokeIconButton(
                icon: _darkPoster ? LucideIcons.sun : LucideIcons.moon,
                tooltip: isVi ? 'Nền sáng/tối' : 'Light/Dark card',
                onTap: () => setState(() => _darkPoster = !_darkPoster),
              ),
            ),
            JotlookHairlineProgress(active: _busy),
            Divider(height: 1, thickness: 0.75, color: tokens.hairline),
            Expanded(
              child: JotlookResponsiveBody(
                child: ListView(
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
                    if (widget.scopeLabel != null &&
                        widget.scopeLabel!.isNotEmpty) ...[
                      Text(
                        '${widget.scopeLabel} · ${visible.length} ${isVi ? 'ảnh' : 'photos'}',
                        style: JotlookTypography.caption(tokens.textSecondary),
                      ),
                      const SizedBox(height: JotlookSpacing.s12),
                    ],

                    // 8 truly distinct layouts
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final item in layouts)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() => _layout = item.id);
                                },
                                child: Container(
                                  constraints:
                                      const BoxConstraints(minHeight: 36),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _layout == item.id
                                        ? tokens.brandAccent
                                            .withValues(alpha: 0.16)
                                        : tokens.surface,
                                    borderRadius: JotlookRadius.brFull,
                                    border: Border.all(
                                      color: _layout == item.id
                                          ? tokens.brandAccent
                                          : tokens.hairline,
                                      width: 0.85,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        item.icon,
                                        size: 13.5,
                                        color: _layout == item.id
                                            ? tokens.brandAccent
                                            : tokens.textMuted,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        item.title(isVi),
                                        style: JotlookTypography.caption(
                                          _layout == item.id
                                              ? tokens.brandAccent
                                              : tokens.textSecondary,
                                        ).copyWith(
                                          fontWeight: _layout == item.id
                                              ? FontWeight.w600
                                              : FontWeight.w400,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: JotlookSpacing.s16),

                    // Clean editorial artwork preview (NO technical seed/version text!)
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 320),
                        child: MediaQuery.withNoTextScaling(
                          child: RepaintBoundary(
                            key: _posterKey,
                            child: AspectRatio(
                              aspectRatio: _aspectValue,
                              child: Container(
                                padding: const EdgeInsets.all(18),
                                decoration: BoxDecoration(
                                  color: bg,
                                  borderRadius: JotlookRadius.brLg,
                                  border: Border.all(
                                    color: ink.withValues(alpha: 0.12),
                                    width: 0.8,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            spec.title(isVi),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: JotlookTypography.label(
                                              ink,
                                              weight: FontWeight.w600,
                                            ).copyWith(fontSize: 12),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          '${visible.length}',
                                          style: JotlookTypography.numeric(
                                            muted,
                                            size: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Expanded(
                                      child: _buildDistinctLayoutBody(
                                        visible: visible,
                                        ink: ink,
                                        muted: muted,
                                        accent: tokens.brandAccent,
                                        isVi: isVi,
                                      ),
                                    ),
                                    if (_showSignature) ...[
                                      const SizedBox(height: 10),
                                      Text(
                                        'Jotlook',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: muted.withValues(alpha: 0.65),
                                          fontSize: 10,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: JotlookSpacing.s16),

                    JotlookSlidingSegment<V2StudioAspect>(
                      value: _aspect,
                      options: const [
                        (V2StudioAspect.story9x16, '9:16'),
                        (V2StudioAspect.post4x5, '4:5'),
                        (V2StudioAspect.square1x1, '1:1'),
                        (V2StudioAspect.cinema16x9, '16:9'),
                      ],
                      onChanged: (v) => setState(() => _aspect = v),
                    ),
                    const SizedBox(height: JotlookSpacing.s12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            isVi
                                ? 'Hiển thị chữ ký Jotlook'
                                : 'Show Jotlook mark',
                            style: JotlookTypography.caption(
                              tokens.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        JotlookSwitch(
                          value: _showSignature,
                          onChanged: (v) => setState(() => _showSignature = v),
                        ),
                      ],
                    ),
                    const SizedBox(height: JotlookSpacing.s16),

                    Row(
                      children: [
                        Expanded(
                          child: JotlookButton(
                            label: isVi ? 'Lưu ảnh' : 'Save Image',
                            icon: LucideIcons.download,
                            variant: JotlookButtonVariant.secondary,
                            fullWidth: true,
                            onPressed: (_busy || visible.isEmpty)
                                ? null
                                : () async {
                                    setState(() => _busy = true);
                                    try {
                                      final f =
                                          await _renderPosterPng(visible, isVi);
                                      if (f != null) {
                                        await Gal.putImage(
                                          f.path,
                                          album: 'Jotlook Recap',
                                        );
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              content:
                                                  Text(l10n.savedToGalleryMsg),
                                            ),
                                          );
                                        }
                                      }
                                    } finally {
                                      if (mounted) setState(() => _busy = false);
                                    }
                                  },
                          ),
                        ),
                        const SizedBox(width: JotlookSpacing.s12),
                        Expanded(
                          child: JotlookButton(
                            label: isVi ? 'Chia sẻ' : 'Share',
                            icon: LucideIcons.share2,
                            fullWidth: true,
                            loading: _busy,
                            onPressed: (_busy || visible.isEmpty)
                                ? null
                                : () async {
                                    setState(() => _busy = true);
                                    try {
                                      final f =
                                          await _renderPosterPng(visible, isVi);
                                      if (f != null) {
                                        await SharePlus.instance.share(
                                          ShareParams(files: [XFile(f.path)]),
                                        );
                                      }
                                    } finally {
                                      if (mounted) setState(() => _busy = false);
                                    }
                                  },
                          ),
                        ),
                      ],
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

  Widget _buildDistinctLayoutBody({
    required List<Moment> visible,
    required Color ink,
    required Color muted,
    required Color accent,
    required bool isVi,
  }) {
    if (visible.isEmpty) {
      return Center(
        child: Text(
          isVi
              ? 'Chọn ít nhất 1 ảnh để xem trước.'
              : 'Select at least 1 photo to preview.',
          textAlign: TextAlign.center,
          style: TextStyle(color: muted, fontSize: 12),
        ),
      );
    }

    switch (_layout) {
      case RecapLayoutId.memoryDnaPoster:
        final m = visible.first;
        final dna = m.effectiveMemoryDna;
        return LayoutBuilder(
          builder: (_, box) {
            final dropSz = (box.maxHeight - 44).clamp(48.0, 152.0);
            return FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: dropSz,
                    height: dropSz,
                    child: ClipPath(
                      clipper: OrganicBlobClipper(dna.effectiveBlobSpec),
                      child: RelativeImage(
                        relativePath: m.thumbPath,
                        cacheWidth: 360,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final col in dna.colorPalette)
                        Container(
                          width: 14,
                          height: 14,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(
                            color: Color(col),
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    m.caption.isNotEmpty ? m.caption : m.localDate,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: muted, fontSize: 10.5),
                  ),
                ],
              ),
            );
          },
        );

      case RecapLayoutId.calendarPoster:
        final refDate = parseLocalDate(visible.first.localDate);
        final byDay = <int, Moment>{};
        for (final m in visible) {
          final dt = parseLocalDate(m.localDate);
          if (dt.year == refDate.year && dt.month == refDate.month) {
            byDay.putIfAbsent(dt.day, () => m);
          }
        }
        final totalDays = daysInMonth(refDate.year, refDate.month);
        return GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 3,
            crossAxisSpacing: 3,
          ),
          itemCount: totalDays,
          itemBuilder: (_, i) {
            final m = byDay[i + 1];
            return ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: m != null
                  ? RelativeImage(relativePath: m.thumbPath, cacheWidth: 100)
                  : Container(
                      color: ink.withValues(alpha: 0.07),
                      alignment: Alignment.center,
                      child: Text(
                        '${i + 1}',
                        style: TextStyle(color: muted, fontSize: 7.5),
                      ),
                    ),
            );
          },
        );

      case RecapLayoutId.yearInRealColor:
        final colors = [
          for (final m in visible.take(36)) Color(m.dominantColor ?? 0xFF398BC8),
        ];
        return Wrap(
          spacing: 5,
          runSpacing: 5,
          alignment: WrapAlignment.center,
          runAlignment: WrapAlignment.center,
          children: [
            for (final c in colors)
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
          ],
        );

      case RecapLayoutId.organicContactSheet:
        final items = visible.take(6).toList();
        return GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
          ),
          itemCount: items.length,
          itemBuilder: (_, idx) {
            final m = items[idx];
            return ClipPath(
              clipper: OrganicBlobClipper(m.effectiveMemoryDna.effectiveBlobSpec),
              child: RelativeImage(relativePath: m.thumbPath, cacheWidth: 200),
            );
          },
        );

      case RecapLayoutId.filmStrip:
        final frames = visible.take(3).toList();
        return Column(
          children: [
            for (final m in frames)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Container(
                        width: 6,
                        height: 10,
                        decoration: BoxDecoration(
                          color: muted.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(1.5),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: RelativeImage(
                            relativePath: m.thumbPath,
                            cacheWidth: 280,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        width: 6,
                        height: 10,
                        decoration: BoxDecoration(
                          color: muted.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(1.5),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );

      case RecapLayoutId.beforeAndAfter:
        if (visible.length < 2) {
          return Center(
            child: Text(
              isVi
                  ? 'Cần ít nhất 2 ảnh khác nhau cho mẫu Ngày ấy & Bây giờ.'
                  : 'Select at least 2 distinct photos for Before & After.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted, fontSize: 11.5),
            ),
          );
        }
        final a = visible.last;
        final b = visible.first;
        return Row(
          children: [
            Expanded(
              child: Column(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: JotlookRadius.brMd,
                      child: RelativeImage(
                        relativePath: a.thumbPath,
                        cacheWidth: 320,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    a.localDate,
                    style: JotlookTypography.numeric(muted, size: 9.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: JotlookRadius.brMd,
                      child: RelativeImage(
                        relativePath: b.thumbPath,
                        cacheWidth: 320,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    b.localDate,
                    style: JotlookTypography.numeric(accent, size: 9.5),
                  ),
                ],
              ),
            ),
          ],
        );

      case RecapLayoutId.lifeReceipt:
        final days = visible.map((m) => m.localDate).toSet().length;
        final sounds = visible.where((m) => m.hasAudio).length;
        final favs = visible.where((m) => m.isFavorite).length;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _receiptLine(isVi ? 'Số ảnh' : 'Photos', '${visible.length}', ink, muted),
            _receiptLine(isVi ? 'Số ngày' : 'Days', '$days', ink, muted),
            _receiptLine(isVi ? 'Có âm thanh' : 'With sound', '$sounds', ink, muted),
            _receiptLine(isVi ? 'Yêu thích' : 'Favorites', '$favs', ink, muted),
          ],
        );

      case RecapLayoutId.minimalEditorial:
      default:
        final hero = visible.first;
        return Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: JotlookRadius.brSm,
                child: RelativeImage(
                  relativePath: hero.thumbPath,
                  cacheWidth: 420,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              hero.caption.isNotEmpty ? hero.caption : hero.localDate,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: ink,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        );
    }
  }

  Widget _receiptLine(String k, String v, Color ink, Color muted) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: JotlookTypography.caption(muted)),
          Text(
            v,
            style: JotlookTypography.numeric(ink, size: 12.5, weight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
