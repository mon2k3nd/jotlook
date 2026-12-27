import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/dna/memory_dna_engine.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/security/memory_access_policy.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../data/models/moment.dart';
import '../../services/local_intelligence_service.dart';
import '../../services/media_storage_service.dart';
import '../../services/pdf_memory_book_service.dart';
import '../../state/app_providers.dart';
import '../calendar/day_timeline_screen.dart';

/// V2 Section 15 & T33 — On-Device Intelligence Studio:
/// 100% local pure-Dart image analysis (0 cloud AI, 0 network calls, 0 auto-delete):
/// - Cancellable library scan (skips sealed/trashed moments)
/// - Blur Detection warnings (user decides whether to keep or move to 30d Trash)
/// - Duplicate / near-duplicate clustering via 64-bit dHash
/// - Smart Cover suggestions (never overwrites explicit manual covers)
/// - Smart Recap diverse curation -> instant PDF export
/// - 1-tap Clear Local Analysis Data
class LocalIntelligenceScreen extends ConsumerStatefulWidget {
  const LocalIntelligenceScreen({super.key});

  @override
  ConsumerState<LocalIntelligenceScreen> createState() =>
      _LocalIntelligenceScreenState();
}

class _LocalIntelligenceScreenState
    extends ConsumerState<LocalIntelligenceScreen> {
  bool _scanning = false;
  bool _cancelRequested = false;
  int _scannedCount = 0;
  int _scanTotal = 0;
  bool _exporting = false;

  Future<void> _scanUnlockedLibrary(List<Moment> visible, bool isVi) async {
    if (_scanning) return;
    final pending = visible
        .where((m) => m.blurScore == null || m.perceptualHash == null)
        .toList();
    if (pending.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isVi
                ? 'Toàn bộ kỷ niệm hợp lệ đã được phân tích cục bộ.'
                : 'All eligible unlocked memories are already analyzed.',
          ),
        ),
      );
      return;
    }

    setState(() {
      _scanning = true;
      _cancelRequested = false;
      _scannedCount = 0;
      _scanTotal = pending.length;
    });

    try {
      final docs = await MediaStorageService.instance.getDocsDir();
      final repo = ref.read(momentRepositoryProvider);
      for (final m in pending) {
        if (_cancelRequested || !mounted) break;
        final fullPath = p.joinAll([docs.path, ...m.imagePath.split('/')]);
        final analysis = await LocalIntelligenceService.analyzeFile(fullPath);
        if (analysis != null) {
          final dna = MemoryDnaEngine.generate(
            stableMemoryId: m.id,
            captureTimestampUtcMs: m.createdAt,
            dominantColor: m.dominantColor,
            brightness: analysis.brightness,
            contrast: analysis.contrastScore,
            saturation: analysis.saturation,
            audioRms: m.audioRms,
            audioSpectralCentroid: m.audioCentroid,
            motionIntensity: m.hasVideo ? 0.55 : 0.0,
            userMoodLevel: m.moodLevel,
            focalX: m.focalX,
            focalY: m.focalY,
            frozenBaseBlob: m.effectiveBlobSpec,
          );
          await repo.updateMoment(
            m.copyWith(
              dnaJson: dna.toJsonString(),
              blurScore: analysis.blurVariance,
              perceptualHash: analysis.perceptualHash64,
              updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
            ),
          );
        }
        if (mounted) setState(() => _scannedCount++);
      }
      await ref.read(momentsControllerProvider.notifier).reload();
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _exportSmartRecapPdf(List<Moment> curated, bool isVi) async {
    if (_exporting || curated.isEmpty) return;
    setState(() => _exporting = true);
    try {
      final pdf = await PdfMemoryBookService.instance.generateMemoryBookPdf(
        title: isVi ? 'Smart Recap — Jotlook' : 'Jotlook Smart Recap',
        subtitle: isVi
            ? 'Tuyển chọn thông minh trên thiết bị (loại ảnh trùng, dàn trải thời gian)'
            : 'Curated on-device (deduped bursts, evenly spread across time)',
        moments: curated,
        accessContext: MemoryAccessContext(isAppLocked: false),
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

    final ctx = MemoryAccessContext(isAppLocked: false);
    final all = ref.watch(momentsControllerProvider).value ?? const [];
    final visible = MemoryAccessPolicy.filterVisible(all, ctx);
    final analyzedCount = visible
        .where((m) => m.blurScore != null && m.perceptualHash != null)
        .length;
    final blurry = visible
        .where((m) => m.blurScore != null && m.blurScore! < 45.0)
        .toList();
    final duplicateClusters = LocalIntelligenceService.findDuplicateClusters(
      moments: visible,
      accessContext: ctx,
    );
    final smartRecap = LocalIntelligenceService.curateSmartRecap(
      candidates: visible,
      accessContext: ctx,
      targetCount: 12,
    );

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
                isVi
                    ? 'Tìm ảnh trùng và ảnh mờ'
                    : 'Duplicate & Blurry Photos',
                style: JotlookTypography.title(tokens.textPrimary)
                    .copyWith(fontSize: 16),
              ),
            ),
            JotlookHairlineProgress(active: _scanning || _exporting),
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
                    JotlookSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isVi
                                ? 'Đã kiểm tra $analyzedCount / ${visible.length} ảnh. Ảnh đang khóa và ảnh trong thùng rác được bỏ qua.'
                                : 'Checked $analyzedCount / ${visible.length} photos. Locked and trashed items are skipped.',
                            style: JotlookTypography.caption(
                              tokens.textSecondary,
                            ),
                          ),
                          if (_scanning) ...[
                            const SizedBox(height: 10),
                            LinearProgressIndicator(
                              value: _scanTotal > 0
                                  ? _scannedCount / _scanTotal
                                  : null,
                              color: tokens.brandAccent,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '$_scannedCount / $_scanTotal',
                              style: JotlookTypography.numeric(
                                tokens.textMuted,
                                size: 11.5,
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              JotlookButton(
                                label: _scanning
                                    ? (isVi ? 'Hủy quét' : 'Cancel Scan')
                                    : (isVi
                                        ? 'Quét ảnh cục bộ'
                                        : 'Scan Library Offline'),
                                icon: _scanning
                                    ? LucideIcons.square
                                    : LucideIcons.scanSearch,
                                size: JotlookButtonSize.sm,
                                onPressed: () {
                                  if (_scanning) {
                                    setState(() => _cancelRequested = true);
                                  } else {
                                    _scanUnlockedLibrary(visible, isVi);
                                  }
                                },
                              ),
                              JotlookButton(
                                label: isVi
                                    ? 'Xóa dữ liệu phân tích'
                                    : 'Clear Index',
                                icon: LucideIcons.trash2,
                                size: JotlookButtonSize.sm,
                                variant: JotlookButtonVariant.secondary,
                                onPressed: _scanning
                                    ? null
                                    : () async {
                                        await ref
                                            .read(
                                              momentsControllerProvider
                                                  .notifier,
                                            )
                                            .clearLocalAnalysisMetadata();
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                isVi
                                                    ? 'Đã xóa sạch chỉ mục phân tích cục bộ (ảnh gốc giữ nguyên).'
                                                    : 'Local analysis index cleared (originals untouched).',
                                              ),
                                            ),
                                          );
                                        }
                                      },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: JotlookSpacing.s20),

                    // 1. Smart Recap Curation
                    Text(
                      (isVi ? 'Smart Recap (Tuyển chọn đa dạng)' : 'Smart Recap')
                          .toUpperCase(),
                      style: JotlookTypography.label(tokens.textMuted)
                          .copyWith(fontSize: 11, letterSpacing: 0.9),
                    ),
                    const SizedBox(height: 8),
                    JotlookSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isVi
                                ? 'Tự động chọn ${smartRecap.length} khoảnh khắc nổi bật dàn đều theo thời gian, tránh ảnh chụp liên tiếp giống nhau.'
                                : 'Automatically curated ${smartRecap.length} diverse moments spread across time without burst duplicates.',
                            style: JotlookTypography.caption(
                              tokens.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          JotlookButton(
                            label: isVi
                                ? 'Xuất Smart Recap PDF'
                                : 'Export Smart Recap PDF',
                            icon: LucideIcons.bookOpen,
                            size: JotlookButtonSize.sm,
                            fullWidth: true,
                            loading: _exporting,
                            onPressed: (smartRecap.isEmpty || _exporting)
                                ? null
                                : () => _exportSmartRecapPdf(smartRecap, isVi),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: JotlookSpacing.s20),

                    // 2. Duplicate Clusters (dHash)
                    Text(
                      (isVi
                              ? 'Ảnh gần giống (${duplicateClusters.length} nhóm)'
                              : 'Near-Duplicates (${duplicateClusters.length} groups)')
                          .toUpperCase(),
                      style: JotlookTypography.label(tokens.textMuted)
                          .copyWith(fontSize: 11, letterSpacing: 0.9),
                    ),
                    const SizedBox(height: 8),
                    if (duplicateClusters.isEmpty)
                      JotlookSurfaceCard(
                        child: Text(
                          isVi
                              ? 'Không phát hiện nhóm ảnh trùng nào (hoặc nhấn "Quét ảnh cục bộ" để kiểm tra).'
                              : 'No near-duplicate groups found yet.',
                          style: JotlookTypography.caption(tokens.textSecondary),
                        ),
                      )
                    else
                      for (final cluster in duplicateClusters)
                        JotlookSurfaceCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isVi
                                    ? 'Nhóm ${cluster.moments.length} ảnh gần giống · Đề xuất giữ ảnh nét nhất'
                                    : '${cluster.moments.length} similar shots · Sharpest recommended',
                                style: JotlookTypography.caption(
                                  tokens.textPrimary,
                                ).copyWith(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 74,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: cluster.moments.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(width: 8),
                                  itemBuilder: (_, idx) {
                                    final m = cluster.moments[idx];
                                    final isKeeper =
                                        m.id == cluster.recommendedKeeperId;
                                    return Container(
                                      width: 72,
                                      decoration: BoxDecoration(
                                        borderRadius: JotlookRadius.brMd,
                                        border: Border.all(
                                          color: isKeeper
                                              ? tokens.success
                                              : tokens.hairline,
                                          width: isKeeper ? 2 : 0.8,
                                        ),
                                      ),
                                      child: ClipRRect(
                                        borderRadius: JotlookRadius.brMd,
                                        child: RelativeImage(
                                          relativePath: m.thumbPath,
                                          cacheWidth: 160,
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(height: 10),
                              JotlookButton(
                                label: isVi
                                    ? 'Giữ ảnh nét nhất · Chuyển ${cluster.moments.length - 1} ảnh trùng vào Thùng rác'
                                    : 'Keep Sharpest · Move ${cluster.moments.length - 1} to Trash',
                                size: JotlookButtonSize.sm,
                                variant: JotlookButtonVariant.secondary,
                                fullWidth: true,
                                onPressed: () async {
                                  HapticFeedback.lightImpact();
                                  for (final m in cluster.moments) {
                                    if (m.id == cluster.recommendedKeeperId) {
                                      continue;
                                    }
                                    await ref
                                        .read(momentsControllerProvider.notifier)
                                        .deleteMoment(m, deleteFiles: false);
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                    const SizedBox(height: JotlookSpacing.s20),

                    // 3. Blur Detection Warnings (Never auto-deletes!)
                    Text(
                      (isVi
                              ? 'Cảnh báo ảnh có thể bị mờ (${blurry.length})'
                              : 'Possible Blurry Shots (${blurry.length})')
                          .toUpperCase(),
                      style: JotlookTypography.label(tokens.textMuted)
                          .copyWith(fontSize: 11, letterSpacing: 0.9),
                    ),
                    const SizedBox(height: 8),
                    if (blurry.isEmpty)
                      JotlookSurfaceCard(
                        child: Text(
                          isVi
                              ? 'Chưa phát hiện ảnh bị mờ nào. Jotlook không bao giờ tự động xóa ảnh của bạn.'
                              : 'No blurry frames flagged. Jotlook never auto-deletes your photos.',
                          style: JotlookTypography.caption(tokens.textSecondary),
                        ),
                      )
                    else
                      for (final m in blurry.take(12))
                        JotlookSurfaceCard(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(10),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: JotlookRadius.brSm,
                                child: SizedBox(
                                  width: 48,
                                  height: 48,
                                  child: RelativeImage(
                                    relativePath: m.thumbPath,
                                    cacheWidth: 140,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      m.caption.isNotEmpty
                                          ? m.caption
                                          : m.localDate,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: JotlookTypography.body(
                                        tokens.textPrimary,
                                      ).copyWith(fontSize: 13.5),
                                    ),
                                    Text(
                                      '${isVi ? "Độ nét" : "Sharpness"}: ${m.blurScore?.toStringAsFixed(1) ?? "—"}',
                                      style: JotlookTypography.numeric(
                                        tokens.warning,
                                        size: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              StrokeIconButton(
                                icon: LucideIcons.eye,
                                size: 17,
                                tooltip: isVi ? 'Xem' : 'View',
                                onTap: () => Navigator.of(context).push(
                                  JotlookPageRoute(
                                    direction: JotlookSlideDirection.fromRight,
                                    builder: (_) => DayTimelineScreen(
                                      initialLocalDate: m.localDate,
                                    ),
                                  ),
                                ),
                              ),
                              StrokeIconButton(
                                icon: LucideIcons.trash2,
                                size: 17,
                                color: tokens.error,
                                tooltip: isVi ? 'Chuyển Thùng rác' : 'Trash',
                                onTap: () => ref
                                    .read(momentsControllerProvider.notifier)
                                    .deleteMoment(m, deleteFiles: false),
                              ),
                            ],
                          ),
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
}
