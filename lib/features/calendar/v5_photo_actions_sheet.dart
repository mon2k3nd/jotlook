import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/security/memory_access_policy.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../data/models/moment.dart';
import '../../data/repositories/chain_fusion_repository.dart';
import '../../data/repositories/v5_extras_repository.dart';
import '../../services/audio_bite_service.dart';
import '../../services/device_gallery_sync_service.dart';
import '../../services/media_storage_service.dart';
import '../../services/notification_service.dart';
import '../../state/app_providers.dart';
import '../recap/then_and_now_screen.dart';

/// Shared V5 photo detail actions (Download, Note/Mood/Album/Voice, Then & Now,
/// Time Capsule letter, Export Original, Share without private audio, Delete + Undo).
class V5PhotoActions {
  const V5PhotoActions._();

  /// Downloads a copy of the photo to the device gallery cleanly.
  static Future<void> downloadPhoto({
    required BuildContext context,
    required WidgetRef ref,
    required Moment moment,
    required bool isVi,
  }) async {
    final ctx = MemoryAccessContext(isAppLocked: false);
    if (!MemoryAccessPolicy.canExportPlaintextMedia(moment, ctx)) return;
    HapticFeedback.lightImpact();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final uri = await DeviceGallerySyncService.instance
          .syncMomentToDeviceGallery(
        moment: moment,
        saveToDeviceGallery: true,
      );
      if (uri != null && uri.isNotEmpty) {
        await ref.read(momentRepositoryProvider).updateMoment(
              moment.copyWith(deviceGalleryUri: uri),
            );
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              isVi ? 'Đã lưu ảnh vào thư viện máy.' : 'Saved photo to gallery.',
            ),
          ),
        );
      } else if (context.mounted) {
        await exportOriginal(context: context, moment: moment, isVi: isVi);
      }
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            isVi
                ? 'Không thể lưu vào thư viện máy.'
                : 'Could not save to gallery.',
          ),
        ),
      );
    }
  }

  /// Exports the uncropped original photo (`originals/<id>.jpg`) via OS sheet.
  static Future<void> exportOriginal({
    required BuildContext context,
    required Moment moment,
    required bool isVi,
  }) async {
    final ctx = MemoryAccessContext(isAppLocked: false);
    if (!MemoryAccessPolicy.canExportPlaintextMedia(moment, ctx)) return;
    final rel = moment.hasUncroppedOriginal
        ? moment.originalImagePath!
        : moment.imagePath;
    final file = await MediaStorageService.instance.resolveFile(rel);
    if (!file.existsSync()) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isVi ? 'Không tìm thấy tệp ảnh gốc.' : 'Original file not found.',
            ),
          ),
        );
      }
      return;
    }
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: isVi ? 'Ảnh gốc Jotlook' : 'Jotlook Original Photo',
      ),
    );
  }

  /// Shares the photo via the OS share sheet. NEVER auto-attaches private audio.
  static Future<void> sharePhoto({
    required BuildContext context,
    required Moment moment,
    required bool isVi,
  }) async {
    final ctx = MemoryAccessContext(isAppLocked: false);
    if (!MemoryAccessPolicy.canExportPlaintextMedia(moment, ctx)) return;
    final file = await MediaStorageService.instance.resolveFile(moment.imagePath);
    if (!file.existsSync()) {
      if (context.mounted) {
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
        text: moment.caption.trim().isNotEmpty ? moment.caption.trim() : null,
      ),
    );
  }

  /// Opens the clean 6-action V5 More (`⋯`) bottom sheet for a moment.
  static Future<void> openMoreMenu({
    required BuildContext context,
    required WidgetRef ref,
    required Moment moment,
    required bool isVi,
    VoidCallback? onDeleted,
  }) async {
    final tokens = context.tokens;
    HapticFeedback.selectionClick();

    await showJotlookFrostedSheet<void>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const JotlookSheetHandle(),
              _sheetRow(
                tokens: tokens,
                icon: LucideIcons.pencil,
                label: isVi ? 'Ghi chú & cảm xúc' : 'Note & Mood',
                onTap: () {
                  Navigator.pop(sheetCtx);
                  unawaited(
                    openNoteMoodAudioSheet(
                      context: context,
                      ref: ref,
                      moment: moment,
                      isVi: isVi,
                    ),
                  );
                },
              ),
              _sheetRow(
                tokens: tokens,
                icon: LucideIcons.layers,
                label: isVi ? 'Ngày ấy và bây giờ' : 'Then & Now',
                onTap: () {
                  Navigator.pop(sheetCtx);
                  Navigator.of(context).push(
                    JotlookPageRoute(
                      direction: JotlookSlideDirection.fromRight,
                      builder: (_) => ThenAndNowScreen(anchorMoment: moment),
                    ),
                  );
                },
              ),
              _sheetRow(
                tokens: tokens,
                icon: LucideIcons.mail,
                label: isVi ? 'Hộp thời gian' : 'Time Capsule',
                onTap: () {
                  Navigator.pop(sheetCtx);
                  unawaited(
                    openTimeCapsuleComposer(
                      context: context,
                      ref: ref,
                      moment: moment,
                      isVi: isVi,
                    ),
                  );
                },
              ),
              _sheetRow(
                tokens: tokens,
                icon: LucideIcons.download,
                label: isVi ? 'Xuất bản gốc' : 'Export original',
                onTap: () {
                  Navigator.pop(sheetCtx);
                  unawaited(
                    exportOriginal(context: context, moment: moment, isVi: isVi),
                  );
                },
              ),
              _sheetRow(
                tokens: tokens,
                icon: LucideIcons.share2,
                label: isVi ? 'Chia sẻ' : 'Share',
                onTap: () {
                  Navigator.pop(sheetCtx);
                  unawaited(
                    sharePhoto(context: context, moment: moment, isVi: isVi),
                  );
                },
              ),
              Divider(height: 16, thickness: 0.75, color: tokens.hairline),
              _sheetRow(
                tokens: tokens,
                icon: LucideIcons.trash2,
                label: isVi ? 'Xóa ảnh' : 'Delete photo',
                destructive: true,
                onTap: () {
                  Navigator.pop(sheetCtx);
                  unawaited(
                    confirmDeleteWithUndo(
                      context: context,
                      ref: ref,
                      moment: moment,
                      isVi: isVi,
                      onDeleted: onDeleted,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Confirmation dialog + soft-delete to 30-day Trash + immediate Undo SnackBar.
  static Future<void> confirmDeleteWithUndo({
    required BuildContext context,
    required WidgetRef ref,
    required Moment moment,
    required bool isVi,
    VoidCallback? onDeleted,
  }) async {
    final confirmed = await showJotlookConfirmSheet(
      context: context,
      title: isVi ? 'Xóa ảnh này?' : 'Delete this photo?',
      message: isVi
          ? 'Ảnh sẽ chuyển vào Thùng rác 30 ngày và bạn có thể hoàn tác ngay.'
          : 'This photo moves to Trash for 30 days and can be undone immediately.',
      cancelLabel: isVi ? 'Hủy' : 'Cancel',
      confirmLabel: isVi ? 'Xóa' : 'Delete',
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    await ref.read(momentsControllerProvider.notifier).deleteMoment(moment);
    onDeleted?.call();
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        content: Text(isVi ? 'Đã chuyển vào Thùng rác.' : 'Moved to Trash.'),
        action: SnackBarAction(
          label: isVi ? 'Hoàn tác' : 'Undo',
          onPressed: () {
            unawaited(
              ref.read(trashControllerProvider.notifier).restore(moment.id),
            );
          },
        ),
      ),
    );
  }

  /// V5 Note, Mood, Album & Voice Message sheet:
  /// - Short note, toggleable mood, add/remove Album
  /// - Asks microphone permission ONLY after user taps `Ghi âm`
  /// - Playback, re-record, cancel, delete; denying mic still saves text
  static Future<void> openNoteMoodAudioSheet({
    required BuildContext context,
    required WidgetRef ref,
    required Moment moment,
    required bool isVi,
  }) async {
    final chainRepo = ref.read(chainFusionRepositoryProvider);
    final chains = await chainRepo.getAllChains();
    final initialChainIds = <String>{};
    for (final c in chains) {
      final items = await chainRepo.getItemsForChain(c.id);
      if (items.any((i) => i.momentId == moment.id)) {
        initialChainIds.add(c.id);
      }
    }
    if (!context.mounted) return;

    await showJotlookFrostedSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _NoteMoodAudioSheetBody(
        moment: moment,
        chains: chains,
        initialChainIds: initialChainIds,
        isVi: isVi,
      ),
    );
  }

  /// V5 Time Capsule Letter composer:
  /// - Original photo stays visible in library; only letter stays sealed until date
  /// - Clearly states on-device date reminder (not tamper-proof clock lock)
  /// - Asks notification permission ONLY when user enables reminder switch
  static Future<void> openTimeCapsuleComposer({
    required BuildContext context,
    required WidgetRef ref,
    required Moment moment,
    required bool isVi,
  }) async {
    await showJotlookFrostedSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _TimeCapsuleComposerBody(
        moment: moment,
        isVi: isVi,
      ),
    );
  }

  static Widget _sheetRow({
    required JotlookThemeTokens tokens,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool destructive = false,
  }) {
    final fg = destructive ? tokens.error : tokens.textPrimary;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Icon(icon, size: 21, color: fg),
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
}

class _NoteMoodAudioSheetBody extends ConsumerStatefulWidget {
  const _NoteMoodAudioSheetBody({
    required this.moment,
    required this.chains,
    required this.initialChainIds,
    required this.isVi,
  });

  final Moment moment;
  final List<MemoryChain> chains;
  final Set<String> initialChainIds;
  final bool isVi;

  @override
  ConsumerState<_NoteMoodAudioSheetBody> createState() =>
      _NoteMoodAudioSheetBodyState();
}

class _NoteMoodAudioSheetBodyState
    extends ConsumerState<_NoteMoodAudioSheetBody> {
  late final TextEditingController _captionCtrl;
  int? _moodLevel;
  late Set<String> _selectedChainIds;
  String? _audioRelPath;
  bool _recording = false;
  int _recordSec = 0;
  Timer? _recTimer;
  String? _micDeniedMessage;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _captionCtrl = TextEditingController(text: widget.moment.caption);
    _moodLevel = widget.moment.moodLevel;
    _selectedChainIds = Set<String>.from(widget.initialChainIds);
    _audioRelPath = widget.moment.audioPath;
  }

  @override
  void dispose() {
    _recTimer?.cancel();
    if (_recording) {
      unawaited(AudioBiteService.instance.stopRecording());
    }
    unawaited(AudioBiteService.instance.stopPlayback());
    _captionCtrl.dispose();
    super.dispose();
  }

  Future<void> _startVoiceRecord() async {
    setState(() => _micDeniedMessage = null);
    // Ask microphone permission ONLY after user explicitly taps Record!
    final status = await Permission.microphone.request();
    if (!mounted) return;
    if (!status.isGranted) {
      setState(() {
        _micDeniedMessage = widget.isVi
            ? 'Quyền micro bị từ chối. Bạn vẫn có thể lưu ghi chú và cảm xúc.'
            : 'Microphone denied. You can still save your note and mood.';
      });
      return;
    }
    await AudioBiteService.instance.stopPlayback();
    final started =
        await AudioBiteService.instance.startRecording(widget.moment.id);
    if (started == null || !mounted) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _recording = true;
      _recordSec = 1;
    });
    _recTimer?.cancel();
    _recTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || !_recording) {
        t.cancel();
        return;
      }
      if (_recordSec >= 15) {
        t.cancel();
        unawaited(_stopVoiceRecord());
      } else {
        setState(() => _recordSec++);
      }
    });
  }

  Future<void> _stopVoiceRecord({bool discard = false}) async {
    _recTimer?.cancel();
    final saved = await AudioBiteService.instance.stopRecording();
    if (!mounted) return;
    setState(() {
      _recording = false;
      _recordSec = 0;
      if (!discard && saved != null && saved.isNotEmpty) {
        _audioRelPath = saved;
      }
    });
    if (discard && saved != null && saved != widget.moment.audioPath) {
      unawaited(
        MediaStorageService.instance.deleteMomentMedia(
          relativeImagePath: '',
          relativeThumbPath: '',
          relativeAudioPath: saved,
        ),
      );
    }
  }

  Future<void> _deleteVoiceMemo() async {
    await AudioBiteService.instance.stopPlayback();
    setState(() => _audioRelPath = null);
  }

  Future<void> _saveAll() async {
    if (_saving) return;
    setState(() => _saving = true);
    if (_recording) {
      await _stopVoiceRecord();
    }
    final oldAudio = widget.moment.audioPath;
    final removedOldAudio =
        oldAudio != null && oldAudio.isNotEmpty && _audioRelPath == null;

    final updated = widget.moment.copyWith(
      caption: _captionCtrl.text.trim(),
      moodLevel: _moodLevel,
      clearMoodLevel: _moodLevel == null,
      audioPath: _audioRelPath,
      clearAudio: _audioRelPath == null,
      updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
    );
    await ref.read(momentsControllerProvider.notifier).updateMoment(updated);

    if (removedOldAudio) {
      unawaited(
        MediaStorageService.instance.deleteMomentMedia(
          relativeImagePath: '',
          relativeThumbPath: '',
          relativeAudioPath: oldAudio,
        ),
      );
    }

    // Update album links cleanly without duplicating media files
    final chainRepo = ref.read(chainFusionRepositoryProvider);
    for (final c in widget.chains) {
      final had = widget.initialChainIds.contains(c.id);
      final nowHas = _selectedChainIds.contains(c.id);
      if (!had && nowHas) {
        await chainRepo.addMomentToChain(
          chainId: c.id,
          momentId: widget.moment.id,
        );
      } else if (had && !nowHas) {
        await chainRepo.removeMomentFromChain(
          chainId: c.id,
          momentId: widget.moment.id,
        );
      }
    }

    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isVi = widget.isVi;
    final hasVoice = _audioRelPath != null && _audioRelPath!.isNotEmpty;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const JotlookSheetHandle(),
            Text(
              isVi ? 'Ghi chú & cảm xúc' : 'Note & Mood',
              style: JotlookTypography.title(tokens.textPrimary),
            ),
            const SizedBox(height: 14),
            JotlookTextField(
              controller: _captionCtrl,
              hintText: isVi ? 'Viết một dòng kỷ niệm...' : 'Write a short note...',
              maxLength: 200,
              maxLines: 3,
            ),
            const SizedBox(height: 18),
            Text(
              isVi ? 'Cảm xúc' : 'Mood',
              style: JotlookTypography.label(tokens.textSecondary),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final mood in MomentMood.values)
                  _SelectableChip(
                    label: mood.label(isVi),
                    icon: mood.icon,
                    selected: _moodLevel == mood.level,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() {
                        _moodLevel = _moodLevel == mood.level ? null : mood.level;
                      });
                    },
                  ),
              ],
            ),
            if (widget.chains.isNotEmpty) ...[
              const SizedBox(height: 18),
              Text(
                'Album',
                style: JotlookTypography.label(tokens.textSecondary),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in widget.chains)
                    _SelectableChip(
                      label: c.name,
                      selected: _selectedChainIds.contains(c.id),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() {
                          if (_selectedChainIds.contains(c.id)) {
                            _selectedChainIds.remove(c.id);
                          } else {
                            _selectedChainIds.add(c.id);
                          }
                        });
                      },
                    ),
                ],
              ),
            ],
            if (AudioBiteService.instance.isSupported) ...[
              const SizedBox(height: 18),
              Text(
                isVi ? 'Lời nhắn âm thanh' : 'Voice message',
                style: JotlookTypography.label(tokens.textSecondary),
              ),
              const SizedBox(height: 10),
              if (_recording)
                Row(
                  children: [
                    Expanded(
                      child: JotlookButton(
                        label: isVi ? 'Dừng ghi (${_recordSec}s)' : 'Stop (${_recordSec}s)',
                        icon: LucideIcons.square,
                        onPressed: () => unawaited(_stopVoiceRecord()),
                      ),
                    ),
                    const SizedBox(width: 10),
                    JotlookButton(
                      label: isVi ? 'Hủy' : 'Cancel',
                      variant: JotlookButtonVariant.outline,
                      onPressed: () =>
                          unawaited(_stopVoiceRecord(discard: true)),
                    ),
                  ],
                )
              else if (hasVoice)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ValueListenableBuilder<String?>(
                      valueListenable:
                          AudioBiteService.instance.playingMomentId,
                      builder: (_, playingId, _) {
                        final isPlaying = playingId == widget.moment.id;
                        return JotlookButton(
                          label: isPlaying
                              ? (isVi ? 'Dừng nghe' : 'Stop')
                              : (isVi ? 'Nghe lại' : 'Play'),
                          icon:
                              isPlaying ? LucideIcons.square : LucideIcons.play,
                          size: JotlookButtonSize.sm,
                          variant: JotlookButtonVariant.secondary,
                          onPressed: () => unawaited(
                            AudioBiteService.instance.togglePlayback(
                              momentId: widget.moment.id,
                              relativeAudioPath: _audioRelPath!,
                            ),
                          ),
                        );
                      },
                    ),
                    JotlookButton(
                      label: isVi ? 'Thu lại' : 'Re-record',
                      icon: LucideIcons.mic,
                      size: JotlookButtonSize.sm,
                      variant: JotlookButtonVariant.outline,
                      onPressed: _startVoiceRecord,
                    ),
                    JotlookButton(
                      label: isVi ? 'Xóa' : 'Delete',
                      icon: LucideIcons.trash2,
                      size: JotlookButtonSize.sm,
                      variant: JotlookButtonVariant.ghost,
                      onPressed: _deleteVoiceMemo,
                    ),
                  ],
                )
              else
                JotlookButton(
                  label: isVi ? 'Ghi âm lời nhắn' : 'Record voice memo',
                  icon: LucideIcons.mic,
                  variant: JotlookButtonVariant.outline,
                  onPressed: _startVoiceRecord,
                ),
              if (_micDeniedMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  _micDeniedMessage!,
                  style: JotlookTypography.caption(tokens.textSecondary),
                ),
              ],
            ],
            const SizedBox(height: 22),
            JotlookButton(
              label: isVi ? 'Lưu thay đổi' : 'Save',
              fullWidth: true,
              loading: _saving,
              onPressed: _saving ? null : _saveAll,
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeCapsuleComposerBody extends ConsumerStatefulWidget {
  const _TimeCapsuleComposerBody({
    required this.moment,
    required this.isVi,
  });

  final Moment moment;
  final bool isVi;

  @override
  ConsumerState<_TimeCapsuleComposerBody> createState() =>
      _TimeCapsuleComposerBodyState();
}

class _TimeCapsuleComposerBodyState
    extends ConsumerState<_TimeCapsuleComposerBody> {
  final TextEditingController _msgCtrl = TextEditingController();
  late DateTime _unlockDate;
  bool _notify = false;
  bool _saving = false;
  String? _notifyNote;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _unlockDate = DateTime(now.year, now.month + 1, now.day);
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: _unlockDate.isBefore(tomorrow) ? tomorrow : _unlockDate,
      firstDate: tomorrow,
      lastDate: DateTime(now.year + 25, 12, 31),
      builder: (dCtx, child) => Theme(
        data: jotlookPickerTheme(dCtx),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _unlockDate = picked);
    }
  }

  Future<void> _toggleNotify(bool next) async {
    if (!next) {
      setState(() {
        _notify = false;
        _notifyNote = null;
      });
      return;
    }
    // Ask notification permission ONLY when user enables unlock reminder
    final granted = await NotificationService.instance.requestPermission();
    if (!mounted) return;
    if (granted) {
      setState(() {
        _notify = true;
        _notifyNote = null;
      });
    } else {
      setState(() {
        _notify = false;
        _notifyNote = widget.isVi
            ? 'Thông báo bị từ chối — bạn vẫn xem được thư đến hạn trong Hộp thư.'
            : 'Notifications denied — you can still open due letters inside the app.';
      });
    }
  }

  Future<void> _saveLetter() async {
    if (_saving) return;
    setState(() => _saving = true);
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    final unlockLocal =
        DateTime(_unlockDate.year, _unlockDate.month, _unlockDate.day, 9, 0);
    final id = const Uuid().v4();
    final spaceId = ref.read(settingsControllerProvider).activeSpaceId;

    final letter = TimeCapsuleLetter(
      id: id,
      momentId: widget.moment.id,
      spaceId: spaceId,
      message: _msgCtrl.text.trim(),
      unlockAt: unlockLocal.toUtc().millisecondsSinceEpoch,
      notifyEnabled: _notify,
      createdAt: nowMs,
      updatedAt: nowMs,
    );
    await ref.read(v5ExtrasRepositoryProvider).upsertCapsule(letter);

    if (_notify) {
      // Local notification strictly reveals zero letter content!
      unawaited(
        NotificationService.instance.scheduleUnlockNotification(
          momentId: id,
          localDate: widget.moment.localDate,
          unlockAtLocal: unlockLocal,
          isVi: widget.isVi,
        ),
      );
    }

    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          widget.isVi
              ? 'Đã gửi vào Hộp thời gian. Ảnh gốc vẫn ở thư viện của bạn.'
              : 'Saved to Time Capsule. Your original photo stays in the library.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isVi = widget.isVi;
    final dateStr =
        '${_unlockDate.day.toString().padLeft(2, '0')}/${_unlockDate.month.toString().padLeft(2, '0')}/${_unlockDate.year}';

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const JotlookSheetHandle(),
            Text(
              isVi ? 'Gửi vào Hộp thời gian' : 'Time Capsule Letter',
              style: JotlookTypography.title(tokens.textPrimary),
            ),
            const SizedBox(height: 6),
            Text(
              isVi
                  ? 'Đây là hẹn ngày xem lại trên máy. Ảnh gốc vẫn nằm trong thư viện, chỉ lời nhắn sẽ mở vào ngày hẹn.'
                  : 'On-device date reminder. The original photo stays in your library; only your letter waits until the chosen date.',
              style: JotlookTypography.caption(tokens.textSecondary),
            ),
            const SizedBox(height: 16),
            JotlookTextField(
              controller: _msgCtrl,
              hintText: isVi
                  ? 'Viết lời nhắn gửi cho tương lai...'
                  : 'Write a note to your future self...',
              maxLength: 400,
              maxLines: 4,
            ),
            const SizedBox(height: 14),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _pickDate,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                decoration: BoxDecoration(
                  color: tokens.surfaceSecondary,
                  borderRadius: JotlookRadius.brLg,
                ),
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.calendar,
                      size: 18,
                      color: tokens.textPrimary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        isVi ? 'Ngày mở thư' : 'Open date',
                        style: JotlookTypography.body(tokens.textPrimary),
                      ),
                    ),
                    Text(
                      dateStr,
                      style: JotlookTypography.numeric(
                        tokens.textPrimary,
                        size: 15,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(
                isVi ? 'Nhắc vào ngày mở' : 'Remind on open date',
                style: JotlookTypography.body(tokens.textPrimary),
              ),
              subtitle: Text(
                isVi
                    ? 'Thông báo cục bộ không hiển thị nội dung thư.'
                    : 'Local reminder never displays letter contents.',
                style: JotlookTypography.caption(tokens.textSecondary),
              ),
              value: _notify,
              onChanged: (v) => unawaited(_toggleNotify(v)),
            ),
            if (_notifyNote != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  _notifyNote!,
                  style: JotlookTypography.caption(tokens.textSecondary),
                ),
              ),
            const SizedBox(height: 14),
            JotlookButton(
              label: isVi ? 'Hẹn ngày mở thư' : 'Schedule Letter',
              fullWidth: true,
              loading: _saving,
              onPressed: _saving ? null : _saveLetter,
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectableChip extends StatelessWidget {
  const _SelectableChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final bg = selected ? tokens.textPrimary : tokens.surfaceSecondary;
    final fg = selected ? tokens.background : tokens.textPrimary;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: JotlookRadius.brFull,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: JotlookTypography.label(fg).copyWith(fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}
