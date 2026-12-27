import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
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
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/organic_blob.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../data/models/moment.dart';
import '../../state/app_providers.dart';

enum LivingWallpaperTemplate {
  drops365,
  lifeInColors,
  memoryOcean,
  singleOrganicDrop,
  monthlyPhotoCalendar,
  weeklyColorPalette,
  favoriteMemories,
  memoryChainWallpaper,
  minimalColorGradient,
  photoMosaic,
}

/// V2 Section 12 & T29 — Living Wallpaper Designer (10 Templates):
/// - Strictly filters moments through [MemoryAccessPolicy] so locked, sealed,
///   trashed, GPS, and private notes NEVER appear on exported wallpapers.
/// - Includes Clock Safe Area preview and explicit external-copy disclosure.
class LivingWallpaperScreen extends ConsumerStatefulWidget {
  const LivingWallpaperScreen({super.key});

  @override
  ConsumerState<LivingWallpaperScreen> createState() =>
      _LivingWallpaperScreenState();
}

class _LivingWallpaperScreenState extends ConsumerState<LivingWallpaperScreen> {
  final GlobalKey _canvasKey = GlobalKey();
  LivingWallpaperTemplate _template = LivingWallpaperTemplate.lifeInColors;
  bool _darkBg = true;
  bool _showClockSafeArea = true;
  double _dropScale = 1.0;
  bool _busy = false;

  String _label(LivingWallpaperTemplate t, bool isVi) => switch (t) {
        LivingWallpaperTemplate.drops365 =>
          isVi ? '365 Giọt Ký Ức' : '365 Memory Drops',
        LivingWallpaperTemplate.lifeInColors =>
          isVi ? 'Bảng màu Cuộc sống' : 'Life in Colors',
        LivingWallpaperTemplate.memoryOcean =>
          isVi ? 'Đại dương Ký ức' : 'Memory Ocean',
        LivingWallpaperTemplate.singleOrganicDrop =>
          isVi ? 'Một Giọt Duy nhất' : 'Single Organic Drop',
        LivingWallpaperTemplate.monthlyPhotoCalendar =>
          isVi ? 'Lịch ảnh Tháng' : 'Monthly Photo Calendar',
        LivingWallpaperTemplate.weeklyColorPalette =>
          isVi ? '7 Sắc màu Tuần' : 'Weekly Color Palette',
        LivingWallpaperTemplate.favoriteMemories =>
          isVi ? 'Ký ức Yêu thích' : 'Favorite Memories',
        LivingWallpaperTemplate.memoryChainWallpaper =>
          isVi ? 'Chuỗi Ký Ức' : 'Memory Chain',
        LivingWallpaperTemplate.minimalColorGradient =>
          isVi ? 'Dải màu Tối giản' : 'Minimal Color Gradient',
        LivingWallpaperTemplate.photoMosaic =>
          isVi ? 'Khảm ảnh Kỷ niệm' : 'Photo Mosaic',
      };

  Future<File?> _renderPng() async {
    final boundary =
        _canvasKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final img = await boundary.toImage(pixelRatio: 3.5);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return null;
    final dir = await getTemporaryDirectory();
    final f = File(
      p.join(
        dir.path,
        'jotlook_wallpaper_${_template.name}_${DateTime.now().millisecondsSinceEpoch}.png',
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

    final visible = MemoryAccessPolicy.filterVisible(
      ref.watch(momentsControllerProvider).value ?? const [],
      MemoryAccessContext(isAppLocked: false),
    );
    final favorites = visible.where((m) => m.isFavorite).toList();
    final pool = (_template == LivingWallpaperTemplate.favoriteMemories &&
            favorites.isNotEmpty)
        ? favorites
        : visible;
    final palette = [
      for (final m in pool.take(12)) Color(m.dominantColor ?? 0xFF398BC8),
      if (pool.isEmpty) tokens.brandAccent,
    ];

    final bgColor =
        _darkBg ? const Color(0xFF111D2B) : const Color(0xFFF5F9FC);
    final inkColor =
        _darkBg ? const Color(0xFFEDF5FC) : const Color(0xFF253849);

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
                isVi ? 'Hình nền Ký ức' : 'Living Wallpaper',
                style: JotlookTypography.title(tokens.textPrimary)
                    .copyWith(fontSize: 16),
              ),
              right: StrokeIconButton(
                icon: _darkBg ? LucideIcons.sun : LucideIcons.moon,
                tooltip: isVi ? 'Đổi nền Sáng/Tối' : 'Toggle Dark/Light',
                onTap: () => setState(() => _darkBg = !_darkBg),
              ),
            ),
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
                    Center(
                      child: MediaQuery.withNoTextScaling(
                        child: SizedBox(
                          width: 220,
                          child: AspectRatio(
                          aspectRatio: 9 / 19.5,
                          child: ClipRRect(
                            borderRadius: JotlookRadius.brXl,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                RepaintBoundary(
                                  key: _canvasKey,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: bgColor,
                                      gradient: _template ==
                                              LivingWallpaperTemplate
                                                  .minimalColorGradient
                                          ? LinearGradient(
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                              colors: [
                                                bgColor,
                                                palette.first
                                                    .withValues(alpha: 0.38),
                                                palette[1 % palette.length]
                                                    .withValues(alpha: 0.22),
                                                bgColor,
                                              ],
                                            )
                                          : null,
                                    ),
                                    child: Padding(
                                      padding: EdgeInsets.fromLTRB(
                                        14,
                                        _showClockSafeArea ? 104 : 30,
                                        14,
                                        24,
                                      ),
                                      child: _buildWallpaperBody(
                                        pool,
                                        palette,
                                        inkColor,
                                      ),
                                    ),
                                  ),
                                ),
                                // Clock safe-area preview stays OUTSIDE RepaintBoundary
                                // so exported PNG wallpapers NEVER burn in "09:41"!
                                if (_showClockSafeArea)
                                  Positioned.fill(
                                    child: IgnorePointer(
                                      child: Align(
                                        alignment: const Alignment(0, -0.82),
                                        child: Text(
                                          '09:41',
                                          style: JotlookTypography.numeric(
                                            inkColor.withValues(alpha: 0.24),
                                            size: 36,
                                            weight: FontWeight.w700,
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
                      ),
                    ),
                    const SizedBox(height: JotlookSpacing.s16),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (var idx = 0;
                              idx < LivingWallpaperTemplate.values.length;
                              idx++)
                            () {
                              final t = LivingWallpaperTemplate.values[idx];
                              final sel = _template == t;
                              return Padding(
                                padding: EdgeInsets.only(
                                  right: idx <
                                          LivingWallpaperTemplate
                                                  .values.length -
                                              1
                                      ? 8
                                      : 0,
                                ),
                                child: GestureDetector(
                                  onTap: () => setState(() => _template = t),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: sel
                                          ? tokens.brandAccent
                                              .withValues(alpha: 0.16)
                                          : tokens.surface,
                                      borderRadius: JotlookRadius.brFull,
                                      border: Border.all(
                                        color: sel
                                            ? tokens.brandAccent
                                            : tokens.hairline,
                                        width: 0.85,
                                      ),
                                    ),
                                    child: Text(
                                      _label(t, isVi),
                                      style: JotlookTypography.caption(
                                        sel
                                            ? tokens.brandAccent
                                            : tokens.textSecondary,
                                      ).copyWith(
                                        fontWeight: sel
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }(),
                        ],
                      ),
                    ),
                    const SizedBox(height: JotlookSpacing.s12),
                    JotlookSurfaceCard(
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  isVi
                                      ? 'Chừa vùng an toàn cho Đồng hồ'
                                      : 'Clock Safe Area Guide',
                                  style: JotlookTypography.caption(
                                    tokens.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              JotlookSwitch(
                                value: _showClockSafeArea,
                                onChanged: (v) =>
                                    setState(() => _showClockSafeArea = v),
                              ),
                            ],
                          ),
                          Slider(
                            value: _dropScale,
                            min: 0.7,
                            max: 1.3,
                            activeColor: tokens.brandAccent,
                            onChanged: (v) => setState(() => _dropScale = v),
                          ),
                          Text(
                            isVi
                                ? 'Lưu ý: Hình nền đã lưu vào Thư viện sẽ tồn tại ngoài phạm vi khóa của ứng dụng. Không bao giờ đưa ảnh niêm phong hay GPS vào hình nền.'
                                : 'Note: Saved wallpapers live outside app lock protection. Sealed items and GPS are strictly excluded.',
                            style: JotlookTypography.caption(tokens.textMuted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: JotlookSpacing.s16),
                    Row(
                      children: [
                        Expanded(
                          child: JotlookButton(
                            label: isVi ? 'Lưu Thư viện' : 'Save PNG',
                            icon: LucideIcons.download,
                            loading: _busy,
                            onPressed: _busy
                                ? null
                                : () async {
                                    setState(() => _busy = true);
                                    try {
                                      final f = await _renderPng();
                                      if (f != null) {
                                        await Gal.putImage(
                                          f.path,
                                          album: 'Jotlook Wallpaper',
                                        );
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                isVi
                                                    ? 'Đã lưu hình nền vào Thư viện ảnh.'
                                                    : 'Wallpaper saved to Gallery.',
                                              ),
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
                        const SizedBox(width: 10),
                        Expanded(
                          child: JotlookButton(
                            label: isVi ? 'Chia sẻ' : 'Share',
                            icon: LucideIcons.share2,
                            variant: JotlookButtonVariant.secondary,
                            onPressed: _busy
                                ? null
                                : () async {
                                    setState(() => _busy = true);
                                    try {
                                      final f = await _renderPng();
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

  Widget _buildWallpaperBody(
    List<Moment> pool,
    List<Color> palette,
    Color inkColor,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final maxH = constraints.maxHeight;
        final s = _dropScale.clamp(0.75, 1.25);

        if (pool.isEmpty) {
          return Center(
            child: Wrap(
              spacing: 8 * s,
              runSpacing: 8 * s,
              alignment: WrapAlignment.center,
              children: List.generate(
                12,
                (i) => Container(
                  width: 16 * s,
                  height: 16 * s,
                  decoration: BoxDecoration(
                    color: palette[i % palette.length],
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          );
        }

        switch (_template) {
          case LivingWallpaperTemplate.drops365:
            // Compact 15x24 = 360+ micro memory drops fitting cleanly with zero overflow
            const cols = 15;
            const rows = 24;
            final dot = ((maxW - (cols - 1) * 3) / cols).clamp(4.0, 9.0);
            return Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(rows, (r) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: List.generate(cols, (c) {
                          final idx = r * cols + c;
                          final col = idx < pool.length
                              ? Color(pool[idx].dominantColor ?? 0xFF8A8882)
                              : palette[idx % palette.length]
                                  .withValues(alpha: 0.28);
                          return Container(
                            width: dot,
                            height: dot,
                            margin: const EdgeInsets.only(right: 3),
                            decoration: BoxDecoration(
                              color: col,
                              shape: BoxShape.circle,
                            ),
                          );
                        }),
                      ),
                    );
                  }),
                ),
              ),
            );

          case LivingWallpaperTemplate.lifeInColors:
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(8, (i) {
                  final col = palette[i % palette.length];
                  return Container(
                    height: (maxH / 12) * s.clamp(0.8, 1.08),
                    margin: const EdgeInsets.symmetric(vertical: 2),
                    decoration: BoxDecoration(
                      color: col.withValues(alpha: 0.85),
                      borderRadius: JotlookRadius.brFull,
                    ),
                  );
                }),
              ),
            );

          case LivingWallpaperTemplate.weeklyColorPalette:
            return Center(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: List.generate(7, (i) {
                  final col = palette[i % palette.length];
                  final h = (maxH * (0.35 + (i % 4) * 0.12))
                      .clamp(48.0, maxH * 0.78);
                  return Container(
                    width: (maxW / 10).clamp(10.0, 18.0) * s.clamp(0.85, 1.1),
                    height: h,
                    decoration: BoxDecoration(
                      color: col,
                      borderRadius: JotlookRadius.brFull,
                    ),
                  );
                }),
              ),
            );

          case LivingWallpaperTemplate.minimalColorGradient:
            return Center(
              child: Container(
                width: (maxW * 0.42 * s).clamp(48.0, maxW * 0.72),
                height: (maxW * 0.42 * s).clamp(48.0, maxW * 0.72),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      palette.first.withValues(alpha: 0.78),
                      palette.first.withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            );

          case LivingWallpaperTemplate.singleOrganicDrop:
            final m = pool.first;
            final sz = (maxW * 0.78 * s).clamp(96.0, maxW * 0.94);
            return Center(
              child: SizedBox(
                width: sz,
                height: sz,
                child: ClipPath(
                  clipper: OrganicBlobClipper(
                    m.effectiveMemoryDna.effectiveBlobSpec,
                  ),
                  child: RelativeImage(
                    relativePath: m.imagePath,
                    cacheWidth: 512,
                  ),
                ),
              ),
            );

          case LivingWallpaperTemplate.memoryOcean:
            final drops = pool.take(7).toList();
            return Stack(
              children: [
                for (var i = 0; i < drops.length; i++)
                  Positioned(
                    left: ((i * 53) % 70) / 100.0 * (maxW - 58),
                    top: ((i * 61) % 78) / 100.0 * (maxH - 58),
                    child: SizedBox(
                      width: (44 + (i % 3) * 10) * s.clamp(0.8, 1.15),
                      height: (44 + (i % 3) * 10) * s.clamp(0.8, 1.15),
                      child: ClipPath(
                        clipper: OrganicBlobClipper(
                          drops[i].effectiveMemoryDna.effectiveBlobSpec,
                        ),
                        child: RelativeImage(
                          relativePath: drops[i].thumbPath,
                          cacheWidth: 200,
                        ),
                      ),
                    ),
                  ),
              ],
            );

          case LivingWallpaperTemplate.monthlyPhotoCalendar:
            final days = pool.take(12).toList();
            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${DateTime.now().month.toString().padLeft(2, '0')} · ${DateTime.now().year}',
                  style: JotlookTypography.numeric(
                    inkColor.withValues(alpha: 0.65),
                    size: 11,
                    weight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: GridView.builder(
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4,
                      mainAxisSpacing: 5,
                      crossAxisSpacing: 5,
                    ),
                    itemCount: days.length,
                    itemBuilder: (_, idx) {
                      final m = days[idx];
                      return ClipPath(
                        clipper: OrganicBlobClipper(
                          m.effectiveMemoryDna.effectiveBlobSpec,
                        ),
                        child: RelativeImage(
                          relativePath: m.thumbPath,
                          cacheWidth: 160,
                        ),
                      );
                    },
                  ),
                ),
              ],
            );

          case LivingWallpaperTemplate.favoriteMemories:
            final favs = pool.where((m) => m.isFavorite).toList();
            final list = (favs.isNotEmpty ? favs : pool).take(4).toList();
            return Center(
              child: GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                ),
                itemCount: list.length,
                itemBuilder: (_, idx) {
                  final m = list[idx];
                  return ClipPath(
                    clipper: OrganicBlobClipper(
                      m.effectiveMemoryDna.effectiveBlobSpec,
                    ),
                    child: RelativeImage(
                      relativePath: m.thumbPath,
                      cacheWidth: 260,
                    ),
                  );
                },
              ),
            );

          case LivingWallpaperTemplate.memoryChainWallpaper:
            final chainItems = pool.take(4).toList();
            return Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (var i = 0; i < chainItems.length; i++) ...[
                  SizedBox(
                    width: (54 * s).clamp(42.0, 68.0),
                    height: (54 * s).clamp(42.0, 68.0),
                    child: ClipPath(
                      clipper: OrganicBlobClipper(
                        chainItems[i].effectiveMemoryDna.effectiveBlobSpec,
                      ),
                      child: RelativeImage(
                        relativePath: chainItems[i].thumbPath,
                        cacheWidth: 200,
                      ),
                    ),
                  ),
                  if (i < chainItems.length - 1)
                    Container(
                      width: 1.5,
                      height: 10,
                      color: inkColor.withValues(alpha: 0.28),
                    ),
                ],
              ],
            );

          case LivingWallpaperTemplate.photoMosaic:
            final mosaic = pool.take(9).toList();
            return GridView.builder(
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
              ),
              itemCount: mosaic.length,
              itemBuilder: (_, idx) {
                final m = mosaic[idx];
                return ClipRRect(
                  borderRadius: JotlookRadius.brSm,
                  child: RelativeImage(
                    relativePath: m.thumbPath,
                    cacheWidth: 200,
                  ),
                );
              },
            );
        }
      },
    );
  }
}
