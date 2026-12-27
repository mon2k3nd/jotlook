import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/security/memory_access_policy.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../data/models/moment.dart';
import '../../data/repositories/chain_fusion_repository.dart';
import '../../services/jotlook_capsule_service.dart';
import '../../services/pdf_memory_book_service.dart';
import '../../state/app_providers.dart';

/// V2 Sections 09 & 10 (T26 & T27) — Memory Chains & Reversible Memory Fusion Manager:
/// - M:N chains: a moment can belong to multiple chains with zero duplicated files.
/// - Deleting a chain NEVER deletes original photos, audio, or video.
/// - Reversible Fusion split/undo restores original state cleanly.
class MemoryChainsScreen extends ConsumerStatefulWidget {
  const MemoryChainsScreen({super.key});

  @override
  ConsumerState<MemoryChainsScreen> createState() => _MemoryChainsScreenState();
}

class _MemoryChainsScreenState extends ConsumerState<MemoryChainsScreen> {
  List<MemoryChain> _chains = const [];
  Map<String, List<MemoryChainItem>> _itemsByChain = const {};
  List<MemoryFusionRecord> _fusions = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  Future<void> _reload() async {
    final repo = ref.read(chainFusionRepositoryProvider);
    final chains = await repo.getAllChains();
    final map = <String, List<MemoryChainItem>>{};
    for (final c in chains) {
      map[c.id] = await repo.getItemsForChain(c.id);
    }
    final fusions = await repo.getActiveFusions();
    if (mounted) {
      setState(() {
        _chains = chains;
        _itemsByChain = map;
        _fusions = fusions;
      });
    }
  }

  Future<void> _createChainDialog(bool isVi, List<Moment> visibleMoments) async {
    final tokens = context.tokens;
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final selectedIds = <String>{};
    bool? created;
    try {
      created = await showJotlookFrostedSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const JotlookSheetHandle(),
                Text(
                  isVi ? 'Tạo bộ ảnh mới' : 'Create Photo Set',
                  style: JotlookTypography.title(tokens.textPrimary),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: isVi
                        ? 'VD: 365 ngày bên nhau, Hành trình bé Sóc...'
                        : 'e.g. Baby’s First Year, Tokyo 2026...',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  decoration: InputDecoration(
                    hintText: isVi ? 'Mô tả ngắn (tùy chọn)' : 'Short note',
                  ),
                ),
                if (visibleMoments.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    isVi
                        ? 'Chọn kỷ niệm thêm vào chuỗi (${selectedIds.length})'
                        : 'Pick memories to link (${selectedIds.length})',
                    style: JotlookTypography.caption(tokens.textSecondary),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 76,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: visibleMoments.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, idx) {
                        final m = visibleMoments[idx];
                        final sel = selectedIds.contains(m.id);
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setS(() {
                              if (sel) {
                                selectedIds.remove(m.id);
                              } else {
                                selectedIds.add(m.id);
                              }
                            });
                          },
                          child: Container(
                            width: 68,
                            height: 68,
                            decoration: BoxDecoration(
                              borderRadius: JotlookRadius.brMd,
                              border: Border.all(
                                color: sel
                                    ? tokens.brandAccent
                                    : tokens.hairline,
                                width: sel ? 2 : 0.8,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: JotlookRadius.brMd,
                              child: RelativeImage(
                                relativePath: m.thumbPath,
                                cacheWidth: 160,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                JotlookButton(
                  label: isVi ? 'Tạo Chuỗi Ký Ức' : 'Create Chain',
                  fullWidth: true,
                  onPressed: () async {
                    final name = nameCtrl.text.trim();
                    if (name.isEmpty) return;
                    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
                    final id = const Uuid().v4();
                    final repo = ref.read(chainFusionRepositoryProvider);
                    await repo.upsertChain(
                      MemoryChain(
                        id: id,
                        name: name,
                        description: descCtrl.text.trim(),
                        coverMomentId: selectedIds.isNotEmpty
                            ? selectedIds.first
                            : null,
                        createdAt: now,
                        updatedAt: now,
                      ),
                    );
                    var ord = 0;
                    for (final mid in selectedIds) {
                      await repo.addMomentToChain(
                        chainId: id,
                        momentId: mid,
                        sortOrder: ord++,
                      );
                    }
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
    } finally {
      nameCtrl.dispose();
      descCtrl.dispose();
    }
    if (created == true) await _reload();
  }

  Future<void> _exportChainPdf(
    MemoryChain chain,
    List<Moment> chainMoments,
    bool isVi,
  ) async {
    if (_busy || chainMoments.isEmpty) return;
    setState(() => _busy = true);
    try {
      final pdf = await PdfMemoryBookService.instance.generateMemoryBookPdf(
        title: chain.name,
        subtitle: chain.description.isNotEmpty
            ? chain.description
            : (isVi ? 'Chuỗi Ký Ức Jotlook' : 'Jotlook Memory Chain'),
        moments: chainMoments,
        accessContext: MemoryAccessContext(isAppLocked: false),
        isVi: isVi,
      );
      await SharePlus.instance.share(ShareParams(files: [XFile(pdf.path)]));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportChainCapsule(
    MemoryChain chain,
    List<Moment> chainMoments,
    bool isVi,
  ) async {
    if (_busy || chainMoments.isEmpty) return;
    setState(() => _busy = true);
    try {
      final cap = await JotlookCapsuleService.instance.exportCapsule(
        title: chain.name,
        description: chain.description,
        selectedMoments: chainMoments,
        accessContext: MemoryAccessContext(isAppLocked: false),
      );
      await SharePlus.instance.share(ShareParams(files: [XFile(cap.path)]));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final layout = JotlookLayoutInfo.of(context);
    final settings = ref.watch(settingsControllerProvider);
    final l10n = AppL10n.of(context, settings.language);
    final isVi = l10n.isVi;
    final allMoments = ref.watch(momentsControllerProvider).value ?? const [];
    final visible = MemoryAccessPolicy.filterVisible(
      allMoments,
      MemoryAccessContext(isAppLocked: false),
    );
    final byId = {for (final m in visible) m.id: m};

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
                isVi ? 'Chuỗi & Hợp nhất Ký ức' : 'Chains & Fusions',
                style: JotlookTypography.title(tokens.textPrimary)
                    .copyWith(fontSize: 16),
              ),
              right: StrokeIconButton(
                icon: LucideIcons.plus,
                tooltip: isVi ? 'Tạo chuỗi' : 'New chain',
                onTap: () => _createChainDialog(isVi, visible),
              ),
            ),
            JotlookHairlineProgress(active: _busy),
            Divider(height: 1, thickness: 0.75, color: tokens.hairline),
            Expanded(
              child: JotlookResponsiveBody(
                child: (_chains.isEmpty && _fusions.isEmpty)
                    ? JotlookEmptyState(
                        icon: LucideIcons.link2,
                        title: isVi
                            ? 'Chưa có Chuỗi Ký Ức nào'
                            : 'No Memory Chains yet',
                        subtitle: isVi
                            ? 'Kết nối nhiều khoảnh khắc thành một hành trình liền mạch mà không nhân đôi tệp ảnh. Xóa chuỗi không bao giờ làm mất ảnh gốc.'
                            : 'Link memories into a living story with zero duplicated files. Deleting a chain never deletes original media.',
                        actionLabel:
                            isVi ? 'Tạo Chuỗi đầu tiên' : 'Create First Chain',
                        actionIcon: LucideIcons.plus,
                        onAction: () => _createChainDialog(isVi, visible),
                      )
                    : ListView(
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
                          for (final chain in _chains)
                            () {
                              final items = _itemsByChain[chain.id] ?? const [];
                              final linkedMoments = [
                                for (final it in items)
                                  if (byId.containsKey(it.momentId))
                                    byId[it.momentId]!,
                              ];
                              return JotlookSurfaceCard(
                                margin: const EdgeInsets.only(
                                  bottom: JotlookSpacing.s12,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          LucideIcons.link2,
                                          size: 16,
                                          color: tokens.brandAccent,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            chain.name,
                                            style: JotlookTypography.title(
                                              tokens.textPrimary,
                                            ).copyWith(fontSize: 15),
                                          ),
                                        ),
                                        JotlookBadge(
                                          label:
                                              '${linkedMoments.length} ${isVi ? "mốc" : "stops"}',
                                        ),
                                      ],
                                    ),
                                    if (chain.description.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        chain.description,
                                        style: JotlookTypography.caption(
                                          tokens.textSecondary,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 12),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        JotlookButton(
                                          label: 'PDF',
                                          icon: LucideIcons.bookOpen,
                                          size: JotlookButtonSize.sm,
                                          variant:
                                              JotlookButtonVariant.secondary,
                                          onPressed: linkedMoments.isEmpty
                                              ? null
                                              : () => _exportChainPdf(
                                                    chain,
                                                    linkedMoments,
                                                    isVi,
                                                  ),
                                        ),
                                        JotlookButton(
                                          label: '.jotlook',
                                          icon: LucideIcons.package,
                                          size: JotlookButtonSize.sm,
                                          variant:
                                              JotlookButtonVariant.secondary,
                                          onPressed: linkedMoments.isEmpty
                                              ? null
                                              : () => _exportChainCapsule(
                                                    chain,
                                                    linkedMoments,
                                                    isVi,
                                                  ),
                                        ),
                                        JotlookButton(
                                          label: isVi ? 'Xóa chuỗi' : 'Remove',
                                          icon: LucideIcons.trash2,
                                          size: JotlookButtonSize.sm,
                                          variant: JotlookButtonVariant.ghost,
                                          onPressed: () async {
                                            await ref
                                                .read(
                                                  chainFusionRepositoryProvider,
                                                )
                                                .deleteChain(chain.id);
                                            await _reload();
                                          },
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }(),
                          if (_fusions.isNotEmpty) ...[
                            const SizedBox(height: JotlookSpacing.s16),
                            Text(
                              (isVi
                                      ? 'Hợp nhất gần đây (Có thể tách hoàn tác)'
                                      : 'Active Memory Fusions (Reversible)')
                                  .toUpperCase(),
                              style: JotlookTypography.label(tokens.textMuted)
                                  .copyWith(fontSize: 11, letterSpacing: 0.9),
                            ),
                            const SizedBox(height: JotlookSpacing.s8),
                            for (final f in _fusions)
                              JotlookSurfaceCard(
                                margin: const EdgeInsets.only(
                                  bottom: JotlookSpacing.s8,
                                ),
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    Icon(
                                      LucideIcons.gitMerge,
                                      size: 16,
                                      color: tokens.brandAccent,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            f.title,
                                            style: JotlookTypography.body(
                                              tokens.textPrimary,
                                            ).copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          Text(
                                            '${f.momentIds.length} ${isVi ? "giọt · không sửa ảnh gốc" : "drops · lossless"}',
                                            style: JotlookTypography.caption(
                                              tokens.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    JotlookButton(
                                      label: isVi ? 'Tách giọt' : 'Split',
                                      icon: LucideIcons.undo2,
                                      size: JotlookButtonSize.sm,
                                      variant: JotlookButtonVariant.secondary,
                                      onPressed: () async {
                                        await ref
                                            .read(chainFusionRepositoryProvider)
                                            .undoFusion(f.id);
                                        await _reload();
                                      },
                                    ),
                                  ],
                                ),
                              ),
                          ],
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
