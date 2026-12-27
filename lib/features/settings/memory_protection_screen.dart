import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../data/models/moment.dart';
import '../../data/repositories/chain_fusion_repository.dart';
import '../../services/backup_service.dart';
import '../../services/media_storage_service.dart';
import '../../state/app_providers.dart';

enum MemoryProtectionStatus {
  verifiedProtected,
  transferredUnverified,
  createdOnly,
  backupRecommended,
  backupOverdue,
  noMemoriesYet,
}

/// Pure testable evaluator for honest Backup & Protection status (V4.0 A5).
///
/// Strictly separates 3 states:
/// - **Đã tạo** (`created`): Archive built locally, share cancelled or pending.
/// - **Đã chuyển tệp** (`transferred`): Handed to OS Share Sheet, NOT yet re-read.
/// - **Đã kiểm tra bản lưu** (`verifiedReadable`): External archive re-read &
///   SHA-256 verified cleanly — ONLY this reaches [MemoryProtectionStatus.verifiedProtected].
class MemoryProtectionEvaluator {
  const MemoryProtectionEvaluator._();

  static MemoryProtectionStatus evaluate({
    required List<Moment> allVaultMoments,
    required List<BackupHistoryRecord> history,
    DateTime? nowUtc,
  }) {
    if (allVaultMoments.isEmpty) return MemoryProtectionStatus.noMemoriesYet;
    if (history.isEmpty) return MemoryProtectionStatus.backupRecommended;

    final refNow = (nowUtc ?? DateTime.now()).toUtc();
    final verifiedRecords = history
        .where((h) => h.stage == BackupVerificationStage.verifiedReadable)
        .toList();

    if (verifiedRecords.isEmpty) {
      final latest = history.first;
      if (latest.stage == BackupVerificationStage.transferred) {
        return MemoryProtectionStatus.transferredUnverified;
      }
      return MemoryProtectionStatus.createdOnly;
    }

    final latestVerified = verifiedRecords.first;
    final unbackedCount = allVaultMoments
        .where((m) => m.updatedAt > latestVerified.createdAt)
        .length;
    final daysSince = refNow
        .difference(
          DateTime.fromMillisecondsSinceEpoch(
            latestVerified.createdAt,
            isUtc: true,
          ),
        )
        .inDays;
    if (daysSince >= 30 || unbackedCount >= 20) {
      return MemoryProtectionStatus.backupOverdue;
    }
    if (unbackedCount > 0) {
      return MemoryProtectionStatus.backupRecommended;
    }
    return MemoryProtectionStatus.verifiedProtected;
  }

  static int countUnbackedVaultMoments({
    required List<Moment> allVaultMoments,
    required List<BackupHistoryRecord> history,
  }) {
    final latestVerified = history
        .where((h) => h.stage == BackupVerificationStage.verifiedReadable)
        .firstOrNull;
    if (latestVerified == null) return allVaultMoments.length;
    return allVaultMoments
        .where((m) => m.updatedAt > latestVerified.createdAt)
        .length;
  }
}

/// Unified Backup & Restore screen (V4.0 Section A5 & Section C Settings):
/// - Computes counts over the ENTIRE vault (`momentRepositoryProvider.getAll()`)
///   so switching active Space NEVER falsifies backup scope!
/// - Clearly displays both Vault scope ("Toàn bộ kho") and current Space count.
/// - Never treats OS Share Sheet `success` as verified restore readiness.
class MemoryProtectionScreen extends ConsumerStatefulWidget {
  const MemoryProtectionScreen({super.key});

  @override
  ConsumerState<MemoryProtectionScreen> createState() =>
      _MemoryProtectionScreenState();
}

class _MemoryProtectionScreenState
    extends ConsumerState<MemoryProtectionScreen> {
  bool _busy = false;
  StorageUsageReport? _storage;
  List<BackupHistoryRecord> _history = const [];
  List<Moment> _allVaultMoments = const [];
  int _activeSpaceCount = 0;
  int _totalSpacesCount = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    try {
      final repo = ref.read(momentRepositoryProvider);
      final allVault = await repo.getAll();
      final trashed = await repo.getTrash();
      final settings = ref.read(settingsControllerProvider);
      final activeSpaceMoments =
          await repo.getAll(spaceId: settings.activeSpaceId);
      final spaces =
          await ref.read(spaceRepositoryProvider).getAll(includeArchived: false);
      final referenced = await repo.getAllReferencedMediaPaths();
      final dbPath = ref.read(databaseProvider).path;
      final rep = await MediaStorageService.instance.computeStorageUsage(
        referenced,
        trashCount: trashed.length,
        databaseFilePath: dbPath,
      );
      final hist =
          await ref.read(chainFusionRepositoryProvider).getBackupHistory();
      if (mounted) {
        setState(() {
          _allVaultMoments = allVault;
          _activeSpaceCount = activeSpaceMoments.length;
          _totalSpacesCount = spaces.isEmpty ? 1 : spaces.length;
          _storage = rep;
          _history = hist;
        });
      }
    } catch (_) {}
  }

  Future<String?> _askPassword(
    bool isVi, {
    required bool requireConfirm,
    String? titleOverride,
  }) async {
    final tokens = context.tokens;
    final ctrl = TextEditingController();
    final confirm = TextEditingController();
    String? err;
    try {
      return await showJotlookFrostedSheet<String>(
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
                    titleOverride ??
                        (requireConfirm
                            ? (isVi
                                ? 'Đặt mật khẩu tệp sao lưu (.jlbak)'
                                : 'Set Backup Password (.jlbak)')
                            : (isVi
                                ? 'Nhập mật khẩu tệp sao lưu (.jlbak)'
                                : 'Enter Backup Password (.jlbak)')),
                    style: JotlookTypography.title(tokens.textPrimary),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    isVi
                        ? 'Jotlook không lưu mật khẩu này. Hãy ghi nhớ để mở lại sau.'
                        : 'Jotlook cannot recover this password. Keep it safe.',
                    style: JotlookTypography.caption(tokens.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: ctrl,
                    obscureText: true,
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: isVi ? 'Tối thiểu 6 ký tự' : 'Min 6 characters',
                      errorText: err,
                    ),
                  ),
                  if (requireConfirm) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: confirm,
                      obscureText: true,
                      decoration: InputDecoration(
                        hintText:
                            isVi ? 'Nhập lại mật khẩu' : 'Confirm password',
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  JotlookButton(
                    label: isVi ? 'Xác nhận' : 'Confirm',
                    fullWidth: true,
                    onPressed: () {
                      if (ctrl.text.length < 6) {
                        setS(
                          () => err =
                              isVi ? 'Ít nhất 6 ký tự' : 'At least 6 characters',
                        );
                        return;
                      }
                      if (requireConfirm && ctrl.text != confirm.text) {
                        setS(
                          () => err = isVi ? 'Mật khẩu chưa khớp' : 'Mismatch',
                        );
                        return;
                      }
                      Navigator.pop(ctx, ctrl.text);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } finally {
      ctrl.dispose();
      confirm.dispose();
    }
  }

  Future<void> _runBackup({required bool incremental, required bool isVi}) async {
    if (_busy) return;
    final pw = await _askPassword(isVi, requireConfirm: true);
    if (pw == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final db = ref.read(databaseProvider);
      final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
      final bakId = 'bak_$nowMs';

      // Incremental backups chain cleanly from the latest verified full/delta backup.
      final latestVerified = _history
          .where((h) => h.stage == BackupVerificationStage.verifiedReadable)
          .firstOrNull;
      final hasVerifiedFull = _history.any(
        (h) =>
            h.kind == 'full' &&
            h.stage == BackupVerificationStage.verifiedReadable,
      );
      final canDoIncremental =
          incremental && hasVerifiedFull && latestVerified != null;

      final File outFile = canDoIncremental
          ? await BackupService.instance.exportIncrementalBackup(
              db,
              baseBackupId: latestVerified.id,
              sinceUtcMs: latestVerified.createdAt,
              backupId: bakId,
              password: pw,
            )
          : await BackupService.instance.exportEncryptedBackup(
              db,
              password: pw,
              backupId: bakId,
            );

      // Local structural sanity check before handing file to OS Share Sheet
      final diff = await BackupService.instance.inspectBackup(
        filePath: outFile.path,
        db: db,
        password: pw,
      );
      if (!diff.valid) {
        throw StateError(diff.errorMessage ?? 'Generated backup failed check');
      }
      final digest = BackupManifest.sha256Hex(await outFile.readAsBytes());

      if (!mounted) return;
      final shareRes = await SharePlus.instance.share(
        ShareParams(files: [XFile(outFile.path)]),
      );

      // HONEST STATUS (V4.0 A5):
      // Share Sheet returning `success` ONLY records `transferred` (verified=false)!
      // Only re-reading & checking the saved external copy upgrades to `verified=true`.
      final transferred = shareRes.status == ShareResultStatus.success;
      await ref.read(chainFusionRepositoryProvider).insertBackupRecord(
            BackupHistoryRecord(
              id: bakId,
              kind: canDoIncremental ? 'incremental' : 'full',
              baseBackupId: canDoIncremental ? latestVerified.id : null,
              fileName: p.basename(outFile.path),
              momentCount: diff.totalMoments,
              checksumSha256: digest,
              encrypted: true,
              verified: false,
              locationHint:
                  transferred ? 'exported_via_share' : 'share_cancelled',
              createdAt: nowMs,
            ),
          );
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              transferred
                  ? (isVi
                      ? 'Đã chuyển tệp. Hãy chọn "Kiểm tra bản lưu" để xác nhận đọc lại được.'
                      : 'File transferred. Run "Verify Backup File" to confirm readability.')
                  : (isVi
                      ? 'Đã tạo bản lưu nhưng chưa chuyển ra ngoài.'
                      : 'Backup created locally, transfer was cancelled.'),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isVi ? 'Không thể sao lưu: $e' : 'Backup failed: $e',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Explicitly picks a saved external backup file, verifies decryption + every
  /// SHA-256 checksum + incremental base linkage WITHOUT modifying live data,
  /// and ONLY THEN marks the matching record as `Đã kiểm tra bản lưu`!
  Future<void> _verifyExternalBackupFile(bool isVi) async {
    if (_busy) return;
    final picked = await FilePicker.pickFiles(type: FileType.any);
    final path = picked.isEmpty ? null : picked.first.path;
    if (path == null || !mounted) return;

    String? password;
    if (BackupService.isEncryptedArchiveFile(path)) {
      password = await _askPassword(
        isVi,
        requireConfirm: false,
        titleOverride: isVi
            ? 'Nhập mật khẩu để kiểm tra bản lưu'
            : 'Enter Password to Verify Backup',
      );
      if (password == null || !mounted) return;
    }

    setState(() => _busy = true);
    try {
      final db = ref.read(databaseProvider);
      final preview = await BackupService.instance.inspectBackup(
        filePath: path,
        db: db,
        password: password,
      );
      if (!mounted) return;
      if (!preview.valid || preview.manifest == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              preview.errorMessage ??
                  (isVi
                      ? 'Tệp sao lưu bị lỗi hoặc sai mật khẩu.'
                      : 'Backup file is unreadable or wrong password.'),
            ),
          ),
        );
        return;
      }

      final manifest = preview.manifest!;
      if (manifest.backupKind == 'incremental') {
        final hasBase = _history.any((h) => h.id == manifest.baseBackupId);
        if (!hasBase) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isVi
                    ? 'Bản gia tăng này thiếu bản nền (${manifest.baseBackupId ?? "?"}). Hãy giữ đủ cả bản đầy đủ.'
                    : 'Incremental backup is missing its base backup (${manifest.baseBackupId ?? "?"}).',
              ),
            ),
          );
          return;
        }
      }

      final fileDigest =
          BackupManifest.sha256Hex(await File(path).readAsBytes());
      final chainRepo = ref.read(chainFusionRepositoryProvider);
      final match = _history
          .where(
            (h) =>
                (manifest.backupId != null && h.id == manifest.backupId) ||
                h.checksumSha256 == fileDigest,
          )
          .firstOrNull;
      final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
      if (match != null) {
        await chainRepo.markBackupVerified(id: match.id);
      } else {
        await chainRepo.insertBackupRecord(
          BackupHistoryRecord(
            id: manifest.backupId ?? 'bak_verified_$nowMs',
            kind: manifest.backupKind,
            baseBackupId: manifest.baseBackupId,
            fileName: p.basename(path),
            momentCount: preview.totalMoments,
            checksumSha256: fileDigest,
            encrypted: manifest.encrypted,
            verified: true,
            locationHint: 'verified_re_read',
            createdAt: nowMs,
          ),
        );
      }
      await ref
          .read(sharedPreferencesProvider)
          .setInt('jotlook_last_backup_at_ms', nowMs);
      await _refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isVi
                  ? 'Đã kiểm tra thành công: ${preview.totalMoments} kỷ niệm đọc lại nguyên vẹn.'
                  : 'Verified readable: ${preview.totalMoments} memories passed integrity check.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isVi ? 'Lỗi đọc lại bản lưu: $e' : 'Verification failed: $e',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreBackup(bool isVi) async {
    if (_busy) return;
    final picked = await FilePicker.pickFiles(type: FileType.any);
    final paths = [
      for (final f in picked)
        if (f.path != null && f.path!.isNotEmpty) f.path!,
    ];
    if (paths.isEmpty || !mounted) return;

    String? password;
    if (paths.any(BackupService.isEncryptedArchiveFile)) {
      password = await _askPassword(
        isVi,
        requireConfirm: false,
        titleOverride:
            isVi ? 'Nhập mật khẩu để khôi phục' : 'Enter Backup Password',
      );
      if (password == null || !mounted) return;
    }

    setState(() => _busy = true);
    try {
      final db = ref.read(databaseProvider);
      final ordered = List<String>.from(paths);
      if (ordered.length > 1) {
        final metaByPath = <String, BackupManifest?>{};
        for (final pathStr in ordered) {
          final info = await BackupService.instance.inspectBackup(
            filePath: pathStr,
            db: db,
            password: password,
          );
          metaByPath[pathStr] = info.manifest;
        }
        ordered.sort((a, b) {
          final ma = metaByPath[a];
          final mb = metaByPath[b];
          final aFull = ma?.backupKind == 'full' ? 0 : 1;
          final bFull = mb?.backupKind == 'full' ? 0 : 1;
          if (aFull != bFull) return aFull.compareTo(bFull);
          return (ma?.exportedAtUtc ?? '').compareTo(mb?.exportedAtUtc ?? '');
        });
      }

      // Single archive lets user choose Merge vs Replace; multi-file chain uses restoreBackupChain
      final BackupImportResult res;
      if (ordered.length == 1) {
        final preview = await BackupService.instance.inspectBackup(
          filePath: ordered.first,
          db: db,
          password: password,
        );
        if (!mounted) return;
        if (!preview.valid) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                preview.errorMessage ??
                    (isVi
                        ? 'Không đọc được tệp sao lưu.'
                        : 'Invalid backup file.'),
              ),
            ),
          );
          return;
        }
        if (preview.manifest?.backupKind == 'incremental') {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isVi
                    ? 'Đây là bản sao lưu gia tăng — cần chọn kèm bản đầy đủ gốc để khôi phục.'
                    : 'Incremental backup requires selecting its full base backup as well.',
              ),
            ),
          );
          return;
        }
        setState(() => _busy = false);
        final mode = await _chooseRestoreMode(preview, isVi);
        if (mode == null || !mounted) return;
        setState(() => _busy = true);
        res = BackupService.isEncryptedArchiveFile(ordered.first)
            ? await BackupService.instance.importEncryptedBackup(
                encryptedFilePath: ordered.first,
                password: password!,
                db: db,
                mode: mode,
              )
            : await BackupService.instance.importBackupZip(
                zipFilePath: ordered.first,
                db: db,
                mode: mode,
              );
      } else {
        res = await BackupService.instance.restoreBackupChain(
          orderedArchivePaths: ordered,
          db: db,
          password: password,
        );
      }
      if (!mounted) return;
      if (res.success) {
        await ref.read(spacesControllerProvider.notifier).reload();
        await ref.read(journeysControllerProvider.notifier).reload();
        await ref.read(trashControllerProvider.notifier).reload();
        await ref.read(momentsControllerProvider.notifier).reload();
        await _refresh();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.success
                ? (isVi
                    ? 'Đã khôi phục ${res.momentsImported} kỷ niệm.'
                    : 'Restored ${res.momentsImported} memories.')
                : (res.errorMessage ??
                    (isVi ? 'Khôi phục thất bại.' : 'Restore failed.')),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isVi ? 'Lỗi khôi phục: $e' : 'Restore error: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<BackupImportMode?> _chooseRestoreMode(
    BackupPreviewDiff preview,
    bool isVi,
  ) {
    final tokens = context.tokens;
    return showJotlookFrostedSheet<BackupImportMode>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const JotlookSheetHandle(),
              Text(
                isVi ? 'Xem trước bản sao lưu' : 'Backup Preview',
                style: JotlookTypography.title(tokens.textPrimary),
              ),
              const SizedBox(height: 8),
              Text(
                isVi
                    ? 'Gồm ${preview.totalMoments} kỷ niệm (${preview.newMoments} mới · ${preview.duplicateMoments} trùng · ${preview.updatedMoments} cập nhật · ${preview.spacesCount} sổ).'
                    : '${preview.totalMoments} memories (${preview.newMoments} new · ${preview.duplicateMoments} duplicate · ${preview.updatedMoments} updated · ${preview.spacesCount} journals).',
                style: JotlookTypography.body(tokens.textSecondary),
              ),
              const SizedBox(height: 16),
              JotlookButton(
                label: isVi
                    ? 'Gộp với dữ liệu hiện tại (Khuyên dùng)'
                    : 'Merge with current data (Recommended)',
                fullWidth: true,
                onPressed: () => Navigator.pop(ctx, BackupImportMode.merge),
              ),
              const SizedBox(height: 10),
              JotlookButton(
                label: isVi ? 'Thay thế toàn bộ kho' : 'Replace entire library',
                variant: JotlookButtonVariant.secondary,
                fullWidth: true,
                onPressed: () => Navigator.pop(ctx, BackupImportMode.replace),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _stageLabel(BackupVerificationStage stage, bool isVi) {
    return switch (stage) {
      BackupVerificationStage.created =>
        isVi ? 'Đã tạo (chưa chuyển)' : 'Created (local only)',
      BackupVerificationStage.transferred =>
        isVi ? 'Đã chuyển tệp (chưa kiểm tra)' : 'Transferred (unverified)',
      BackupVerificationStage.verifiedReadable =>
        isVi ? 'Đã kiểm tra bản lưu' : 'Verified readable',
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final layout = JotlookLayoutInfo.of(context);
    final settings = ref.watch(settingsControllerProvider);
    final l10n = AppL10n.of(context, settings.language);
    final isVi = l10n.isVi;
    final activeSpaceName = settings.personaProfile.deskBannerTitle(isVi);

    final unbackedCount = MemoryProtectionEvaluator.countUnbackedVaultMoments(
      allVaultMoments: _allVaultMoments,
      history: _history,
    );
    final backedCount =
        (_allVaultMoments.length - unbackedCount).clamp(0, _allVaultMoments.length);
    final status = MemoryProtectionEvaluator.evaluate(
      allVaultMoments: _allVaultMoments,
      history: _history,
    );

    final (statusLabel, statusTone) = switch (status) {
      MemoryProtectionStatus.verifiedProtected => (
          isVi ? 'Đã kiểm tra bản lưu' : 'Backup Verified',
          JotlookBadgeTone.success,
        ),
      MemoryProtectionStatus.transferredUnverified => (
          isVi ? 'Đã chuyển tệp · Chưa kiểm tra' : 'Transferred · Unverified',
          JotlookBadgeTone.warning,
        ),
      MemoryProtectionStatus.createdOnly => (
          isVi ? 'Đã tạo · Chưa chuyển ra ngoài' : 'Created · Not Transferred',
          JotlookBadgeTone.warning,
        ),
      MemoryProtectionStatus.backupRecommended => (
          isVi ? 'Nên sao lưu' : 'Backup Recommended',
          JotlookBadgeTone.warning,
        ),
      MemoryProtectionStatus.backupOverdue => (
          isVi ? 'Đã lâu chưa sao lưu' : 'Backup Overdue',
          JotlookBadgeTone.brand,
        ),
      MemoryProtectionStatus.noMemoriesYet => (
          isVi ? 'Chưa có ảnh' : 'No Photos Yet',
          JotlookBadgeTone.neutral,
        ),
    };

    final hasVerifiedFull = _history.any(
      (h) =>
          h.kind == 'full' &&
          h.stage == BackupVerificationStage.verifiedReadable,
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
                isVi ? 'Sao lưu & Khôi phục' : 'Backup & Restore',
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
                    JotlookSpacing.s40,
                  ),
                  children: [
                    JotlookSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          JotlookBadge(
                            icon: LucideIcons.shieldCheck,
                            label: statusLabel,
                            tone: statusTone,
                          ),
                          const SizedBox(height: JotlookSpacing.s12),
                          Text(
                            isVi
                                ? 'Mọi bản sao lưu chứa toàn bộ kho ảnh trên máy. Sau khi gửi tệp ra máy tính, USB hoặc ổ lưu trữ riêng, hãy kiểm tra lại tệp để chắc chắn đọc được.'
                                : 'Backups include your entire library on this device. After saving to a computer, USB, or external drive, verify the file to confirm it can be restored.',
                            style: JotlookTypography.caption(
                              tokens.textSecondary,
                            ),
                          ),
                          const SizedBox(height: JotlookSpacing.s16),
                          _statRow(
                            tokens,
                            isVi ? 'Phạm vi sao lưu' : 'Backup Scope',
                            isVi
                                ? 'Toàn bộ kho ($_totalSpacesCount sổ)'
                                : 'Entire Library ($_totalSpacesCount journals)',
                          ),
                          const SizedBox(height: 6),
                          _statRow(
                            tokens,
                            isVi ? 'Tổng ảnh trong kho' : 'Total in Library',
                            '${_allVaultMoments.length}',
                          ),
                          const SizedBox(height: 6),
                          _statRow(
                            tokens,
                            isVi
                                ? 'Sổ đang xem ($activeSpaceName)'
                                : 'Current Journal ($activeSpaceName)',
                            '$_activeSpaceCount',
                          ),
                          const SizedBox(height: 6),
                          _statRow(
                            tokens,
                            isVi
                                ? 'Đã kiểm tra · Chưa có bản kiểm tra'
                                : 'Verified · Pending',
                            '$backedCount · $unbackedCount',
                          ),
                          if (_storage != null) ...[
                            const SizedBox(height: 6),
                            _statRow(
                              tokens,
                              isVi ? 'Dung lượng trên máy' : 'Local Storage',
                              StorageUsageReport.formatBytes(
                                _storage!.totalBytes,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: JotlookSpacing.s16),
                    JotlookButton(
                      label: isVi
                          ? 'Tạo bản sao lưu có mật khẩu (.jlbak)'
                          : 'Create Encrypted Backup (.jlbak)',
                      icon: LucideIcons.shield,
                      fullWidth: true,
                      loading: _busy,
                      onPressed: _busy
                          ? null
                          : () => _runBackup(incremental: false, isVi: isVi),
                    ),
                    if (hasVerifiedFull) ...[
                      const SizedBox(height: JotlookSpacing.s12),
                      JotlookButton(
                        label: isVi
                            ? 'Tạo bản sao lưu bổ sung (chỉ ảnh mới)'
                            : 'Create Incremental Backup (new changes)',
                        icon: LucideIcons.layers,
                        variant: JotlookButtonVariant.secondary,
                        fullWidth: true,
                        onPressed: _busy
                            ? null
                            : () => _runBackup(incremental: true, isVi: isVi),
                      ),
                    ],
                    const SizedBox(height: JotlookSpacing.s12),
                    Row(
                      children: [
                        Expanded(
                          child: JotlookButton(
                            label: isVi ? 'Kiểm tra bản lưu' : 'Verify File',
                            icon: LucideIcons.fileCheck,
                            variant: JotlookButtonVariant.secondary,
                            fullWidth: true,
                            onPressed: _busy
                                ? null
                                : () => _verifyExternalBackupFile(isVi),
                          ),
                        ),
                        const SizedBox(width: JotlookSpacing.s8),
                        Expanded(
                          child: JotlookButton(
                            label: isVi ? 'Khôi phục' : 'Restore',
                            icon: LucideIcons.folderSync,
                            variant: JotlookButtonVariant.outline,
                            fullWidth: true,
                            onPressed:
                                _busy ? null : () => _restoreBackup(isVi),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: JotlookSpacing.s24),
                    Text(
                      isVi ? 'Lịch sử sao lưu' : 'Backup History',
                      style: JotlookTypography.label(tokens.textSecondary),
                    ),
                    const SizedBox(height: JotlookSpacing.s8),
                    if (_history.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          isVi
                              ? 'Chưa có bản sao lưu nào trên thiết bị này.'
                              : 'No backups recorded on this device yet.',
                          style: JotlookTypography.caption(tokens.textSecondary),
                        ),
                      )
                    else
                      for (final h in _history)
                        JotlookSurfaceCard(
                          margin: const EdgeInsets.only(
                            bottom: JotlookSpacing.s8,
                          ),
                          padding: const EdgeInsets.all(JotlookSpacing.s12),
                          child: Row(
                            children: [
                              Icon(
                                h.stage ==
                                        BackupVerificationStage.verifiedReadable
                                    ? LucideIcons.shieldCheck
                                    : (h.stage ==
                                            BackupVerificationStage.transferred
                                        ? LucideIcons.send
                                        : LucideIcons.archive),
                                size: 18,
                                color: h.stage ==
                                        BackupVerificationStage.verifiedReadable
                                    ? tokens.success
                                    : tokens.warning,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      h.fileName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: JotlookTypography.body(
                                        tokens.textPrimary,
                                      ).copyWith(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      '${h.kind == 'incremental' ? (isVi ? 'Bổ sung' : 'Incremental') : (isVi ? 'Đầy đủ' : 'Full')} · ${h.momentCount} ${isVi ? "ảnh" : "items"} · ${_stageLabel(h.stage, isVi)}',
                                      style: JotlookTypography.caption(
                                        tokens.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              StrokeIconButton(
                                icon: LucideIcons.trash2,
                                size: 16,
                                tooltip: isVi ? 'Xóa khỏi lịch sử' : 'Remove',
                                onTap: () async {
                                  HapticFeedback.selectionClick();
                                  final deleted = await ref
                                      .read(chainFusionRepositoryProvider)
                                      .deleteBackupRecordSafe(h.id);
                                  if (!deleted && context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          isVi
                                              ? 'Không thể xóa bản gốc vì còn bản bổ sung phụ thuộc.'
                                              : 'Cannot delete base backup while incremental backups depend on it.',
                                        ),
                                      ),
                                    );
                                    return;
                                  }
                                  await _refresh();
                                },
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

  Widget _statRow(JotlookThemeTokens tokens, String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: JotlookTypography.caption(tokens.textMuted),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: JotlookTypography.numeric(
              tokens.textPrimary,
              size: 13,
              weight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
