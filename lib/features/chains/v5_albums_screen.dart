import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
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
import '../../data/repositories/v5_extras_repository.dart';
import '../../state/app_providers.dart';

/// V5 Albums & Automatic Smart Filters screen:
/// - Automatic filters (zero file duplication): Live photos, Notes, Voice memos,
///   Then & Now reshoots
/// - User-named albums backed by `memory_chains` (rename, unlink photo without
///   deleting original, delete album without deleting original)
/// - Selecting any album or filter opens that exact scoped photo set!
class V5AlbumsScreen extends ConsumerStatefulWidget {
  const V5AlbumsScreen({
    super.key,
    required this.onOpenCollection,
  });

  final void Function(String title, List<Moment> photos, {String? albumId})
      onOpenCollection;

  @override
  ConsumerState<V5AlbumsScreen> createState() => _V5AlbumsScreenState();
}

class _V5AlbumsScreenState extends ConsumerState<V5AlbumsScreen> {
  List<MemoryChain> _albums = const [];
  Map<String, List<MemoryChainItem>> _itemsByAlbum = const {};
  List<ThenNowPair> _thenNowPairs = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  Future<void> _reload() async {
    final repo = ref.read(chainFusionRepositoryProvider);
    final extras = ref.read(v5ExtrasRepositoryProvider);
    final albums = await repo.getAllChains();
    final map = <String, List<MemoryChainItem>>{};
    for (final a in albums) {
      map[a.id] = await repo.getItemsForChain(a.id);
    }
    final pairs = await extras.getAllThenNowPairs();
    if (mounted) {
      setState(() {
        _albums = albums;
        _itemsByAlbum = map;
        _thenNowPairs = pairs;
      });
    }
  }

  Future<void> _createOrRenameAlbum({
    MemoryChain? existing,
    required bool isVi,
  }) async {
    final tokens = context.tokens;
    final ctrl = TextEditingController(text: existing?.name ?? '');
    try {
      final savedName = await showJotlookFrostedSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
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
                  existing == null
                      ? (isVi ? 'Tạo Album mới' : 'New Album')
                      : (isVi ? 'Đổi tên Album' : 'Rename Album'),
                  style: JotlookTypography.title(tokens.textPrimary),
                ),
                const SizedBox(height: 12),
                JotlookTextField(
                  controller: ctrl,
                  autofocus: true,
                  hintText: isVi ? 'Tên Album...' : 'Album name...',
                  maxLength: 48,
                ),
                const SizedBox(height: 16),
                JotlookButton(
                  label: isVi ? 'Lưu' : 'Save',
                  fullWidth: true,
                  onPressed: () {
                    final v = ctrl.text.trim();
                    if (v.isEmpty) return;
                    Navigator.pop(ctx, v);
                  },
                ),
              ],
            ),
          ),
        ),
      );
      if (savedName == null || savedName.isEmpty) return;
      final now = DateTime.now().toUtc().millisecondsSinceEpoch;
      final repo = ref.read(chainFusionRepositoryProvider);
      if (existing == null) {
        await repo.upsertChain(
          MemoryChain(
            id: const Uuid().v4(),
            name: savedName,
            createdAt: now,
            updatedAt: now,
          ),
        );
      } else {
        await repo.upsertChain(
          MemoryChain(
            id: existing.id,
            name: savedName,
            description: existing.description,
            coverMomentId: existing.coverMomentId,
            spaceId: existing.spaceId,
            colorHex: existing.colorHex,
            createdAt: existing.createdAt,
            updatedAt: now,
          ),
        );
      }
      await _reload();
    } finally {
      ctrl.dispose();
    }
  }

  Future<void> _deleteAlbum(MemoryChain album, bool isVi) async {
    final ok = await showJotlookConfirmSheet(
      context: context,
      title: isVi ? 'Xóa Album "${album.name}"?' : 'Delete "${album.name}"?',
      message: isVi
          ? 'Ảnh gốc của bạn vẫn được giữ nguyên trong Kỷ niệm.'
          : 'Your original photos stay untouched in Memories.',
      cancelLabel: isVi ? 'Hủy' : 'Cancel',
      confirmLabel: isVi ? 'Xóa Album' : 'Delete Album',
      isDestructive: true,
    );
    if (!ok) return;
    await ref.read(chainFusionRepositoryProvider).deleteChain(album.id);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final settings = ref.watch(settingsControllerProvider);
    final isVi = AppL10n.of(context, settings.language).isVi;
    final all = ref.watch(momentsControllerProvider).value ?? const [];
    final visible = MemoryAccessPolicy.filterVisible(
      all,
      MemoryAccessContext(isAppLocked: false),
    );
    final byId = {for (final m in visible) m.id: m};

    final livePhotos = visible.where((m) => m.hasVideo).toList();
    final notedPhotos =
        visible.where((m) => m.caption.trim().isNotEmpty).toList();
    final audioPhotos = visible.where((m) => m.hasAudio).toList();
    final reshootIds = <String>{
      for (final p in _thenNowPairs) ...[p.thenMomentId, p.nowMomentId],
    };
    final reshootPhotos =
        visible.where((m) => reshootIds.contains(m.id)).toList();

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
                'Album',
                style: JotlookTypography.title(tokens.textPrimary),
              ),
              right: StrokeIconButton(
                icon: LucideIcons.plus,
                tooltip: isVi ? 'Tạo Album' : 'New Album',
                onTap: () => unawaited(_createOrRenameAlbum(isVi: isVi)),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                children: [
                  Text(
                    isVi ? 'Bộ lọc tự động' : 'Smart Filters',
                    style: JotlookTypography.label(tokens.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.28,
                    children: [
                      _SmartFilterCoverCard(
                        icon: LucideIcons.circleDot,
                        title: isVi ? 'Ảnh Live' : 'Live Photos',
                        count: livePhotos.length,
                        coverThumbPath: livePhotos.isNotEmpty
                            ? livePhotos.first.thumbPath
                            : null,
                        onTap: () => widget.onOpenCollection(
                          isVi ? 'Ảnh Live' : 'Live Photos',
                          livePhotos,
                        ),
                      ),
                      _SmartFilterCoverCard(
                        icon: LucideIcons.fileText,
                        title: isVi ? 'Ghi chú' : 'With Notes',
                        count: notedPhotos.length,
                        coverThumbPath: notedPhotos.isNotEmpty
                            ? notedPhotos.first.thumbPath
                            : null,
                        onTap: () => widget.onOpenCollection(
                          isVi ? 'Ảnh có ghi chú' : 'With Notes',
                          notedPhotos,
                        ),
                      ),
                      _SmartFilterCoverCard(
                        icon: LucideIcons.mic,
                        title: isVi ? 'Lời nhắn' : 'Voice Memos',
                        count: audioPhotos.length,
                        coverThumbPath: audioPhotos.isNotEmpty
                            ? audioPhotos.first.thumbPath
                            : null,
                        onTap: () => widget.onOpenCollection(
                          isVi ? 'Ảnh có lời nhắn' : 'With Voice Memos',
                          audioPhotos,
                        ),
                      ),
                      _SmartFilterCoverCard(
                        icon: LucideIcons.layers,
                        title: isVi ? 'Chụp lại' : 'Then & Now',
                        count: reshootPhotos.length,
                        coverThumbPath: reshootPhotos.isNotEmpty
                            ? reshootPhotos.first.thumbPath
                            : null,
                        onTap: () => widget.onOpenCollection(
                          isVi ? 'Ảnh chụp lại' : 'Then & Now',
                          reshootPhotos,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 26),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        isVi ? 'Album của bạn' : 'Your Albums',
                        style: JotlookTypography.label(tokens.textSecondary),
                      ),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () =>
                            unawaited(_createOrRenameAlbum(isVi: isVi)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Text(
                            isVi ? '+ Tạo mới' : '+ New',
                            style: JotlookTypography.label(tokens.textPrimary),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_albums.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: tokens.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: tokens.hairline,
                          width: 0.75,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.folderPlus,
                            size: 22,
                            color: tokens.textMuted,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              isVi
                                  ? 'Tạo Album để gom những khoảnh khắc cùng chủ đề mà không nhân bản tệp.'
                                  : 'Create an album to group related moments without duplicating files.',
                              style: JotlookTypography.caption(
                                tokens.textSecondary,
                              ).copyWith(fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    for (final album in _albums)
                      _buildAlbumTile(album, byId, tokens, isVi),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlbumTile(
    MemoryChain album,
    Map<String, Moment> byId,
    JotlookThemeTokens tokens,
    bool isVi,
  ) {
    final items = _itemsByAlbum[album.id] ?? const [];
    final photos = [
      for (final item in items)
        if (byId.containsKey(item.momentId)) byId[item.momentId]!,
    ];
    final cover = photos.isNotEmpty ? photos.first : null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onOpenCollection(album.name, photos, albumId: album.id);
        },
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: JotlookRadius.brLg,
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: JotlookRadius.brMd,
                child: SizedBox(
                  width: 52,
                  height: 52,
                  child: cover != null
                      ? RelativeImage(
                          relativePath: cover.thumbPath,
                          cacheWidth: 140,
                        )
                      : ColoredBox(
                          color: tokens.surfaceSecondary,
                          child: Icon(
                            LucideIcons.folder,
                            size: 20,
                            color: tokens.textMuted,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      album.name,
                      style: JotlookTypography.body(tokens.textPrimary)
                          .copyWith(fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${photos.length} ${isVi ? 'ảnh' : 'photos'}',
                      style: JotlookTypography.caption(tokens.textSecondary),
                    ),
                  ],
                ),
              ),
              StrokeIconButton(
                icon: LucideIcons.pencil,
                size: 18,
                tooltip: isVi ? 'Đổi tên' : 'Rename',
                onTap: () => unawaited(
                  _createOrRenameAlbum(existing: album, isVi: isVi),
                ),
              ),
              StrokeIconButton(
                icon: LucideIcons.trash2,
                size: 18,
                color: tokens.textMuted,
                tooltip: isVi ? 'Xóa Album' : 'Delete Album',
                onTap: () => unawaited(_deleteAlbum(album, isVi)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SmartFilterCoverCard extends StatelessWidget {
  const _SmartFilterCoverCard({
    required this.icon,
    required this.title,
    required this.count,
    required this.coverThumbPath,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final int count;
  final String? coverThumbPath;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final hasCover = coverThumbPath != null;
    final fg = hasCover ? const Color(0xFFFBFBFA) : tokens.textPrimary;
    final sub = hasCover ? const Color(0xCCFBFBFA) : tokens.textMuted;

    return JotlookTapScale(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (hasCover) ...[
              RelativeImage(
                relativePath: coverThumbPath!,
                cacheWidth: 280,
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x28000000),
                      Color(0xB8000000),
                    ],
                  ),
                ),
              ),
            ] else
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: tokens.hairline,
                    width: 0.75,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Icon(icon, size: 19, color: fg),
                      Text(
                        '$count',
                        style: JotlookTypography.numeric(
                          sub,
                          size: 13.5,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: JotlookTypography.label(
                      fg,
                      weight: FontWeight.w600,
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
