import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/graphics/living_bubble_painter.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/security/memory_access_policy.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/date_utils.dart';
import '../../core/utils/organic_blob.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../core/widgets/live_memory_droplet.dart';
import '../../data/models/moment.dart';
import '../../data/repositories/chain_fusion_repository.dart';
import '../../services/audio_bite_service.dart';
import '../../services/media_storage_service.dart';
import '../../services/notification_service.dart';
import '../../services/story_share_service.dart';
import '../../state/app_providers.dart';

/// Focused direct single-photo Memory Detail screen (Complete Simplification
/// Section 6).
///
/// Opens a single tapped memory directly WITHOUT forcing a full-day timeline:
/// - Large organic photo (pinch-zoomable, or LIVE video playback when available)
/// - Caption (when present)
/// - Date & time
/// - Audio player (when present)
/// - Bottom actions: ONLY **Favorite**, **Share**, and **More** (`⋯`)
/// - More menu: Edit caption, Add audio, Time Capsule, Export original,
///   Add to collection, Delete.
class MemoryDetailScreen extends ConsumerStatefulWidget {
  const MemoryDetailScreen({
    super.key,
    required this.momentId,
  });

  final String momentId;

  @override
  ConsumerState<MemoryDetailScreen> createState() => _MemoryDetailScreenState();
}

class _MemoryDetailScreenState extends ConsumerState<MemoryDetailScreen> {
  static const _kSeenLiveHoldHint = 'jotlook_seen_live_hold_hint_v51';

  bool _recordingAudio = false;
  int _recordSec = 0;
  Timer? _recordTicker;
  bool _controlsVisible = true;
  bool _playingLiveToggle = false;
  bool _exportingStory = false;
  bool _seenLiveHoldHint = true;

  @override
  void initState() {
    super.initState();
    _seenLiveHoldHint =
        ref.read(sharedPreferencesProvider).getBool(_kSeenLiveHoldHint) ??
            false;
  }

  void _markLiveHoldHintSeen() {
    if (_seenLiveHoldHint) return;
    setState(() => _seenLiveHoldHint = true);
    unawaited(
      ref.read(sharedPreferencesProvider).setBool(_kSeenLiveHoldHint, true),
    );
  }

  @override
  void dispose() {
    _recordTicker?.cancel();
    if (_recordingAudio) {
      unawaited(AudioBiteService.instance.stopRecording());
    }
    unawaited(AudioBiteService.instance.stopPlayback());
    super.dispose();
  }

  Future<void> _toggleFavorite(Moment m) async {
    if (m.isSealed) return;
    HapticFeedback.lightImpact();
    await ref.read(momentsControllerProvider.notifier).updateMoment(
          m.copyWith(
            isFavorite: !m.isFavorite,
            updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
          ),
        );
  }

  Future<void> _shareMoment(Moment m, bool isVi) async {
    final ctx = MemoryAccessContext(isAppLocked: false);
    if (!MemoryAccessPolicy.canExportPlaintextMedia(m, ctx)) return;
    HapticFeedback.selectionClick();
    final tokens = context.tokens;

    await showJotlookFrostedSheet<void>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const JotlookSheetHandle(),
              _moreRow(
                tokens: tokens,
                icon: LucideIcons.sparkles,
                label: m.hasVideo
                    ? (isVi
                        ? 'Story Giọt Nước LIVE (9:16)'
                        : 'LIVE Droplet Story (9:16)')
                    : (isVi
                        ? 'Story Giọt Nước (9:16)'
                        : 'Droplet Story (9:16)'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  unawaited(_exportAndShareStory(m, isVi, tokens.isDark));
                },
              ),
              _moreRow(
                tokens: tokens,
                icon: LucideIcons.image,
                label: isVi ? 'Chia sẻ ảnh trực tiếp' : 'Share photo directly',
                onTap: () {
                  Navigator.pop(sheetCtx);
                  unawaited(_shareRawPhoto(m, isVi));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _exportAndShareStory(Moment m, bool isVi, bool isDark) async {
    if (_exportingStory) return;
    setState(() => _exportingStory = true);
    try {
      final ok = await StoryShareService.instance.shareMomentStory(
        moment: m,
        dateLabel: _formatDateLine(m, isVi),
        isDark: isDark,
      );
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isVi ? 'Không thể xuất Story lúc này.' : 'Could not export Story.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exportingStory = false);
    }
  }

  Future<void> _shareRawPhoto(Moment m, bool isVi) async {
    final rel = m.imagePath;
    final file = await MediaStorageService.instance.resolveFile(rel);
    if (!file.existsSync() || !mounted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isVi ? 'Không tìm thấy tệp ảnh.' : 'Photo file not found.',
            ),
          ),
        );
      }
      return;
    }
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        text: m.caption.trim().isNotEmpty ? m.caption.trim() : null,
      ),
    );
  }

  Future<void> _exportOriginal(Moment m, bool isVi) async {
    final ctx = MemoryAccessContext(isAppLocked: false);
    if (!MemoryAccessPolicy.canExportPlaintextMedia(m, ctx)) return;
    final hasTrueOriginal = m.hasUncroppedOriginal;
    final targetRel =
        hasTrueOriginal ? m.originalImagePath! : m.imagePath;
    final file = await MediaStorageService.instance.resolveFile(targetRel);
    if (!file.existsSync() || !mounted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isVi ? 'Không tìm thấy tệp ảnh.' : 'Photo file not found.',
            ),
          ),
        );
      }
      return;
    }
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: hasTrueOriginal
            ? (isVi ? 'Ảnh gốc nguyên khung' : 'Uncropped Original Photo')
            : (isVi ? 'Ảnh lưu 1:1 (bản cũ)' : 'Saved 1:1 Photo (legacy)'),
      ),
    );
  }

  Future<void> _editCaption(Moment m, bool isVi) async {
    final tokens = context.tokens;
    final ctrl = TextEditingController(text: m.caption);
    try {
      final updated = await showJotlookFrostedSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const JotlookSheetHandle(),
                Text(
                  isVi ? 'Sửa ghi chú' : 'Edit Caption',
                  style: JotlookTypography.title(tokens.textPrimary),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  maxLength: 160,
                  maxLines: 3,
                  minLines: 1,
                  decoration: InputDecoration(
                    hintText: isVi ? 'Viết vài điều...' : 'Write a note...',
                  ),
                ),
                const SizedBox(height: 12),
                JotlookButton(
                  label: isVi ? 'Lưu' : 'Save',
                  fullWidth: true,
                  onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
                ),
              ],
            ),
          ),
        ),
      );
      if (updated == null || !mounted) return;
      await ref.read(momentsControllerProvider.notifier).updateMoment(
            m.copyWith(
              caption: updated,
              updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
            ),
          );
    } finally {
      ctrl.dispose();
    }
  }

  Future<void> _manageAudio(Moment m, bool isVi) async {
    if (!AudioBiteService.instance.isSupported) return;
    if (m.hasAudio) {
      final remove = await showJotlookConfirmSheet(
        context: context,
        title: isVi ? 'Xóa âm thanh đính kèm?' : 'Remove attached audio?',
        message: isVi
            ? 'Ảnh và ghi chú của bạn vẫn được giữ nguyên.'
            : 'Your photo and caption stay untouched.',
        cancelLabel: isVi ? 'Hủy' : 'Cancel',
        confirmLabel: isVi ? 'Xóa âm thanh' : 'Remove audio',
        isDestructive: true,
      );
      if (!remove || !mounted) return;
      await AudioBiteService.instance.stopPlayback();
      await MediaStorageService.instance.deleteMomentMedia(
        relativeImagePath: '',
        relativeThumbPath: '',
        relativeAudioPath: m.audioPath,
      );
      await ref.read(momentsControllerProvider.notifier).updateMoment(
            m.copyWith(
              clearAudio: true,
              updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
            ),
          );
      return;
    }

    HapticFeedback.mediumImpact();
    final started = await AudioBiteService.instance.startRecording(m.id);
    if (started == null || !mounted) return;
    setState(() {
      _recordingAudio = true;
      _recordSec = 1;
    });
    _recordTicker?.cancel();
    _recordTicker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || !_recordingAudio) {
        t.cancel();
        return;
      }
      if (_recordSec >= 5) {
        t.cancel();
        unawaited(_finishAudioRecord(m));
      } else {
        setState(() => _recordSec++);
      }
    });
  }

  Future<void> _finishAudioRecord(Moment m) async {
    _recordTicker?.cancel();
    final saved = await AudioBiteService.instance.stopRecording();
    if (!mounted) return;
    setState(() {
      _recordingAudio = false;
      _recordSec = 0;
    });
    if (saved != null) {
      await ref.read(momentsControllerProvider.notifier).updateMoment(
            m.copyWith(
              audioPath: saved,
              updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
            ),
          );
    }
  }

  Future<void> _configureTimeCapsule(Moment m, bool isVi) async {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year, now.month + 1, now.day),
      firstDate: tomorrow,
      lastDate: DateTime(now.year + 25, 12, 31),
      builder: (dCtx, child) => Theme(
        data: jotlookPickerTheme(dCtx),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    final unlockMs = DateTime(picked.year, picked.month, picked.day, 9, 0)
        .toUtc()
        .millisecondsSinceEpoch;
    final updated = m.copyWith(
      unlockAt: unlockMs,
      updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
    );
    await ref.read(momentsControllerProvider.notifier).updateMoment(updated);
    unawaited(
      NotificationService.instance.scheduleUnlockNotification(
        momentId: m.id,
        localDate: m.localDate,
        unlockAtLocal: DateTime(picked.year, picked.month, picked.day, 9, 0),
        isVi: isVi,
      ),
    );
  }

  Future<void> _addToCollection(Moment m, bool isVi) async {
    final repo = ref.read(chainFusionRepositoryProvider);
    final chains = await repo.getAllChains();
    if (!mounted) return;
    final tokens = context.tokens;
    final ctrl = TextEditingController();
    try {
      final chosenId = await showJotlookFrostedSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const JotlookSheetHandle(),
                Text(
                  isVi ? 'Thêm vào bộ ảnh' : 'Add to Collection',
                  style: JotlookTypography.title(tokens.textPrimary),
                ),
                const SizedBox(height: 12),
                for (final c in chains)
                  InkWell(
                    borderRadius: JotlookRadius.brMd,
                    onTap: () => Navigator.pop(ctx, c.id),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(
                          children: [
                            Icon(
                              LucideIcons.folder,
                              size: 18,
                              color: tokens.textSecondary,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                c.name,
                                style: JotlookTypography.body(
                                  tokens.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                TextField(
                  controller: ctrl,
                  decoration: InputDecoration(
                    hintText: isVi ? 'Hoặc tạo tên bộ ảnh mới' : 'Or new name',
                  ),
                ),
                const SizedBox(height: 12),
                JotlookButton(
                  label: isVi ? 'Tạo bộ ảnh & thêm' : 'Create & Add',
                  fullWidth: true,
                  onPressed: () async {
                    final name = ctrl.text.trim();
                    if (name.isEmpty) return;
                    final now = DateTime.now().toUtc().millisecondsSinceEpoch;
                    final id = 'chain_$now';
                    await repo.upsertChain(
                      MemoryChain(
                        id: id,
                        name: name,
                        spaceId:
                            ref.read(settingsControllerProvider).activeSpaceId,
                        createdAt: now,
                        updatedAt: now,
                      ),
                    );
                    if (ctx.mounted) Navigator.pop(ctx, id);
                  },
                ),
              ],
            ),
          ),
        ),
      );
      if (chosenId == null || !mounted) return;
      await repo.addMomentToChain(chainId: chosenId, momentId: m.id);
    } finally {
      ctrl.dispose();
    }
  }

  Future<void> _deleteMoment(Moment m, bool isVi) async {
    final ok = await showJotlookConfirmSheet(
      context: context,
      title: isVi ? 'Chuyển ảnh vào thùng rác?' : 'Move photo to Trash?',
      message: isVi
          ? 'Ảnh sẽ được giữ trong Thùng rác 30 ngày.'
          : 'The photo stays in Trash for 30 days.',
      cancelLabel: isVi ? 'Hủy' : 'Cancel',
      confirmLabel: isVi ? 'Xóa' : 'Delete',
      isDestructive: true,
    );
    if (!ok || !mounted) return;
    await AudioBiteService.instance.stopPlayback();
    await ref
        .read(momentsControllerProvider.notifier)
        .deleteMoment(m, deleteFiles: false);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _openMoreSheet(Moment m, bool isVi) async {
    final tokens = context.tokens;
    await showJotlookFrostedSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const JotlookSheetHandle(),
              if (!m.isSealed) ...[
                _moreRow(
                  tokens: tokens,
                  icon: LucideIcons.penLine,
                  label: isVi ? 'Sửa ghi chú' : 'Edit caption',
                  onTap: () {
                    Navigator.pop(ctx);
                    unawaited(_editCaption(m, isVi));
                  },
                ),
                if (AudioBiteService.instance.isSupported)
                  _moreRow(
                    tokens: tokens,
                    icon: m.hasAudio ? LucideIcons.volumeX : LucideIcons.mic,
                    label: m.hasAudio
                        ? (isVi ? 'Xóa âm thanh' : 'Remove audio')
                        : (isVi ? 'Thêm âm thanh' : 'Add audio'),
                    onTap: () {
                      Navigator.pop(ctx);
                      unawaited(_manageAudio(m, isVi));
                    },
                  ),
                _moreRow(
                  tokens: tokens,
                  icon: LucideIcons.lock,
                  label: isVi ? 'Thư hẹn giờ' : 'Time Capsule',
                  onTap: () {
                    Navigator.pop(ctx);
                    unawaited(_configureTimeCapsule(m, isVi));
                  },
                ),
                _moreRow(
                  tokens: tokens,
                  icon: LucideIcons.download,
                  label: m.hasUncroppedOriginal
                      ? (isVi ? 'Xuất ảnh gốc' : 'Export original')
                      : (isVi ? 'Xuất ảnh lưu (1:1)' : 'Export saved (1:1)'),
                  onTap: () {
                    Navigator.pop(ctx);
                    unawaited(_exportOriginal(m, isVi));
                  },
                ),
                _moreRow(
                  tokens: tokens,
                  icon: LucideIcons.folderPlus,
                  label: isVi ? 'Thêm vào bộ ảnh' : 'Add to collection',
                  onTap: () {
                    Navigator.pop(ctx);
                    unawaited(_addToCollection(m, isVi));
                  },
                ),
              ],
              _moreRow(
                tokens: tokens,
                icon: LucideIcons.trash2,
                label: isVi ? 'Xóa' : 'Delete',
                destructive: true,
                onTap: () {
                  Navigator.pop(ctx);
                  unawaited(_deleteMoment(m, isVi));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _moreRow({
    required JotlookThemeTokens tokens,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool destructive = false,
  }) {
    final fg = destructive ? tokens.error : tokens.textPrimary;
    return InkWell(
      borderRadius: JotlookRadius.brMd,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 50),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Row(
            children: [
              Icon(icon, size: 19, color: fg),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: JotlookTypography.body(fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDateLine(Moment m, bool isVi) {
    final dt = m.createdDateTime;
    final hhmm = formatTimeHm(dt);
    final today = formatLocalDate(DateTime.now());
    if (m.localDate == today) {
      return isVi ? 'Hôm nay · $hhmm' : 'Today · $hhmm';
    }
    final d = parseLocalDate(m.localDate);
    return isVi
        ? '${d.day} Th${d.month}, ${d.year} · $hhmm'
        : '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} · $hhmm';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final settings = ref.watch(settingsControllerProvider);
    final isVi = AppL10n.of(context, settings.language).isVi;
    final allMoments = ref.watch(momentsControllerProvider).value ?? const [];
    final moment = allMoments
        .where((e) => e.id == widget.momentId)
        .firstOrNull;

    if (moment == null) {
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
                center: const SizedBox.shrink(),
              ),
              Expanded(
                child: JotlookEmptyState(
                  icon: LucideIcons.imageOff,
                  title: isVi ? 'Không tìm thấy ảnh' : 'Photo not found',
                ),
              ),
            ],
          ),
        ),
      );
    }

    final sealed = moment.isSealed;
    final spec = moment.effectiveMemoryDna.effectiveBlobSpec;
    final fadeDur = JotlookMotion.resolve(context, JotlookMotion.component);

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => setState(() => _controlsVisible = !_controlsVisible),
          child: Column(
            children: [
              // Clean Top Bar: Back + Date (smoothly hides on single tap)
              IgnorePointer(
                ignoring: !_controlsVisible,
                child: AnimatedOpacity(
                  opacity: _controlsVisible ? 1.0 : 0.0,
                  duration: fadeDur,
                  curve: kEditorialCurve,
                  child: JotlookTopBar(
                    left: StrokeIconButton(
                      icon: LucideIcons.arrowLeft,
                      color: tokens.textPrimary,
                      tooltip: isVi ? 'Quay lại' : 'Back',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    center: Text(
                      _formatDateLine(moment, isVi),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: JotlookTypography.numeric(
                        tokens.textSecondary,
                        size: 13.5,
                        weight: FontWeight.w500,
                      ),
                    ),
                    right: (!sealed && moment.hasVideo)
                        ? StrokeIconButton(
                            icon: _playingLiveToggle
                                ? LucideIcons.circlePause
                                : LucideIcons.circleDot,
                            color: _playingLiveToggle
                                ? tokens.brandAccent
                                : tokens.textPrimary,
                            size: 22,
                            tooltip: isVi ? 'Phát ảnh Live' : 'Play Live Photo',
                            onTap: () {
                              HapticFeedback.lightImpact();
                              _markLiveHoldHintSeen();
                              setState(
                                () => _playingLiveToggle = !_playingLiveToggle,
                              );
                            },
                          )
                        : null,
                  ),
                ),
              ),
              if (_exportingStory)
                JotlookHairlineProgress(active: true),

              // Center: Full-calm Organic Photo + Caption + Audio
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AspectRatio(
                            aspectRatio: 1.0,
                            child: LayoutBuilder(
                              builder: (_, box) {
                                final path = OrganicBlobPathGenerator.buildPath(
                                  box.biggest,
                                  spec,
                                );
                                if (sealed) {
                                  return Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      ClipPath(
                                        clipper: OrganicBlobClipper(spec),
                                        child: Container(
                                          color: tokens.isDark
                                              ? const Color(0xFF1A2939)
                                              : const Color(0xFFFBF8F1),
                                          alignment: Alignment.center,
                                          padding: const EdgeInsets.all(24),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                width: 52,
                                                height: 52,
                                                alignment: Alignment.center,
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  gradient: LinearGradient(
                                                    begin: Alignment.topLeft,
                                                    end: Alignment.bottomRight,
                                                    colors: [
                                                      tokens.bubbleSky,
                                                      tokens.bubbleLavender,
                                                    ],
                                                  ),
                                                ),
                                                child: const Icon(
                                                  LucideIcons.lock,
                                                  size: 22,
                                                  color: Color(0xFF253849),
                                                ),
                                              ),
                                              const SizedBox(height: 14),
                                              Text(
                                                isVi
                                                    ? 'Thư hẹn giờ'
                                                    : 'Time Capsule',
                                                style: JotlookTypography.title(
                                                  tokens.textPrimary,
                                                ),
                                              ),
                                              if (moment.unlockAt != null) ...[
                                                const SizedBox(height: 6),
                                                Text(
                                                  formatLocalDate(
                                                    DateTime
                                                        .fromMillisecondsSinceEpoch(
                                                      moment.unlockAt!,
                                                      isUtc: true,
                                                    ).toLocal(),
                                                  ),
                                                  style:
                                                      JotlookTypography.numeric(
                                                    tokens.textSecondary,
                                                    size: 13,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                      IgnorePointer(
                                        child: CustomPaint(
                                          painter: LivingBubbleOverlayPainter(
                                            path: path,
                                            tokens: tokens,
                                            rimThickness: 1.8,
                                            intensity: 0.78,
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                }
                                return InteractiveViewer(
                                  minScale: 1.0,
                                  maxScale: 3.0,
                                  child: LiveMemoryDroplet(
                                    moment: moment,
                                    isVi: isVi,
                                    cacheWidth: 1080,
                                    rimThickness: 1.8,
                                    rimIntensity: 0.85,
                                    showOneTimeHoldHint: !_seenLiveHoldHint,
                                    onLiveHoldStarted: _markLiveHoldHintSeen,
                                    externalPlaying: _playingLiveToggle,
                                    onPlaybackFinished: () {
                                      if (mounted && _playingLiveToggle) {
                                        setState(
                                          () => _playingLiveToggle = false,
                                        );
                                      }
                                    },
                                  ),
                                );
                              },
                            ),
                          ),
                          if (!sealed && moment.caption.trim().isNotEmpty) ...[
                            const SizedBox(height: 22),
                            Text(
                              moment.caption.trim(),
                              textAlign: TextAlign.center,
                              style: JotlookTypography.bodyLarge(
                                tokens.textPrimary,
                              ),
                            ),
                          ],
                          if (!sealed && moment.hasAudio) ...[
                            const SizedBox(height: 14),
                            JotlookAudioWavePill(
                              momentId: moment.id,
                              relativeAudioPath: moment.audioPath!,
                              isVi: isVi,
                            ),
                          ],
                          if (_recordingAudio) ...[
                            const SizedBox(height: 14),
                            JotlookButton(
                              label: isVi
                                  ? 'Dừng ghi âm (${_recordSec}s)'
                                  : 'Stop recording (${_recordSec}s)',
                              icon: LucideIcons.square,
                              size: JotlookButtonSize.sm,
                              onPressed: () => _finishAudioRecord(moment),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Bottom Actions: ONLY Favorite | Share | More (pure borderless glyphs)
              IgnorePointer(
                ignoring: !_controlsVisible,
                child: AnimatedOpacity(
                  opacity: _controlsVisible ? 1.0 : 0.0,
                  duration: fadeDur,
                  curve: kEditorialCurve,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(28, 8, 28, 18),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        if (!sealed)
                          StrokeIconButton(
                            icon: LucideIcons.heart,
                            color: moment.isFavorite
                                ? tokens.brandAccent
                                : tokens.textPrimary,
                            size: 23,
                            tooltip: isVi ? 'Yêu thích' : 'Favorite',
                            onTap: () => _toggleFavorite(moment),
                          ),
                        if (!sealed)
                          StrokeIconButton(
                            icon: LucideIcons.share2,
                            color: tokens.textPrimary,
                            size: 22,
                            tooltip: isVi ? 'Chia sẻ' : 'Share',
                            onTap: () => _shareMoment(moment, isVi),
                          ),
                        StrokeIconButton(
                          icon: LucideIcons.ellipsis,
                          color: tokens.textPrimary,
                          size: 23,
                          tooltip: isVi ? 'Thêm tùy chọn' : 'More',
                          onTap: () => _openMoreSheet(moment, isVi),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
