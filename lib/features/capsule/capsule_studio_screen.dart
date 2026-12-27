import 'package:file_picker/file_picker.dart';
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
import '../../core/widgets/jotlook_transitions.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../services/jotlook_capsule_service.dart';
import '../../state/app_providers.dart';

/// `.jotlook` offline selective share & import flow (V4.0 Section A3 & C).
class CapsuleStudioScreen extends ConsumerStatefulWidget {
  const CapsuleStudioScreen({
    super.key,
    this.initialImportPath,
    this.initialSelectedIds,
  });

  /// Optional incoming `.jotlook` file path opened from Android/iOS OS share.
  final String? initialImportPath;

  /// Optional pre-selected Moment IDs passed from Memories multi-select.
  final List<String>? initialSelectedIds;

  @override
  ConsumerState<CapsuleStudioScreen> createState() =>
      _CapsuleStudioScreenState();
}

class _CapsuleStudioScreenState extends ConsumerState<CapsuleStudioScreen> {
  final TextEditingController _titleCtrl = TextEditingController();
  final TextEditingController _descCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
  final Set<String> _selectedIds = {};
  bool _includeLocation = false;
  bool _includeAudio = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialSelectedIds != null) {
      _selectedIds.addAll(widget.initialSelectedIds!);
    }
    final incoming = widget.initialImportPath;
    if (incoming != null && incoming.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final settings = ref.read(settingsControllerProvider);
        final l10n = AppL10n.of(context, settings.language);
        _importCapsuleFromPath(incoming, l10n.isVi);
      });
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _exportCapsule(
    bool isVi, {
    CapsuleUnsupportedVideoPolicy videoPolicy =
        CapsuleUnsupportedVideoPolicy.block,
  }) async {
    if (_busy || _selectedIds.isEmpty) return;
    final pw = _passwordCtrl.text;
    if (pw.isNotEmpty && pw.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isVi
                ? 'Mật khẩu bảo vệ phải có ít nhất 6 ký tự (hoặc để trống nếu không đặt).'
                : 'Password must be at least 6 characters (or leave blank).',
          ),
        ),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      // Query live SQLite rows so locked/sealed/deleted changes are caught right before export!
      final repo = ref.read(momentRepositoryProvider);
      final freshPicked = [
        for (final id in _selectedIds) ?await repo.getById(id),
      ];
      final out = await JotlookCapsuleService.instance.exportCapsule(
        title: _titleCtrl.text.trim().isEmpty
            ? 'Jotlook_Memories'
            : _titleCtrl.text.trim(),
        description: _descCtrl.text.trim(),
        selectedMoments: freshPicked,
        accessContext: MemoryAccessContext(isAppLocked: false),
        redaction: ShareRedactionOptions(
          includeLocation: _includeLocation,
          includeAudio: _includeAudio,
        ),
        unsupportedVideoPolicy: videoPolicy,
        password: pw.isEmpty ? null : pw,
      );
      if (!mounted) return;
      await SharePlus.instance.share(ShareParams(files: [XFile(out.path)]));
    } on CapsuleUnsupportedVideoAudioException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      final useStatic = await showJotlookConfirmSheet(
        context: context,
        title: isVi
            ? 'Video không thể tách tiếng'
            : 'Cannot strip audio from video',
        message: isVi
            ? '${e.momentIds.length} clip không thể bỏ âm thanh an toàn. Bạn muốn gửi ảnh tĩnh thay cho các clip này hay hủy?'
            : '${e.momentIds.length} clip(s) cannot have audio removed safely. Send static photos instead, or cancel?',
        cancelLabel: isVi ? 'Hủy gửi' : 'Cancel',
        confirmLabel: isVi ? 'Gửi ảnh tĩnh' : 'Send static photo',
      );
      if (useStatic && mounted) {
        await _exportCapsule(
          isVi,
          videoPolicy: CapsuleUnsupportedVideoPolicy.fallbackToStaticImage,
        );
      }
      return;
    } on CapsuleMissingMediaException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isVi
                  ? 'Thiếu tệp ảnh/video trên máy (${e.missingPaths.length} mục), không thể gửi thiếu dữ liệu.'
                  : 'Missing required media files on device (${e.missingPaths.length}), export blocked.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isVi ? 'Không thể đóng gói .jotlook: $e' : 'Export failed: $e',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importCapsule(bool isVi) async {
    if (_busy) return;
    final picked = await FilePicker.pickFiles(type: FileType.any);
    final path = picked.isEmpty ? null : picked.first.path;
    if (path == null || !mounted) return;
    await _importCapsuleFromPath(path, isVi);
  }

  Future<void> _importCapsuleFromPath(String path, bool isVi) async {
    if (_busy || !mounted) return;

    String? password;
    if (JotlookCapsuleService.isEncryptedCapsuleFile(path)) {
      final ctrl = TextEditingController();
      try {
        password = await showJotlookFrostedSheet<String>(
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
                    isVi
                        ? 'Nhập mật khẩu mở tệp .jotlook'
                        : 'Enter .jotlook Capsule Password',
                    style: JotlookTypography.title(context.tokens.textPrimary),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: ctrl,
                    obscureText: true,
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: isVi ? 'Mật khẩu tệp .jotlook' : 'Capsule password',
                    ),
                  ),
                  const SizedBox(height: 16),
                  JotlookButton(
                    label: isVi ? 'Mở khóa & Xem trước' : 'Unlock & Preview',
                    fullWidth: true,
                    onPressed: () => Navigator.pop(ctx, ctrl.text),
                  ),
                ],
              ),
            ),
          ),
        );
      } finally {
        ctrl.dispose();
      }
      if (password == null || !mounted) return;
    }

    // Pin targetSpaceId at import start so switching Spaces mid-import cannot misroute!
    final pinnedSpaceId = ref.read(settingsControllerProvider).activeSpaceId;

    setState(() => _busy = true);
    try {
      final db = ref.read(databaseProvider);
      final preview = await JotlookCapsuleService.instance.previewCapsule(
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
                  (isVi ? 'Tệp .jotlook không hợp lệ.' : 'Invalid capsule'),
            ),
          ),
        );
        return;
      }

      final ok = await showJotlookConfirmSheet(
        context: context,
        title: preview.manifest!.title,
        message: isVi
            ? 'Gồm ${preview.moments.length} kỷ niệm (${preview.duplicateMomentIds.length} đã có sẵn sẽ tự bỏ qua). Nhập vào bộ sưu tập cục bộ?'
            : 'Contains ${preview.moments.length} memories (${preview.duplicateMomentIds.length} duplicates auto-skipped). Import locally?',
        cancelLabel: isVi ? 'Hủy' : 'Cancel',
        confirmLabel: isVi ? 'Nhập vào máy' : 'Import',
      );
      if (!ok || !mounted) return;

      final res = await JotlookCapsuleService.instance.importCapsule(
        filePath: path,
        db: db,
        password: password,
        targetSpaceId: pinnedSpaceId,
      );
      if (!mounted) return;
      if (res.success) {
        await ref.read(momentsControllerProvider.notifier).reload();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.success
                ? (isVi
                    ? 'Đã nhập ${res.importedCount} kỷ niệm từ "${res.capsuleTitle}".'
                    : 'Imported ${res.importedCount} memories from "${res.capsuleTitle}".')
                : (res.errorMessage ??
                    (isVi ? 'Nhập tệp thất bại.' : 'Import failed')),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isVi ? 'Lỗi nhập .jotlook: $e' : 'Import error: $e'),
          ),
        );
      }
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
    final visible = MemoryAccessPolicy.filterVisible(
      ref.watch(momentsControllerProvider).value ?? const [],
      MemoryAccessContext(isAppLocked: false),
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
                isVi ? 'Gửi tệp Jotlook' : 'Send Jotlook File',
                style: JotlookTypography.title(tokens.textPrimary)
                    .copyWith(fontSize: 16),
              ),
              right: StrokeIconButton(
                icon: LucideIcons.download,
                tooltip: isVi ? 'Nhập .jotlook' : 'Import .jotlook',
                onTap: () => _importCapsule(isVi),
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
                          Text(
                            isVi
                                ? 'Đóng gói tệp .jotlook để gửi trực tiếp qua tin nhắn hoặc AirDrop'
                                : 'Pack a .jotlook file to share directly via messaging or AirDrop',
                            style: JotlookTypography.body(tokens.textPrimary)
                                .copyWith(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            isVi
                                ? 'Vị trí được gỡ mặc định và ảnh đang khóa sẽ không được đưa vào. Tắt âm thanh sẽ loại cả tiếng trong clip LIVE.'
                                : 'Location is stripped by default and sealed items are excluded. Turning audio off also strips audio tracks inside LIVE clips.',
                            style: JotlookTypography.caption(
                              tokens.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _titleCtrl,
                            decoration: InputDecoration(
                              hintText: isVi
                                  ? 'Tên tệp (vd: Chuyen_Di_Da_Lat_2026)'
                                  : 'Capsule Title (e.g. Our_First_Trip)',
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _descCtrl,
                            decoration: InputDecoration(
                              hintText: isVi
                                  ? 'Lời nhắn gửi người nhận (tùy chọn)'
                                  : 'Note for recipient (optional)',
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _passwordCtrl,
                            obscureText: true,
                            decoration: InputDecoration(
                              hintText: isVi
                                  ? 'Mật khẩu mã hóa >= 6 ký tự (để trống = không mã hóa)'
                                  : 'Optional AES-256 password (min 6 chars)',
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  isVi ? 'Đính kèm vị trí' : 'Include location',
                                  style: JotlookTypography.caption(
                                    tokens.textPrimary,
                                  ),
                                ),
                              ),
                              JotlookSwitch(
                                value: _includeLocation,
                                onChanged: (v) =>
                                    setState(() => _includeLocation = v),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  isVi ? 'Đính kèm âm thanh' : 'Include audio',
                                  style: JotlookTypography.caption(
                                    tokens.textPrimary,
                                  ),
                                ),
                              ),
                              JotlookSwitch(
                                value: _includeAudio,
                                onChanged: (v) =>
                                    setState(() => _includeAudio = v),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: JotlookSpacing.s16),
                    Text(
                      isVi
                          ? 'Chọn kỷ niệm để đóng gói (${_selectedIds.length} đã chọn)'
                          : 'Select memories to pack (${_selectedIds.length} selected)',
                      style: JotlookTypography.label(tokens.textSecondary),
                    ),
                    const SizedBox(height: JotlookSpacing.s8),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: visible.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 4,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                      ),
                      itemBuilder: (_, idx) {
                        final m = visible[idx];
                        final sel = _selectedIds.contains(m.id);
                        return GestureDetector(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              if (sel) {
                                _selectedIds.remove(m.id);
                              } else {
                                _selectedIds.add(m.id);
                              }
                            });
                          },
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ClipRRect(
                                borderRadius: JotlookRadius.brMd,
                                child: RelativeImage(
                                  relativePath: m.thumbPath,
                                  cacheWidth: 200,
                                ),
                              ),
                              if (sel)
                                Positioned(
                                  top: 6,
                                  right: 6,
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      color: tokens.brandAccent,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      LucideIcons.check,
                                      size: 13,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: JotlookSpacing.s20),
                    JotlookButton(
                      label: isVi
                          ? 'Xuất & Chia sẻ tệp .jotlook'
                          : 'Export & Share .jotlook Capsule',
                      icon: LucideIcons.package,
                      fullWidth: true,
                      loading: _busy,
                      onPressed: (_busy || _selectedIds.isEmpty)
                          ? null
                          : () => _exportCapsule(isVi),
                    ),
                    const SizedBox(height: JotlookSpacing.s12),
                    JotlookButton(
                      label: isVi
                          ? 'Nhập tệp .jotlook từ bạn bè / thiết bị khác'
                          : 'Import .jotlook Capsule from Device',
                      icon: LucideIcons.download,
                      variant: JotlookButtonVariant.secondary,
                      fullWidth: true,
                      onPressed: _busy ? null : () => _importCapsule(isVi),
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
