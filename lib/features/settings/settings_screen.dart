import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../data/models/jotlook_space.dart';
import '../../services/device_gallery_sync_service.dart';
import '../../services/media_storage_service.dart';
import '../../services/notification_service.dart';
import '../../services/security_service.dart';
import '../../state/app_providers.dart';
import '../intelligence/local_intelligence_screen.dart';
import '../security/pin_lock_screen.dart';
import '../spaces/space_manager_screen.dart';
import 'memory_protection_screen.dart';
import 'privacy_policy_screen.dart';
import 'trash_screen.dart';

/// Clean native-list 6-group Settings screen (Complete Simplification Section 9):
/// 1. Camera
/// 2. Nhật ký
/// 3. Giao diện
/// 4. Quyền riêng tư
/// 5. Sao lưu và dữ liệu
/// 6. Giới thiệu
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  static const _kLastBackupAtMs = 'jotlook_last_backup_at_ms';
  bool _busy = false;
  StorageUsageReport? _storageReport;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshStorageUsage();
    });
  }

  Future<void> _refreshStorageUsage() async {
    try {
      final repo = ref.read(momentRepositoryProvider);
      final activePaths = await repo.getAllReferencedMediaPaths();
      final trashed = await repo.getTrash();
      final dbPath = ref.read(databaseProvider).path;
      final report = await MediaStorageService.instance.computeStorageUsage(
        activePaths,
        trashCount: trashed.length,
        databaseFilePath: dbPath,
      );
      if (mounted) setState(() => _storageReport = report);
    } catch (_) {}
  }

  Future<void> _openStorageSheet(AppL10n l10n) async {
    final tokens = context.tokens;
    final isVi = l10n.isVi;
    await _refreshStorageUsage();
    if (!mounted) return;
    final report = _storageReport ??
        const StorageUsageReport(
          photosBytes: 0,
          cacheBytes: 0,
          orphanBytes: 0,
          orphanCount: 0,
        );

    await showJotlookFrostedSheet<void>(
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
                isVi ? 'Dung lượng trên máy' : 'Local Storage',
                style: JotlookTypography.title(tokens.textPrimary),
              ),
              const SizedBox(height: JotlookSpacing.s16),
              JotlookSurfaceCard(
                padding: const EdgeInsets.all(JotlookSpacing.s12),
                child: Column(
                  children: [
                    _storageLine(
                      tokens,
                      isVi ? 'Ảnh & bản gốc' : 'Photos & Originals',
                      StorageUsageReport.formatBytes(report.photosBytes),
                    ),
                    const SizedBox(height: 8),
                    _storageLine(
                      tokens,
                      isVi ? 'Video LIVE' : 'LIVE Videos',
                      StorageUsageReport.formatBytes(report.videosBytes),
                    ),
                    const SizedBox(height: 8),
                    _storageLine(
                      tokens,
                      isVi ? 'Âm thanh' : 'Audio',
                      StorageUsageReport.formatBytes(report.audioBytes),
                    ),
                    const SizedBox(height: 8),
                    _storageLine(
                      tokens,
                      isVi ? 'Cơ sở dữ liệu' : 'Database',
                      StorageUsageReport.formatBytes(report.databaseBytes),
                    ),
                    const SizedBox(height: 8),
                    _storageLine(
                      tokens,
                      isVi ? 'Bộ nhớ đệm & tệp tạm' : 'Cache & Temp',
                      StorageUsageReport.formatBytes(
                        report.cacheBytes + report.orphanBytes,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: JotlookSpacing.s12),
              if (report.reclaimableBytes > 0) ...[
                JotlookButton(
                  label: isVi
                      ? 'Dọn bộ nhớ đệm (${StorageUsageReport.formatBytes(report.reclaimableBytes)})'
                      : 'Clear Cache (${StorageUsageReport.formatBytes(report.reclaimableBytes)})',
                  icon: LucideIcons.eraser,
                  fullWidth: true,
                  onPressed: () async {
                    Navigator.pop(ctx);
                    setState(() => _busy = true);
                    try {
                      final activePaths = await ref
                          .read(momentRepositoryProvider)
                          .getAllReferencedMediaPaths();
                      final freed = await MediaStorageService.instance
                          .clearCacheAndOrphans(activePaths);
                      await _refreshStorageUsage();
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              isVi
                                  ? 'Đã giải phóng ${StorageUsageReport.formatBytes(freed)}.'
                                  : 'Freed ${StorageUsageReport.formatBytes(freed)}.',
                            ),
                          ),
                        );
                      }
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
                ),
                const SizedBox(height: JotlookSpacing.s12),
              ],
              // Duplicate & Blur finder sits cleanly under Storage (V4.0 Section C)!
              JotlookButton(
                label: isVi
                    ? 'Tìm ảnh trùng và ảnh mờ'
                    : 'Find Duplicate & Blurry Photos',
                icon: LucideIcons.scanSearch,
                variant: JotlookButtonVariant.secondary,
                fullWidth: true,
                onPressed: () {
                  Navigator.pop(ctx);
                  Navigator.of(context).push(
                    JotlookPageRoute(
                      direction: JotlookSlideDirection.fromRight,
                      builder: (_) => const LocalIntelligenceScreen(),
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

  Widget _storageLine(JotlookThemeTokens tokens, String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: JotlookTypography.caption(tokens.textMuted)),
        Text(
          value,
          style: JotlookTypography.numeric(
            tokens.textPrimary,
            size: 13,
            weight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Future<void> _restoreFromDeviceGallery(AppL10n l10n) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result =
          await DeviceGallerySyncService.instance.scanAndRecoverDevicePhotos(
        momentRepo: ref.read(momentRepositoryProvider),
        journeyRepo: ref.read(journeyRepositoryProvider),
        requestPermissionIfNeeded: true,
      );
      if (!mounted) return;
      if (result.permissionDenied) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              l10n.isVi
                  ? 'Cần quyền đọc ảnh để quét thư mục Pictures/Jotlook.'
                  : 'Photo access is required to scan Pictures/Jotlook.',
            ),
          ),
        );
        return;
      }
      if (result.restoredCount > 0) {
        await ref.read(journeysControllerProvider.notifier).reload();
        await ref.read(momentsControllerProvider.notifier).reload();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.restoredCount > 0
                ? (l10n.isVi
                    ? 'Đã khôi phục ${result.restoredCount} ảnh từ máy.'
                    : 'Recovered ${result.restoredCount} photo(s) from device.')
                : (l10n.isVi
                    ? 'Mọi ảnh Jotlook trên máy đã có trong nhật ký.'
                    : 'All Jotlook photos on device are already synced.'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Destructive full-vault erase — strictly separated from Clear Cache with
  /// 2-step confirmation clearly summarizing exact scope (V4.0 Section C)!
  Future<void> _deleteAllData(AppL10n l10n) async {
    final repo = ref.read(momentRepositoryProvider);
    final activeMoments = await repo.getAll();
    final trashedMoments = await repo.getTrash();
    final spaces =
        await ref.read(spaceRepositoryProvider).getAll(includeArchived: true);
    final totalCount = activeMoments.length + trashedMoments.length;
    if (!mounted) return;

    final step1 = await showJotlookConfirmSheet(
      context: context,
      title: l10n.isVi ? 'Xóa toàn bộ dữ liệu trên máy?' : 'Delete all local data?',
      message: l10n.isVi
          ? 'Phạm vi xóa: $totalCount ảnh (${trashedMoments.length} trong thùng rác), ${spaces.length} sổ, toàn bộ ghi chú, âm thanh và nhãn trên thiết bị này.'
          : 'Scope: $totalCount photo(s) (${trashedMoments.length} in Trash), ${spaces.length} journal(s), and all notes, audio, and labels on this device.',
      cancelLabel: l10n.cancel,
      confirmLabel: l10n.isVi ? 'Tiếp tục xóa' : 'Continue',
      isDestructive: true,
    );
    if (!step1 || !mounted) return;

    final step2 = await showJotlookConfirmSheet(
      context: context,
      title: l10n.isVi ? 'Xác nhận lần cuối' : 'Final Confirmation',
      message: l10n.isVi
          ? 'Dữ liệu sau khi xóa không thể khôi phục nếu bạn chưa có tệp sao lưu .jlbak ở ngoài máy.'
          : 'This cannot be undone unless you have an external .jlbak backup.',
      cancelLabel: l10n.cancel,
      confirmLabel: l10n.isVi ? 'Xóa vĩnh viễn' : 'Delete Permanently',
      isDestructive: true,
    );
    if (!step2 || !mounted) return;

    unawaited(
      NotificationService.instance.cancelAllUnlockNotifications([
        ...activeMoments,
        ...trashedMoments,
      ]),
    );
    final db = ref.read(databaseProvider);
    await db.transaction((txn) async {
      await txn.delete('memory_chain_items');
      await txn.delete('memory_chains');
      await txn.delete('memory_fusions');
      await txn.delete('memory_reflections');
      await txn.delete('space_moments');
      await txn.delete('pending_writes');
      await txn.delete('backup_records');
      await txn.delete('moments');
      await txn.delete('journeys');
      await txn.delete(
        'spaces',
        where: 'id != ?',
        whereArgs: [JotlookSpace.defaultSpaceId],
      );
    });
    await MediaStorageService.instance.deleteAllMedia();
    final prefs = ref.read(sharedPreferencesProvider);
    await prefs.remove('jotlook_floating_bubble_ids_v1');
    await prefs.remove(_kLastBackupAtMs);
    await ref.read(spacesControllerProvider.notifier).reload();
    await ref.read(journeysControllerProvider.notifier).reload();
    await ref.read(trashControllerProvider.notifier).reload();
    await ref.read(momentsControllerProvider.notifier).reload();
    await _refreshStorageUsage();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            l10n.isVi ? 'Đã xóa toàn bộ dữ liệu trên máy.' : 'All local data deleted.',
          ),
        ),
      );
    }
  }

  Future<void> _togglePinLock(bool enable, AppL10n l10n) async {
    if (!enable) {
      final settings = ref.read(settingsControllerProvider);
      final verified = await Navigator.of(context).push<bool>(
        JotlookPageRoute(
          direction: JotlookSlideDirection.fromBottom,
          builder: (ctx) => PinLockScreen(
            isSetup: false,
            biometricEnabled: settings.biometricEnabled,
            isVi: l10n.isVi,
            onCancel: () => Navigator.pop(ctx, false),
            onSuccess: (_) => Navigator.pop(ctx, true),
          ),
        ),
      );
      if (verified != true || !mounted) return;
      await SecurityService.instance.clearPin();
      await ref
          .read(settingsControllerProvider.notifier)
          .setPinLockEnabled(false);
      await ref
          .read(settingsControllerProvider.notifier)
          .setBiometricEnabled(false);
      return;
    }

    await Navigator.of(context).push(
      JotlookPageRoute(
        direction: JotlookSlideDirection.fromBottom,
        builder: (ctx) => PinLockScreen(
          isSetup: true,
          biometricEnabled: false,
          isVi: l10n.isVi,
          onCancel: () => Navigator.pop(ctx),
          onSuccess: (pin) async {
            await SecurityService.instance.setPin(pin);
            await ref
                .read(settingsControllerProvider.notifier)
                .setPinLockEnabled(true);
            if (ctx.mounted) Navigator.pop(ctx);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final layout = JotlookLayoutInfo.of(context);
    final settings = ref.watch(settingsControllerProvider);
    final l10n = AppL10n.of(context, settings.language);
    final isVi = l10n.isVi;
    final ctrl = ref.read(settingsControllerProvider.notifier);
    final spaces = ref.watch(spacesControllerProvider).value ?? const [];
    final momentsCount =
        (ref.watch(momentsControllerProvider).value ?? const []).length;
    final trashedCount =
        (ref.watch(trashControllerProvider).value ?? const []).length;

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
                l10n.settingsTitle,
                style: JotlookTypography.title(tokens.textPrimary)
                    .copyWith(fontSize: 16),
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
                    JotlookSpacing.s48,
                  ),
                  children: [
                    // 0. Quiet Local-First Identity Summary Header
                    Container(
                      padding: const EdgeInsets.all(14),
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
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.asset(
                              tokens.isDark
                                  ? JotlookBrandTokens.darkIconAsset
                                  : JotlookBrandTokens.lightIconAsset,
                              width: 44,
                              height: 44,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(
                                width: 44,
                                height: 44,
                                color: tokens.surfaceElevated,
                                alignment: Alignment.center,
                                child: Text(
                                  'J',
                                  style: JotlookTypography.title(
                                    tokens.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'Jotlook',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: JotlookTypography.label(
                                          tokens.textPrimary,
                                          weight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Container(
                                      width: 5,
                                      height: 5,
                                      margin: const EdgeInsets.only(top: 3),
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Color(0xFFF57E76),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  isVi
                                      ? '$momentsCount kỷ niệm · 100% lưu cục bộ trên máy'
                                      : '$momentsCount memories · 100% stored on device',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: JotlookTypography.caption(
                                    tokens.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: JotlookSpacing.s24),

                    // 1. V5 Core Priorities: Live, Reduce Motion, Appearance, Storage, Backup
                    _sectionHeader(isVi ? 'Ưu tiên' : 'Essentials', tokens),
                    _settingsGroup(
                      tokens: tokens,
                      children: [
                        if (Platform.isAndroid)
                          _switchRow(
                            tokens: tokens,
                            icon: LucideIcons.circleDot,
                            title: isVi
                                ? 'Chuyển động khi chụp'
                                : 'Motion on capture (Live)',
                            value: settings.livePhotoEnabled,
                            onChanged: ctrl.setLivePhotoEnabled,
                          ),
                        _switchRow(
                          tokens: tokens,
                          icon: LucideIcons.minimize2,
                          title: isVi ? 'Giảm chuyển động' : 'Reduce motion',
                          value: settings.reduceMotionOverride,
                          onChanged: ctrl.setReduceMotionOverride,
                        ),
                        _navRow(
                          tokens: tokens,
                          icon: LucideIcons.hardDrive,
                          title: isVi ? 'Dung lượng' : 'Storage',
                          trailingText: _storageReport != null
                              ? StorageUsageReport.formatBytes(
                                  _storageReport!.totalBytes,
                                )
                              : '—',
                          onTap: () => _openStorageSheet(l10n),
                        ),
                        _navRow(
                          tokens: tokens,
                          icon: LucideIcons.shieldCheck,
                          title: isVi
                              ? 'Sao lưu & khôi phục cục bộ'
                              : 'Local Backup & Restore',
                          onTap: () => Navigator.of(context).push(
                            JotlookPageRoute(
                              direction: JotlookSlideDirection.fromRight,
                              builder: (_) => const MemoryProtectionScreen(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: JotlookSpacing.s24),

                    // 2. Giao diện (Dark #121314 default / Light #F8F8F6 / System)
                    _sectionHeader(
                      isVi ? 'Giao diện' : 'Appearance',
                      tokens,
                    ),
                    JotlookSlidingSegment<AppBrightnessPreference>(
                      value: settings.brightness,
                      height: 40,
                      options: [
                        (AppBrightnessPreference.dark, l10n.brightnessDark),
                        (AppBrightnessPreference.light, l10n.brightnessLight),
                        (AppBrightnessPreference.system, l10n.brightnessSystem),
                      ],
                      onChanged: ctrl.setBrightness,
                    ),
                    const SizedBox(height: JotlookSpacing.s12),
                    _settingsGroup(
                      tokens: tokens,
                      children: [
                        _navRow(
                          tokens: tokens,
                          icon: LucideIcons.globe,
                          title: l10n.sectionLanguage,
                          trailingText: switch (settings.language) {
                            AppLanguagePreference.vi => 'Tiếng Việt',
                            AppLanguagePreference.en => 'English',
                            AppLanguagePreference.system =>
                              l10n.brightnessSystem,
                          },
                          showChevron: false,
                          onTap: () {
                            const order = AppLanguagePreference.values;
                            final next = order[
                                (order.indexOf(settings.language) + 1) %
                                    order.length];
                            ctrl.setLanguage(next);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: JotlookSpacing.s24),

                    // 3. Nâng cao (grouped cleanly so Settings stays short & calm)
                    Theme(
                      data: Theme.of(context).copyWith(
                        dividerColor: Colors.transparent,
                      ),
                      child: ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        childrenPadding: const EdgeInsets.only(top: 4),
                        iconColor: tokens.textSecondary,
                        collapsedIconColor: tokens.textSecondary,
                        title: Text(
                          isVi ? 'Nâng cao' : 'Advanced',
                          style: JotlookTypography.label(
                            tokens.textPrimary,
                            weight: FontWeight.w600,
                          ),
                        ),
                        children: [
                          _settingsGroup(
                            tokens: tokens,
                            children: [
                              _navRow(
                                tokens: tokens,
                                icon: LucideIcons.bookOpen,
                                title: isVi ? 'Quản lý sổ' : 'Spaces',
                                trailingText: '${spaces.length}',
                                onTap: () => Navigator.of(context).push(
                                  JotlookPageRoute(
                                    direction: JotlookSlideDirection.fromRight,
                                    builder: (_) => const SpaceManagerScreen(),
                                  ),
                                ),
                              ),
                              _navRow(
                                tokens: tokens,
                                icon: LucideIcons.image,
                                title: isVi ? 'Chất lượng ảnh' : 'Photo Quality',
                                trailingText: switch (settings.photoQuality) {
                                  PhotoQualityPreset.standard => '1080px',
                                  PhotoQualityPreset.crisp => '1440px',
                                  PhotoQualityPreset.original => '2048px',
                                },
                                showChevron: false,
                                onTap: () {
                                  const order = PhotoQualityPreset.values;
                                  final next = order[(order.indexOf(
                                              settings.photoQuality) +
                                          1) %
                                      order.length];
                                  ctrl.setPhotoQuality(next);
                                },
                              ),
                              _switchRow(
                                tokens: tokens,
                                icon: LucideIcons.flipHorizontal,
                                title: l10n.mirrorFrontCamera,
                                value: settings.mirrorFrontCamera,
                                onChanged: ctrl.setMirrorFrontCamera,
                              ),
                              _switchRow(
                                tokens: tokens,
                                icon: LucideIcons.download,
                                title: l10n.saveCopyToGallery,
                                value: settings.saveCopyToGallery,
                                onChanged: ctrl.setSaveCopyToGallery,
                              ),
                              _switchRow(
                                tokens: tokens,
                                icon: LucideIcons.vibrate,
                                title: isVi ? 'Phản hồi rung' : 'Haptics',
                                value: settings.enableHaptics,
                                onChanged: ctrl.setEnableHaptics,
                              ),
                              _switchRow(
                                tokens: tokens,
                                icon: LucideIcons.lock,
                                title: l10n.pinLock,
                                value: settings.pinLockEnabled,
                                onChanged: (v) => _togglePinLock(v, l10n),
                              ),
                              if (settings.pinLockEnabled)
                                _switchRow(
                                  tokens: tokens,
                                  icon: LucideIcons.fingerprintPattern,
                                  title: l10n.biometricUnlock,
                                  value: settings.biometricEnabled,
                                  onChanged: (v) async {
                                    if (v) {
                                      final avail = await SecurityService
                                          .instance
                                          .isBiometricAvailable();
                                      if (!avail && context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              isVi
                                                  ? 'Thiết bị chưa hỗ trợ sinh trắc học.'
                                                  : 'Biometrics not available.',
                                            ),
                                          ),
                                        );
                                        return;
                                      }
                                    }
                                    await ctrl.setBiometricEnabled(v);
                                  },
                                ),
                              _switchRow(
                                tokens: tokens,
                                icon: LucideIcons.layoutGrid,
                                title: isVi
                                    ? 'Hiển thị ảnh trên Widget'
                                    : 'Show photos on Widget',
                                value: settings.widgetShowPhotos,
                                onChanged: ctrl.setWidgetShowPhotos,
                              ),
                              _switchRow(
                                tokens: tokens,
                                icon: LucideIcons.bell,
                                title: l10n.dailyReminder,
                                value: settings.dailyReminderEnabled,
                                onChanged: (v) async {
                                  await ctrl.setDailyReminder(
                                    enabled: v,
                                    isVi: isVi,
                                  );
                                },
                              ),
                              if (settings.dailyReminderEnabled)
                                _navRow(
                                  tokens: tokens,
                                  icon: LucideIcons.clock,
                                  title: l10n.reminderTime,
                                  trailingText:
                                      settings.reminderTime.format(context),
                                  onTap: () async {
                                    final picked = await showTimePicker(
                                      context: context,
                                      initialTime: settings.reminderTime,
                                      builder: (ctx, child) => Theme(
                                        data: jotlookPickerTheme(ctx),
                                        child: child!,
                                      ),
                                    );
                                    if (picked != null) {
                                      await ctrl.setDailyReminder(
                                        enabled: true,
                                        time: picked,
                                        isVi: isVi,
                                      );
                                    }
                                  },
                                ),
                              _navRow(
                                tokens: tokens,
                                icon: LucideIcons.trash,
                                title: isVi
                                    ? 'Thùng rác (30 ngày)'
                                    : 'Trash (30 days)',
                                trailingText: '$trashedCount',
                                onTap: () => Navigator.of(context).push(
                                  JotlookPageRoute(
                                    direction: JotlookSlideDirection.fromRight,
                                    builder: (_) => const TrashScreen(),
                                  ),
                                ),
                              ),
                              _navRow(
                                tokens: tokens,
                                icon: LucideIcons.history,
                                title: l10n.restoreFromDeviceGallery,
                                onTap: () => _restoreFromDeviceGallery(l10n),
                              ),
                              _navRow(
                                tokens: tokens,
                                icon: LucideIcons.shield,
                                title: l10n.privacyPolicy,
                                onTap: () => Navigator.of(context).push(
                                  JotlookPageRoute(
                                    direction: JotlookSlideDirection.fromRight,
                                    builder: (_) => const PrivacyPolicyScreen(),
                                  ),
                                ),
                              ),
                              _navRow(
                                tokens: tokens,
                                icon: LucideIcons.trash2,
                                title: isVi
                                    ? 'Xóa toàn bộ dữ liệu'
                                    : 'Delete All Data',
                                isDestructive: true,
                                showChevron: false,
                                onTap: () => _deleteAllData(l10n),
                              ),
                              _navRow(
                                tokens: tokens,
                                icon: LucideIcons.info,
                                title: 'Jotlook · PHD Developer',
                                trailingText: 'v${AppConfig.appVersion}',
                                showChevron: false,
                                onTap: () {},
                              ),
                            ],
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

  Widget _sectionHeader(String title, JotlookThemeTokens tokens) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 6),
      child: Text(
        title,
        style: JotlookTypography.label(
          tokens.brandAccent,
          weight: FontWeight.w600,
        ),
      ),
    );
  }

  /// Editorial elevated surface group with inset hairline dividers.
  Widget _settingsGroup({
    required JotlookThemeTokens tokens,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: tokens.hairline,
          width: 0.75,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(
                height: 1,
                thickness: 0.65,
                indent: 34,
                color: tokens.hairline.withValues(alpha: 0.8),
              ),
          ],
        ],
      ),
    );
  }

  Widget _navRow({
    required JotlookThemeTokens tokens,
    required IconData icon,
    required String title,
    String? trailingText,
    bool showChevron = true,
    bool isDestructive = false,
    required VoidCallback onTap,
  }) {
    final fg = isDestructive ? tokens.error : tokens.textPrimary;
    return InkWell(
      borderRadius: JotlookRadius.brMd,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 10),
          child: Row(
            children: [
              Icon(
                icon,
                size: 19,
                color: isDestructive ? tokens.error : tokens.textSecondary,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  style: JotlookTypography.bodyLarge(fg).copyWith(fontSize: 15),
                ),
              ),
              if (trailingText != null) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    trailingText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: JotlookTypography.body(tokens.textSecondary),
                  ),
                ),
              ],
              if (showChevron) ...[
                const SizedBox(width: 6),
                Icon(
                  LucideIcons.chevronRight,
                  size: 16,
                  color: tokens.textSecondary.withValues(alpha: 0.7),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _switchRow({
    required JotlookThemeTokens tokens,
    required IconData icon,
    required String title,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 19, color: tokens.textSecondary),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: JotlookTypography.bodyLarge(tokens.textPrimary)
                    .copyWith(fontSize: 15),
              ),
            ),
            const SizedBox(width: 12),
            JotlookSwitch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}
