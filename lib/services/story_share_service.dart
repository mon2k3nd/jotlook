import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/security/memory_access_policy.dart';
import '../core/utils/organic_blob.dart';
import '../data/models/moment.dart';
import 'media_storage_service.dart';

/// Snapshot of a bubble's normalized position inside the Memory Jar for exact
/// 1:1 Poster export rendering.
@immutable
class JarPosterDrop {
  const JarPosterDrop({
    required this.moment,
    required this.nx,
    required this.ny,
    required this.nRadius,
  });

  final Moment moment;

  /// Horizontal center in [0..1] relative to the jar interior rect.
  final double nx;

  /// Vertical center in [0..1] relative to the jar interior rect.
  final double ny;

  /// Radius relative to the jar width.
  final double nRadius;
}

/// 100% Offline Story & Monthly Jar Poster artifact generator.
///
/// Always obeys [MemoryAccessPolicy]: sealed Time Capsules NEVER export
/// underlying pixels (rendered as cream locked droplets on Jar Posters and
/// blocked outright from individual Story export).
class StoryShareService {
  StoryShareService._();
  static final StoryShareService instance = StoryShareService._();

  static const MethodChannel _videoExportCh =
      MethodChannel('com.phd.jotlook/video_export');

  /// Generates a 9:16 Droplet Story artifact (Live MP4 on Android when the
  /// moment has a Live Photo clip, or crisp 1080x1920 PNG otherwise) and opens
  /// the OS Share Sheet.
  Future<File?> generateMomentStoryFile({
    required Moment moment,
    required String dateLabel,
    required bool isDark,
  }) async {
    final accessCtx = MemoryAccessContext(isAppLocked: false);
    if (!MemoryAccessPolicy.canExportPlaintextMedia(moment, accessCtx)) {
      return null;
    }

    final tempDir = await getTemporaryDirectory();
    final ts = DateTime.now().millisecondsSinceEpoch;

    // 1. Live Photo MP4 9:16 Story on Android when video clip exists
    if (Platform.isAndroid && moment.hasVideo && moment.videoPath != null) {
      final absVideo = await MediaStorageService.instance
          .resolveAbsolutePath(moment.videoPath!);
      final absCover = await MediaStorageService.instance
          .resolveAbsolutePath(moment.imagePath);
      if (File(absVideo).existsSync()) {
        final outMp4 = p.join(
          tempDir.path,
          'jotlook_card_live_${moment.id.substring(0, 8)}_$ts.mp4',
        );
        try {
          final exported = await _videoExportCh.invokeMethod<String>(
            'exportLiveStoryMp4',
            {
              'videoPath': absVideo,
              'coverImagePath': absCover,
              'blobSpecJson': moment.effectiveBlobSpec.toJsonString(),
              'dateLabel': dateLabel,
              'caption': moment.caption.trim(),
              'dominantColor': moment.dominantColor ?? 0xFFA8D8FA,
              'isDark': isDark,
              'outputPath': outMp4,
            },
          );
          if (exported != null && File(exported).existsSync()) {
            return File(exported);
          }
        } catch (_) {
          // Graceful fallback to high-res PNG 9:16 Story below
        }
      }
    }

    // 2. Crisp 1080x1920 PNG Organic Droplet Story
    final imgFile =
        await MediaStorageService.instance.resolveFile(moment.imagePath);
    if (!imgFile.existsSync()) return null;
    final uiImg = await _decodeUiImage(imgFile, targetWidth: 960);
    if (uiImg == null) return null;

    try {
      const w = 1080.0;
      const h = 1920.0;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, w, h));

      final dom = Color(moment.dominantColor ?? 0xFFA8D8FA);
      _paintStoryBackdrop(canvas, const Size(w, h), dom, isDark);

      const blobSize = 860.0;
      const blobRect = Rect.fromLTWH(
        (w - blobSize) / 2,
        (h - blobSize) / 2 - 90,
        blobSize,
        blobSize,
      );
      final spec = moment.effectiveMemoryDna.effectiveBlobSpec;
      final localPath = OrganicBlobPathGenerator.buildPath(
        const Size(blobSize, blobSize),
        spec,
      );
      final blobPath = localPath.shift(blobRect.topLeft);

      // Soft grounded shadow
      canvas.drawPath(
        blobPath.shift(const Offset(0, 14)),
        Paint()
          ..color = isDark
              ? Colors.black.withValues(alpha: 0.28)
              : const Color(0xFF253849).withValues(alpha: 0.10),
      );

      // Clipped user photo (100% pure center colors)
      canvas.save();
      canvas.clipPath(blobPath);
      _drawImageCover(canvas, uiImg, blobRect);
      canvas.restore();

      // Soft Sky / Lavender / Mint Fresnel rim
      _paintFresnelRim(canvas, blobPath, blobRect, isDark: isDark, width: 4.0);

      // Caption & Date
      final textPrimary =
          isDark ? const Color(0xFFEDF5FC) : const Color(0xFF253849);
      final textSecondary =
          isDark ? const Color(0xFFA4B7C9) : const Color(0xFF617587);

      var yCursor = blobRect.bottom + 78.0;
      final caption = moment.caption.trim();
      if (caption.isNotEmpty) {
        final tp = _layoutText(
          caption,
          color: textPrimary,
          fontSize: 42,
          fontWeight: FontWeight.w500,
          maxWidth: w - 160,
          maxLines: 2,
        );
        tp.paint(canvas, Offset((w - tp.width) / 2, yCursor));
        yCursor += tp.height + 26;
      }

      if (dateLabel.isNotEmpty) {
        final dtTp = _layoutText(
          dateLabel,
          color: textSecondary,
          fontSize: 32,
          fontWeight: FontWeight.w400,
          maxWidth: w - 160,
        );
        dtTp.paint(canvas, Offset((w - dtTp.width) / 2, yCursor));
      }

      // Quiet Jotlook brand mark signature at bottom
      final brandTp = _layoutText(
        'Jotlook',
        color: textSecondary.withValues(alpha: 0.72),
        fontSize: 30,
        fontWeight: FontWeight.w600,
        letterSpacing: 1.0,
        maxWidth: w - 160,
      );
      brandTp.paint(canvas, Offset((w - brandTp.width) / 2, h - 128));

      final picture = recorder.endRecording();
      final rendered = await picture.toImage(w.toInt(), h.toInt());
      final byteData =
          await rendered.toByteData(format: ui.ImageByteFormat.png);
      rendered.dispose();
      picture.dispose();
      if (byteData == null) return null;

      final outFile = File(
        p.join(
          tempDir.path,
          'jotlook_card_story_${moment.id.substring(0, 8)}_$ts.png',
        ),
      );
      await outFile.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
      return outFile;
    } finally {
      uiImg.dispose();
    }
  }

  Future<bool> shareMomentStory({
    required Moment moment,
    required String dateLabel,
    required bool isDark,
  }) async {
    final file = await generateMomentStoryFile(
      moment: moment,
      dateLabel: dateLabel,
      isDark: isDark,
    );
    if (file == null || !file.existsSync()) return false;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
      ),
    );
    return true;
  }

  /// Generates a 9:16 Monthly Memory Jar Poster (`1080x1920` PNG) showcasing
  /// the month's living bubbles inside the soft glass vessel + true color
  /// palette strip + quiet Jotlook signature.
  Future<File?> generateJarPosterFile({
    required String monthTitle,
    required String countSummary,
    required List<JarPosterDrop> drops,
    required bool isDark,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final ts = DateTime.now().millisecondsSinceEpoch;
    const w = 1080.0;
    const h = 1920.0;

    // Decode unlocked thumbnails (capped cleanly for fast memory-safe export)
    final decodedMap = <String, ui.Image>{};
    for (final drop in drops.take(36)) {
      if (drop.moment.isSealed) continue;
      final file = await MediaStorageService.instance
          .resolveFile(drop.moment.thumbPath);
      if (!file.existsSync()) continue;
      final img = await _decodeUiImage(file, targetWidth: 280);
      if (img != null) decodedMap[drop.moment.id] = img;
    }

    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, w, h));

      final paletteColors = drops
          .where((d) => !d.moment.isSealed && d.moment.dominantColor != null)
          .map((d) => Color(d.moment.dominantColor!))
          .take(6)
          .toList();
      final dominantTint = paletteColors.isNotEmpty
          ? paletteColors.first
          : const Color(0xFFA8D8FA);

      _paintStoryBackdrop(canvas, const Size(w, h), dominantTint, isDark);

      final textPrimary =
          isDark ? const Color(0xFFEDF5FC) : const Color(0xFF253849);
      final textSecondary =
          isDark ? const Color(0xFFA4B7C9) : const Color(0xFF617587);

      // Top title
      final titleTp = _layoutText(
        monthTitle,
        color: textPrimary,
        fontSize: 52,
        fontWeight: FontWeight.w600,
        maxWidth: w - 140,
      );
      titleTp.paint(canvas, Offset((w - titleTp.width) / 2, 136));

      // Soft rounded glass jar container
      const jarRect = Rect.fromLTWH(120, 268, 840, 1210);
      final jarRRect = RRect.fromRectAndCorners(
        jarRect,
        topLeft: const Radius.circular(140),
        topRight: const Radius.circular(140),
        bottomLeft: const Radius.circular(180),
        bottomRight: const Radius.circular(180),
      );
      final jarPath = Path()..addRRect(jarRRect);

      // Subtle translucent jar fill
      canvas.drawPath(
        jarPath,
        Paint()
          ..color = isDark
              ? const Color(0xFF192A3C).withValues(alpha: 0.62)
              : Colors.white.withValues(alpha: 0.72),
      );

      // Render every memory bubble inside the jar
      canvas.save();
      canvas.clipPath(jarPath);
      for (final drop in drops.take(36)) {
        final cx = jarRect.left + drop.nx * jarRect.width;
        final cy = jarRect.top + drop.ny * jarRect.height;
        final r = (drop.nRadius * jarRect.width).clamp(32.0, 160.0);
        final rect = Rect.fromCircle(center: Offset(cx, cy), radius: r);
        final spec = drop.moment.effectiveBlobSpec;
        final path = OrganicBlobPathGenerator.buildPath(
          Size(rect.width, rect.height),
          spec,
        ).shift(rect.topLeft);

        canvas.drawPath(
          path.shift(const Offset(0, 6)),
          Paint()
            ..color = isDark
                ? Colors.black.withValues(alpha: 0.22)
                : const Color(0xFF253849).withValues(alpha: 0.08),
        );

        canvas.save();
        canvas.clipPath(path);
        if (drop.moment.isSealed) {
          canvas.drawRect(
            rect,
            Paint()
              ..color = isDark
                  ? const Color(0xFF1A2939)
                  : const Color(0xFFFBF8F1),
          );
          canvas.drawCircle(
            rect.center,
            r * 0.28,
            Paint()..color = const Color(0xFFA8D8FA).withValues(alpha: 0.85),
          );
        } else {
          final img = decodedMap[drop.moment.id];
          if (img != null) {
            _drawImageCover(canvas, img, rect);
          } else {
            canvas.drawRect(
              rect,
              Paint()..color = Color(drop.moment.dominantColor ?? 0xFFA8D8FA),
            );
          }
        }
        canvas.restore();

        _paintFresnelRim(canvas, path, rect, isDark: isDark, width: 2.6);
      }
      canvas.restore();

      // Delicate Fresnel rim around the jar itself
      _paintFresnelRim(canvas, jarPath, jarRect, isDark: isDark, width: 3.6);

      // Palette color dots extracted from the month's real photos
      if (paletteColors.isNotEmpty) {
        const dotR = 14.0;
        const gap = 22.0;
        final totalW =
            paletteColors.length * dotR * 2 + (paletteColors.length - 1) * gap;
        var dx = (w - totalW) / 2 + dotR;
        const dy = 1554.0;
        for (final c in paletteColors) {
          canvas.drawCircle(Offset(dx, dy), dotR, Paint()..color = c);
          dx += dotR * 2 + gap;
        }
      }

      // Summary count line
      final summaryTp = _layoutText(
        countSummary,
        color: textSecondary,
        fontSize: 32,
        fontWeight: FontWeight.w500,
        maxWidth: w - 140,
      );
      summaryTp.paint(canvas, Offset((w - summaryTp.width) / 2, 1606));

      // Quiet Jotlook brand mark signature
      final brandTp = _layoutText(
        'Jotlook',
        color: textSecondary.withValues(alpha: 0.72),
        fontSize: 30,
        fontWeight: FontWeight.w600,
        letterSpacing: 1.0,
        maxWidth: w - 140,
      );
      brandTp.paint(canvas, Offset((w - brandTp.width) / 2, h - 122));

      final picture = recorder.endRecording();
      final rendered = await picture.toImage(w.toInt(), h.toInt());
      final byteData =
          await rendered.toByteData(format: ui.ImageByteFormat.png);
      rendered.dispose();
      picture.dispose();
      if (byteData == null) return null;

      final outFile = File(
        p.join(tempDir.path, 'jotlook_card_jar_$ts.png'),
      );
      await outFile.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
      return outFile;
    } finally {
      for (final img in decodedMap.values) {
        img.dispose();
      }
    }
  }

  Future<bool> shareJarPoster({
    required String monthTitle,
    required String countSummary,
    required List<JarPosterDrop> drops,
    required bool isDark,
  }) async {
    final file = await generateJarPosterFile(
      monthTitle: monthTitle,
      countSummary: countSummary,
      drops: drops,
      isDark: isDark,
    );
    if (file == null || !file.existsSync()) return false;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
      ),
    );
    return true;
  }

  Future<ui.Image?> _decodeUiImage(File file, {int? targetWidth}) async {
    try {
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: targetWidth,
      );
      final frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    } catch (_) {
      return null;
    }
  }

  void _paintStoryBackdrop(
    Canvas canvas,
    Size size,
    Color dominant,
    bool isDark,
  ) {
    final baseTop = isDark ? const Color(0xFF111D2B) : const Color(0xFFF5F9FC);
    final baseBot = isDark ? const Color(0xFF192A3C) : const Color(0xFFEAF4FB);
    final top = Color.lerp(baseTop, dominant, isDark ? 0.14 : 0.08)!;
    final bot = Color.lerp(baseBot, dominant, isDark ? 0.18 : 0.12)!;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          [top, bot],
        ),
    );
  }

  void _drawImageCover(Canvas canvas, ui.Image image, Rect dst) {
    final iw = image.width.toDouble();
    final ih = image.height.toDouble();
    final side = math.min(iw, ih);
    final src = Rect.fromLTWH((iw - side) / 2, (ih - side) / 2, side, side);
    canvas.drawImageRect(
      image,
      src,
      dst,
      Paint()..filterQuality = FilterQuality.high,
    );
  }

  void _paintFresnelRim(
    Canvas canvas,
    Path path,
    Rect bounds, {
    required bool isDark,
    required double width,
  }) {
    final sky = isDark ? const Color(0xFFA4D8FF) : const Color(0xFFA8D8FA);
    final lav = isDark ? const Color(0xFFBDBFEF) : const Color(0xFFDEDFF8);
    final mint = isDark ? const Color(0xFF9EDCD1) : const Color(0xFFC8EEE5);

    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = sky.withValues(alpha: isDark ? 0.48 : 0.65),
    );

    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(
        bounds.center.dx,
        bounds.top - 12,
        bounds.right + 12,
        bounds.bottom + 12,
      ),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width * 0.78
        ..color = lav.withValues(alpha: isDark ? 0.42 : 0.58),
    );
    canvas.restore();

    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(
        bounds.left - 12,
        bounds.center.dy,
        bounds.center.dx + 40,
        bounds.bottom + 12,
      ),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width * 0.72
        ..color = mint.withValues(alpha: isDark ? 0.42 : 0.56),
    );
    canvas.restore();

    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(
        bounds.left - 12,
        bounds.top - 12,
        bounds.center.dx + 24,
        bounds.center.dy,
      ),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width * 0.85
        ..color = Colors.white.withValues(alpha: isDark ? 0.50 : 0.84),
    );
    canvas.restore();
  }

  TextPainter _layoutText(
    String text, {
    required Color color,
    required double fontSize,
    required FontWeight fontWeight,
    required double maxWidth,
    double letterSpacing = 0.0,
    int maxLines = 1,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: fontWeight,
          letterSpacing: letterSpacing,
          height: 1.32,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: maxLines,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    return tp;
  }
}
