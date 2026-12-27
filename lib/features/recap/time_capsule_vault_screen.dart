import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/security/memory_access_policy.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../data/models/moment.dart';
import '../../data/repositories/v5_extras_repository.dart';
import '../../services/audio_bite_service.dart';
import '../../services/notification_service.dart';
import '../../state/app_providers.dart';
import '../calendar/day_timeline_screen.dart';
import '../calendar/v5_photo_actions_sheet.dart';

/// V5 Hộp thời gian (Time Capsule Letters Vault):
/// - Distinguishes Pending (`Đang chờ`), Ready to Open (`Đến hạn mở`), and
///   Opened (`Đã mở`) letters cleanly
/// - Reveals letter text ONLY when the open date arrives
/// - Keeps original photos intact inside the user's library
/// - Explicitly clarifies this is an on-device date reminder (not tamper-proof)
/// - Also supports legacy `moments.unlock_at` sealed capsules safely
class TimeCapsuleVaultScreen extends ConsumerStatefulWidget {
  const TimeCapsuleVaultScreen({super.key});

  @override
  ConsumerState<TimeCapsuleVaultScreen> createState() =>
      _TimeCapsuleVaultScreenState();
}

class _TimeCapsuleVaultScreenState
    extends ConsumerState<TimeCapsuleVaultScreen> {
  List<TimeCapsuleLetter> _letters = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  Future<void> _reload() async {
    try {
      final activeSpaceId = ref.read(settingsControllerProvider).activeSpaceId;
      final viewAll = ref.read(settingsControllerProvider).viewAllSpaces;
      final rows = await ref
          .read(v5ExtrasRepositoryProvider)
          .getAllCapsules(spaceId: viewAll ? null : activeSpaceId);
      if (mounted) {
        setState(() => _letters = rows);
      }
    } catch (_) {
      // Gracefully render legacy moments when databaseProvider is omitted in isolated tests.
    }
  }

  Future<void> _createNewLetter(List<Moment> visible, bool isVi) async {
    if (visible.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isVi
                ? 'Hãy chụp một ảnh trước để gửi vào Hộp thời gian.'
                : 'Take a photo first to create a Time Capsule letter.',
          ),
        ),
      );
      return;
    }
    final tokens = context.tokens;
    final picked = await showJotlookFrostedSheet<Moment>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const JotlookSheetHandle(),
              Text(
                isVi ? 'Chọn ảnh đính kèm thư' : 'Pick a photo for your letter',
                style: JotlookTypography.title(tokens.textPrimary),
              ),
              const SizedBox(height: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: GridView.builder(
                  shrinkWrap: true,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemCount: visible.length,
                  itemBuilder: (_, idx) {
                    final m = visible[idx];
                    return GestureDetector(
                      onTap: () => Navigator.pop(ctx, m),
                      child: ClipRRect(
                        borderRadius: JotlookRadius.brMd,
                        child: RelativeImage(
                          relativePath: m.thumbPath,
                          cacheWidth: 200,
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
    if (picked == null || !mounted) return;
    await V5PhotoActions.openTimeCapsuleComposer(
      context: context,
      ref: ref,
      moment: picked,
      isVi: isVi,
    );
    await _reload();
  }

  Future<void> _openLetter(TimeCapsuleLetter letter) async {
    HapticFeedback.mediumImpact();
    await ref.read(v5ExtrasRepositoryProvider).markCapsuleOpened(letter.id);
    unawaited(NotificationService.instance.cancelUnlockNotification(letter.id));
    await _reload();
  }

  Future<void> _deleteLetter(TimeCapsuleLetter letter, bool isVi) async {
    final ok = await showJotlookConfirmSheet(
      context: context,
      title: isVi ? 'Hủy thư thời gian này?' : 'Delete this Time Capsule?',
      message: isVi
          ? 'Ảnh gốc của bạn vẫn được giữ nguyên trong thư viện.'
          : 'Your original photo remains safely in your library.',
      cancelLabel: isVi ? 'Không' : 'Cancel',
      confirmLabel: isVi ? 'Xóa thư' : 'Delete',
      isDestructive: true,
    );
    if (!ok) return;
    await ref.read(v5ExtrasRepositoryProvider).deleteCapsule(letter.id);
    unawaited(NotificationService.instance.cancelUnlockNotification(letter.id));
    await _reload();
  }

  Future<void> _unsealLegacyMoment(Moment moment) async {
    HapticFeedback.mediumImpact();
    final unsealed = moment.copyWith(
      clearUnlockAt: true,
      updatedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
    );
    await ref.read(momentsControllerProvider.notifier).updateMoment(unsealed);
    unawaited(NotificationService.instance.cancelUnlockNotification(moment.id));
    if (moment.hasAudio) {
      unawaited(
        AudioBiteService.instance.togglePlayback(
          momentId: moment.id,
          relativeAudioPath: moment.audioPath!,
        ),
      );
    }
    if (mounted) {
      await Navigator.of(context).push(
        JotlookPageRoute(
          direction: JotlookSlideDirection.fromRight,
          builder: (_) => DayTimelineScreen(initialLocalDate: moment.localDate),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final settings = ref.watch(settingsControllerProvider);
    final isVi = AppL10n.of(context, settings.language).isVi;
    final allMoments = ref.watch(momentsControllerProvider).value ?? const [];
    final visible = MemoryAccessPolicy.filterVisible(
      allMoments,
      MemoryAccessContext(isAppLocked: false),
    );
    final byId = {for (final m in allMoments) m.id: m};

    final readyLetters = _letters.where((l) => l.isReadyToOpen).toList();
    final pendingLetters = _letters.where((l) => l.isPending).toList();
    final openedLetters = _letters.where((l) => l.isOpened).toList();

    final legacyReady = allMoments.where((m) => m.isReadyToUnseal).toList();
    final legacyPending = allMoments.where((m) => m.isTimeLocked).toList();
    final hasAny = _letters.isNotEmpty ||
        legacyReady.isNotEmpty ||
        legacyPending.isNotEmpty;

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
                isVi ? 'Hộp thời gian' : 'Time Capsule',
                style: JotlookTypography.title(tokens.textPrimary),
              ),
              right: StrokeIconButton(
                icon: LucideIcons.plus,
                tooltip: isVi ? 'Viết thư mới' : 'New letter',
                onTap: () => unawaited(_createNewLetter(visible, isVi)),
              ),
            ),
            Expanded(
              child: !hasAny
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              isVi
                                  ? 'Hẹn ngày xem lại một khoảnh khắc và lời nhắn trên máy.'
                                  : 'Schedule a photo and letter to revisit on a future date.',
                              textAlign: TextAlign.center,
                              style:
                                  JotlookTypography.body(tokens.textSecondary),
                            ),
                            const SizedBox(height: 16),
                            JotlookButton(
                              label: isVi ? 'Viết thư mới' : 'Write a letter',
                              icon: LucideIcons.mail,
                              onPressed: () =>
                                  unawaited(_createNewLetter(visible, isVi)),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                      children: [
                        Text(
                          isVi
                              ? 'Hẹn ngày mở trên thiết bị này. Ảnh gốc luôn ở trong thư viện.'
                              : 'On-device date reminders. Original photos stay in your library.',
                          style: JotlookTypography.caption(tokens.textSecondary),
                        ),
                        const SizedBox(height: 16),

                        // Due / Ready to open
                        if (readyLetters.isNotEmpty || legacyReady.isNotEmpty) ...[
                          Text(
                            isVi ? 'Đến hạn mở' : 'Ready to open',
                            style: JotlookTypography.label(tokens.textPrimary),
                          ),
                          const SizedBox(height: 10),
                          for (final l in readyLetters)
                            _buildV5LetterCard(
                              letter: l,
                              moment: byId[l.momentId],
                              tokens: tokens,
                              isVi: isVi,
                            ),
                          for (final m in legacyReady)
                            _buildLegacyCard(
                              moment: m,
                              isReady: true,
                              tokens: tokens,
                              isVi: isVi,
                            ),
                          const SizedBox(height: 16),
                        ],

                        // Pending future letters
                        if (pendingLetters.isNotEmpty ||
                            legacyPending.isNotEmpty) ...[
                          Text(
                            isVi ? 'Thư đang chờ' : 'Pending',
                            style: JotlookTypography.label(tokens.textSecondary),
                          ),
                          const SizedBox(height: 10),
                          for (final l in pendingLetters)
                            _buildV5LetterCard(
                              letter: l,
                              moment: byId[l.momentId],
                              tokens: tokens,
                              isVi: isVi,
                            ),
                          for (final m in legacyPending)
                            _buildLegacyCard(
                              moment: m,
                              isReady: false,
                              tokens: tokens,
                              isVi: isVi,
                            ),
                          const SizedBox(height: 16),
                        ],

                        // Opened letters
                        if (openedLetters.isNotEmpty) ...[
                          Text(
                            isVi ? 'Thư đã mở' : 'Opened',
                            style: JotlookTypography.label(tokens.textSecondary),
                          ),
                          const SizedBox(height: 10),
                          for (final l in openedLetters)
                            _buildV5LetterCard(
                              letter: l,
                              moment: byId[l.momentId],
                              tokens: tokens,
                              isVi: isVi,
                            ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildV5LetterCard({
    required TimeCapsuleLetter letter,
    required Moment? moment,
    required JotlookThemeTokens tokens,
    required bool isVi,
  }) {
    final dt = letter.unlockLocalDateTime;
    final dateStr =
        '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: JotlookRadius.brLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (moment != null && !moment.isSealed)
                ClipRRect(
                  borderRadius: JotlookRadius.brMd,
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: RelativeImage(
                      relativePath: moment.thumbPath,
                      cacheWidth: 120,
                    ),
                  ),
                )
              else
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: tokens.surfaceSecondary,
                    borderRadius: JotlookRadius.brMd,
                  ),
                  child: Icon(
                    letter.isOpened ? LucideIcons.mailOpen : LucideIcons.lock,
                    size: 20,
                    color: tokens.textSecondary,
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      letter.isOpened
                          ? (isVi ? 'Đã mở · $dateStr' : 'Opened · $dateStr')
                          : letter.isReadyToOpen
                              ? (isVi
                                  ? 'Đến hạn mở ($dateStr)'
                                  : 'Ready to open ($dateStr)')
                              : (isVi ? 'Mở ngày $dateStr' : 'Opens $dateStr'),
                      style: JotlookTypography.label(tokens.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      letter.isPending
                          ? (isVi
                              ? 'Nội dung thư được ẩn cho đến ngày hẹn.'
                              : 'Letter content stays hidden until open date.')
                          : (letter.isOpened
                              ? (letter.message.isNotEmpty
                                  ? letter.message
                                  : (isVi ? '(Không có lời nhắn)' : '(No message)'))
                              : (isVi
                                  ? 'Chạm nút bên dưới để đọc thư.'
                                  : 'Tap below to open your letter.')),
                      style: JotlookTypography.body(
                        letter.isOpened
                            ? tokens.textPrimary
                            : tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              StrokeIconButton(
                icon: LucideIcons.trash2,
                size: 18,
                color: tokens.textMuted,
                tooltip: isVi ? 'Xóa thư' : 'Delete',
                onTap: () => unawaited(_deleteLetter(letter, isVi)),
              ),
            ],
          ),
          if (letter.isReadyToOpen) ...[
            const SizedBox(height: 12),
            JotlookButton(
              label: isVi ? 'Mở thư ngay' : 'Open letter',
              icon: LucideIcons.mailOpen,
              fullWidth: true,
              onPressed: () => unawaited(_openLetter(letter)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLegacyCard({
    required Moment moment,
    required bool isReady,
    required JotlookThemeTokens tokens,
    required bool isVi,
  }) {
    final dt = moment.unlockDateTime;
    final dateStr = dt != null
        ? '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}'
        : '';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: JotlookRadius.brLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isReady ? LucideIcons.mailOpen : LucideIcons.lock,
                size: 20,
                color: tokens.textPrimary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isReady
                      ? (isVi
                          ? 'Thư cũ từ ${moment.localDate} đã đến hạn'
                          : 'Sealed letter from ${moment.localDate} is ready')
                      : (isVi
                          ? 'Thư cũ từ ${moment.localDate} · Mở $dateStr'
                          : 'Sealed from ${moment.localDate} · Opens $dateStr'),
                  style: JotlookTypography.body(tokens.textPrimary),
                ),
              ),
            ],
          ),
          if (isReady) ...[
            const SizedBox(height: 12),
            JotlookButton(
              label: isVi ? 'Mở niêm phong ngay' : 'Unseal Now',
              fullWidth: true,
              onPressed: () => unawaited(_unsealLegacyMoment(moment)),
            ),
          ],
        ],
      ),
    );
  }
}
