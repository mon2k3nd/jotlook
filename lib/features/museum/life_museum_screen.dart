import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/security/memory_access_policy.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/geo_math.dart';
import '../../core/utils/organic_blob.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../data/models/moment.dart';
import '../../services/pdf_memory_book_service.dart';
import '../../state/app_providers.dart';
import '../calendar/day_timeline_screen.dart';
import '../recap/time_capsule_vault_screen.dart';

enum MuseumGalleryRoom {
  year,
  month,
  color,
  sound,
  travel,
  favorite,
  firstMoments,
  timeCapsule,
}

enum MuseumTourMode {
  guided,
  chronological,
  colorJourney,
  soundJourney,
  favoriteJourney,
  randomJourney,
}

/// V2 Section 14 & T32 — Life Museum ("Bảo tàng Cuộc đời"):
/// Calm editorial 2D exhibition across rooms & journeys with lazy ListView
/// loading, policy-filtered stats (never counts locked items in sensitive
/// totals), and 1-tap Memory Book PDF export!
class LifeMuseumScreen extends ConsumerStatefulWidget {
  const LifeMuseumScreen({super.key});

  @override
  ConsumerState<LifeMuseumScreen> createState() => _LifeMuseumScreenState();
}

class _LifeMuseumScreenState extends ConsumerState<LifeMuseumScreen> {
  MuseumGalleryRoom _room = MuseumGalleryRoom.year;
  MuseumTourMode _tour = MuseumTourMode.guided;
  int _randomSeed = 42;
  bool _exporting = false;

  String _roomLabel(MuseumGalleryRoom r, bool isVi) => switch (r) {
        MuseumGalleryRoom.year => isVi ? 'Phòng Năm' : 'Year Hall',
        MuseumGalleryRoom.month => isVi ? 'Phòng Tháng' : 'Month Wing',
        MuseumGalleryRoom.color => isVi ? 'Phòng Sắc màu' : 'Color Hall',
        MuseumGalleryRoom.sound => isVi ? 'Phòng Âm thanh' : 'Sound Hall',
        MuseumGalleryRoom.travel => isVi ? 'Phòng Hành trình' : 'Travel Hall',
        MuseumGalleryRoom.favorite => isVi ? 'Yêu thích' : 'Favorites',
        MuseumGalleryRoom.firstMoments => isVi ? 'Lần đầu' : 'Firsts',
        MuseumGalleryRoom.timeCapsule => isVi ? 'Hộp Thời Gian' : 'Capsules',
      };

  String _tourLabel(MuseumTourMode t, bool isVi) => switch (t) {
        MuseumTourMode.guided => isVi ? 'Dẫn chuyện' : 'Guided',
        MuseumTourMode.chronological => isVi ? 'Theo thời gian' : 'Chrono',
        MuseumTourMode.colorJourney => isVi ? 'Sắc màu' : 'Color',
        MuseumTourMode.soundJourney => isVi ? 'Âm thanh' : 'Sound',
        MuseumTourMode.favoriteJourney => isVi ? 'Yêu thích' : 'Favorites',
        MuseumTourMode.randomJourney => isVi ? 'Ngẫu nhiên' : 'Random',
      };

  List<Moment> _curate(List<Moment> visible) {
    final base = switch (_room) {
      MuseumGalleryRoom.year => visible,
      MuseumGalleryRoom.month => visible,
      MuseumGalleryRoom.color => List<Moment>.from(visible)
        ..sort((a, b) => (a.dominantColor ?? 0).compareTo(b.dominantColor ?? 0)),
      MuseumGalleryRoom.sound => visible.where((m) => m.hasAudio).toList(),
      MuseumGalleryRoom.travel =>
        visible.where((m) => m.hasVisibleCoordinates).toList(),
      MuseumGalleryRoom.favorite =>
        visible.where((m) => m.isFavorite).toList(),
      MuseumGalleryRoom.firstMoments => () {
          final sorted = List<Moment>.from(visible)
            ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
          final seenMonths = <String>{};
          final out = <Moment>[];
          for (final m in sorted) {
            final ym = m.localDate.length >= 7
                ? m.localDate.substring(0, 7)
                : m.localDate;
            if (seenMonths.add(ym)) out.add(m);
          }
          return out;
        }(),
      MuseumGalleryRoom.timeCapsule => const <Moment>[],
    };

    final ordered = List<Moment>.from(base);
    switch (_tour) {
      case MuseumTourMode.guided:
        // Guided curates favorites & captioned stories first, then newest
        ordered.sort((a, b) {
          final sa = (a.isFavorite ? 2 : 0) + (a.caption.isNotEmpty ? 1 : 0);
          final sb = (b.isFavorite ? 2 : 0) + (b.caption.isNotEmpty ? 1 : 0);
          if (sa != sb) return sb.compareTo(sa);
          return b.createdAt.compareTo(a.createdAt);
        });
      case MuseumTourMode.chronological:
        ordered.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      case MuseumTourMode.colorJourney:
        ordered.sort(
          (a, b) => (a.dominantColor ?? 0).compareTo(b.dominantColor ?? 0),
        );
      case MuseumTourMode.soundJourney:
        ordered.sort(
          (a, b) => (b.hasAudio ? 1 : 0).compareTo(a.hasAudio ? 1 : 0),
        );
      case MuseumTourMode.favoriteJourney:
        ordered.sort(
          (a, b) => (b.isFavorite ? 1 : 0).compareTo(a.isFavorite ? 1 : 0),
        );
      case MuseumTourMode.randomJourney:
        ordered.shuffle(math.Random(_randomSeed));
    }
    return ordered;
  }

  Future<void> _exportMuseumBook(List<Moment> exhibits, bool isVi) async {
    if (_exporting || exhibits.isEmpty) return;
    setState(() => _exporting = true);
    try {
      final pdf = await PdfMemoryBookService.instance.generateMemoryBookPdf(
        title: isVi ? 'Bảo tàng Cuộc đời — Jotlook' : 'Jotlook Life Museum',
        subtitle: _roomLabel(_room, isVi),
        moments: exhibits,
        accessContext: MemoryAccessContext(isAppLocked: false),
        theme: MemoryBookTheme.editorial,
        isVi: isVi,
      );
      await SharePlus.instance.share(ShareParams(files: [XFile(pdf.path)]));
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

    final all = ref.watch(momentsControllerProvider).value ?? const [];
    final visible = MemoryAccessPolicy.filterVisible(
      all,
      MemoryAccessContext(isAppLocked: false),
    )..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final exhibits = _curate(visible);

    final uniqueDays = visible.map((m) => m.localDate).toSet().length;
    final soundCount = visible.where((m) => m.hasAudio).length;
    final videoCount = visible.where((m) => m.hasVideo).length;
    final geoPts = [
      for (final m in visible)
        if (m.hasVisibleCoordinates) GeoPointSimple(m.lat!, m.lng!),
    ];
    final uniquePlaces = computeGeoStats(geoPts).uniquePlacesCount;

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
                isVi ? 'Bảo tàng Cuộc đời' : 'Life Museum',
                style: JotlookTypography.title(tokens.textPrimary)
                    .copyWith(fontSize: 16),
              ),
              right: StrokeIconButton(
                icon: LucideIcons.bookOpen,
                tooltip: isVi ? 'Xuất sách PDF' : 'Export Museum PDF',
                onTap: exhibits.isEmpty
                    ? null
                    : () => _exportMuseumBook(exhibits, isVi),
              ),
            ),
            JotlookHairlineProgress(active: _exporting),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  for (var idx = 0; idx < MuseumGalleryRoom.values.length; idx++)
                    () {
                      final r = MuseumGalleryRoom.values[idx];
                      final sel = _room == r;
                      return Padding(
                        padding: EdgeInsets.only(
                          right: idx < MuseumGalleryRoom.values.length - 1 ? 8 : 0,
                        ),
                        child: GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            if (r == MuseumGalleryRoom.timeCapsule) {
                              Navigator.of(context).push(
                                JotlookPageRoute(
                                  direction: JotlookSlideDirection.fromRight,
                                  builder: (_) =>
                                      const TimeCapsuleVaultScreen(),
                                ),
                              );
                              return;
                            }
                            setState(() => _room = r);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: sel
                                  ? tokens.brandAccent.withValues(alpha: 0.16)
                                  : tokens.surface,
                              borderRadius: JotlookRadius.brFull,
                              border: Border.all(
                                color: sel ? tokens.brandAccent : tokens.hairline,
                                width: 0.85,
                              ),
                            ),
                            child: Text(
                              _roomLabel(r, isVi),
                              style: JotlookTypography.caption(
                                sel ? tokens.brandAccent : tokens.textSecondary,
                              ).copyWith(
                                fontWeight:
                                    sel ? FontWeight.w600 : FontWeight.w400,
                              ),
                            ),
                          ),
                        ),
                      );
                    }(),
                ],
              ),
            ),
            Divider(height: 1, thickness: 0.75, color: tokens.hairline),
            Expanded(
              child: JotlookResponsiveBody(
                child: visible.isEmpty
                    ? JotlookEmptyState(
                        icon: LucideIcons.landmark,
                        title: isVi
                            ? 'Bảo tàng đang mở cửa đón tác phẩm đầu tiên'
                            : 'Your Life Museum awaits its first work',
                        subtitle: isVi
                            ? 'Mỗi năm là một phòng trưng bày, mỗi khoảnh khắc là một tác phẩm độc bản. Chỉ thống kê nội dung không bị khóa.'
                            : 'Each year becomes a gallery hall. Sealed or deleted items are strictly excluded.',
                      )
                    : ListView.builder(
                        physics: const BouncingScrollPhysics(
                          parent: AlwaysScrollableScrollPhysics(),
                        ),
                        padding: EdgeInsets.fromLTRB(
                          layout.horizontalPadding,
                          JotlookSpacing.s16,
                          layout.horizontalPadding,
                          JotlookSpacing.s40,
                        ),
                        itemCount: exhibits.isEmpty ? 2 : exhibits.length + 1,
                        itemBuilder: (_, idx) {
                          if (idx == 0) {
                            return JotlookSurfaceCard(
                              margin: const EdgeInsets.only(
                                bottom: JotlookSpacing.s16,
                              ),
                              highlighted: true,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      JotlookBadge(
                                        icon: LucideIcons.landmark,
                                        label: _roomLabel(_room, isVi),
                                        tone: JotlookBadgeTone.brand,
                                      ),
                                      JotlookButton(
                                        label: isVi
                                            ? 'Hành trình: ${_tourLabel(_tour, isVi)}'
                                            : 'Tour: ${_tourLabel(_tour, isVi)}',
                                        size: JotlookButtonSize.sm,
                                        variant: JotlookButtonVariant.ghost,
                                        onPressed: () {
                                          const allTours =
                                              MuseumTourMode.values;
                                          setState(() {
                                            _tour = allTours[
                                                (allTours.indexOf(_tour) + 1) %
                                                    allTours.length];
                                            _randomSeed++;
                                          });
                                        },
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    isVi
                                        ? '$uniqueDays ngày · ${visible.length} tác phẩm · $soundCount âm thanh · $videoCount LIVE · $uniquePlaces địa điểm'
                                        : '$uniqueDays days · ${visible.length} works · $soundCount sounds · $videoCount LIVE · $uniquePlaces places',
                                    style: JotlookTypography.numeric(
                                      tokens.textPrimary,
                                      size: 13,
                                      weight: FontWeight.w500,
                                    ),
                                  ),
                                  if (visible.isNotEmpty) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      '${visible.first.localDate}  →  ${visible.last.localDate}',
                                      style: JotlookTypography.numeric(
                                        tokens.textMuted,
                                        size: 11.5,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          }

                          if (exhibits.isEmpty) {
                            return JotlookEmptyState(
                              icon: _room == MuseumGalleryRoom.timeCapsule
                                  ? LucideIcons.lock
                                  : LucideIcons.landmark,
                              title: _room == MuseumGalleryRoom.timeCapsule
                                  ? (isVi
                                      ? 'Các Hộp Thời Gian đang niêm phong an toàn'
                                      : 'Time Capsules stay safely sealed')
                                  : (isVi
                                      ? 'Chưa có tác phẩm trong phòng này'
                                      : 'No exhibits in this gallery room yet'),
                              subtitle: _room == MuseumGalleryRoom.timeCapsule
                                  ? (isVi
                                      ? 'Bảo tàng tuyệt đối không hé lộ nội dung đang khóa. Mở Hộp Thời Gian khi đến ngày hẹn.'
                                      : 'Life Museum never previews sealed capsules. Open Time Capsule Vault when ready.')
                                  : (isVi
                                      ? 'Thử chọn phòng trưng bày khác hoặc lưu thêm khoảnh khắc phù hợp.'
                                      : 'Try another gallery hall or capture more moments.'),
                            );
                          }

                          final m = exhibits[idx - 1];
                          final prev = idx > 1 ? exhibits[idx - 2] : null;
                          String? hallHeader;
                          if (_room == MuseumGalleryRoom.year &&
                              m.localDate.length >= 4) {
                            final yr = m.localDate.substring(0, 4);
                            final prevYr = prev != null &&
                                    prev.localDate.length >= 4
                                ? prev.localDate.substring(0, 4)
                                : null;
                            if (yr != prevYr) {
                              hallHeader = isVi ? 'PHÒNG NĂM $yr' : 'YEAR $yr';
                            }
                          } else if (_room == MuseumGalleryRoom.month &&
                              m.localDate.length >= 7) {
                            final ym = m.localDate.substring(0, 7);
                            final prevYm = prev != null &&
                                    prev.localDate.length >= 7
                                ? prev.localDate.substring(0, 7)
                                : null;
                            if (ym != prevYm) {
                              hallHeader =
                                  isVi ? 'KHU VỰC THÁNG $ym' : 'MONTH $ym';
                            }
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (hallHeader != null)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: JotlookSpacing.s8,
                                    bottom: JotlookSpacing.s8,
                                  ),
                                  child: Text(
                                    hallHeader,
                                    style: JotlookTypography.label(
                                      tokens.textMuted,
                                    ).copyWith(letterSpacing: 1.0),
                                  ),
                                ),
                              GestureDetector(
                            onTap: () => Navigator.of(context).push(
                              JotlookPageRoute(
                                direction: JotlookSlideDirection.fromRight,
                                builder: (_) => DayTimelineScreen(
                                  initialLocalDate: m.localDate,
                                ),
                              ),
                            ),
                            child: JotlookSurfaceCard(
                              margin: const EdgeInsets.only(
                                bottom: JotlookSpacing.s16,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '#${idx.toString().padLeft(2, '0')} · ${m.localDate}',
                                        style: JotlookTypography.numeric(
                                          tokens.brandAccent,
                                          size: 12,
                                          weight: FontWeight.w600,
                                        ),
                                      ),
                                      Container(
                                        width: 12,
                                        height: 12,
                                        decoration: BoxDecoration(
                                          color: Color(
                                            m.dominantColor ?? 0xFF8A8882,
                                          ),
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Center(
                                    child: SizedBox(
                                      width: 220,
                                      height: 220,
                                      child: ClipPath(
                                        clipper: OrganicBlobClipper(
                                          m.effectiveMemoryDna.effectiveBlobSpec,
                                        ),
                                        child: RelativeImage(
                                          relativePath: m.thumbPath,
                                          cacheWidth: 480,
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (m.caption.trim().isNotEmpty) ...[
                                    const SizedBox(height: 12),
                                    Text(
                                      m.caption.trim(),
                                      style: JotlookTypography.body(
                                        tokens.textPrimary,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                            ],
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
