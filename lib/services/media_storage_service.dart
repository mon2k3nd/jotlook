import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:exif/exif.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/utils/film_looks.dart';
import '../core/utils/jotlook_jpeg_metadata.dart';

class StorageUsageReport {
  const StorageUsageReport({
    required this.photosBytes,
    this.videosBytes = 0,
    this.audioBytes = 0,
    this.databaseBytes = 0,
    required this.cacheBytes,
    required this.orphanBytes,
    required this.orphanCount,
    this.trashCount = 0,
  });

  final int photosBytes;
  final int videosBytes;
  final int audioBytes;
  final int databaseBytes;
  final int cacheBytes;
  final int orphanBytes;
  final int orphanCount;
  final int trashCount;

  int get mediaBytes => photosBytes + videosBytes + audioBytes;
  int get totalBytes =>
      photosBytes + videosBytes + audioBytes + databaseBytes + cacheBytes + orphanBytes;
  int get reclaimableBytes => cacheBytes + orphanBytes;

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 KB';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024.0).clamp(1.0, 999.0).toStringAsFixed(0)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024.0 * 1024.0)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024.0 * 1024.0 * 1024.0)).toStringAsFixed(2)} GB';
  }
}

class ProcessedMediaResult {
  const ProcessedMediaResult({
    required this.relativeImagePath,
    required this.relativeThumbPath,
    this.relativeOriginalPath,
    this.dominantColor,
  });

  final String relativeImagePath;
  final String relativeThumbPath;

  /// Relative path (`originals/<id>.jpg`) to the uncropped full-frame master.
  final String? relativeOriginalPath;
  final int? dominantColor;
}

class ExifPhotoMetadata {
  const ExifPhotoMetadata({
    this.capturedAt,
    this.lat,
    this.lng,
  });

  final DateTime? capturedAt;
  final double? lat;
  final double? lng;
}

class MediaStorageService {
  MediaStorageService._();

  static final MediaStorageService instance = MediaStorageService._();

  Directory? _docsDir;

  /// Synchronous cached documents directory path (populated on app start).
  String? get cachedDocsPath => _docsDir?.path;

  Future<Directory> getDocsDir() async {
    return _docsDir ??= await getApplicationDocumentsDirectory();
  }

  /// Resolves a relative media path synchronously if [ensureDirectories] has run.
  File? resolveFileSync(String relativePath) {
    final base = _docsDir?.path;
    if (base == null) return null;
    return File(p.joinAll([base, ...relativePath.split('/')]));
  }

  Future<void> ensureDirectories({String? customDocsPath}) async {
    final basePath = customDocsPath ?? (await getDocsDir()).path;
    await Directory(p.join(basePath, 'originals')).create(recursive: true);
    await Directory(p.join(basePath, 'images')).create(recursive: true);
    await Directory(p.join(basePath, 'thumbs')).create(recursive: true);
    await Directory(p.join(basePath, 'audio')).create(recursive: true);
    await Directory(p.join(basePath, 'videos')).create(recursive: true);
    await Directory(p.join(basePath, 'widgets')).create(recursive: true);
  }

  static const List<String> _staleTempPrefixes = [
    'jotlook_cap_',
    'jotlook_backup_',
    'jotlook_full_',
    'jotlook_incremental_',
    'jotlook_enc_stage_',
    'jotlook_dec_',
    'jotlook_inspect_',
    'jotlook_rollback_',
    'jotlook_dump_',
    'jotlook_restore_',
    'jotlook_recovery_scan',
    'jotlook_polaroid_',
    'jotlook_recap_',
    'jotlook_slideshow_',
    'jotlook_memory_book_',
    'jotlook_card_',
    'jotlook_wallpaper_',
    'jotlook_time_window_',
    'jotlook_capsule_',
  ];

  /// Silently prunes orphaned temporary capture/export/restore artifacts older
  /// than [maxAge] (default 24h) AND enforces a 40 MB LRU cap on cached OSM map
  /// tiles so cache storage stays lean across years of daily use.
  Future<int> cleanupStaleTempFiles({
    Duration maxAge = const Duration(hours: 24),
    int maxOsmCacheBytes = 40 * 1024 * 1024,
  }) async {
    var removed = 0;
    try {
      final tempDir = await getTemporaryDirectory();
      if (!await tempDir.exists()) return 0;
      final cutoff = DateTime.now().subtract(maxAge);
      await for (final entity in tempDir.list(followLinks: false)) {
        final name = p.basename(entity.path);
        final isStaleTemp =
            _staleTempPrefixes.any((prefix) => name.startsWith(prefix)) ||
                name.toLowerCase().endsWith('.jotlook');
        if (!isStaleTemp) {
          continue;
        }
        try {
          final stat = await entity.stat();
          if (stat.modified.isBefore(cutoff)) {
            await entity.delete(recursive: true);
            removed++;
          }
        } catch (_) {}
      }

      // Enforce LRU size cap on cached OSM map tiles (default 40 MB)
      final osmDir = Directory(p.join(tempDir.path, 'osm_tiles'));
      if (await osmDir.exists()) {
        final tileEntries = <(File, DateTime, int)>[];
        var totalOsmBytes = 0;
        await for (final entity in osmDir.list(followLinks: false)) {
          if (entity is! File) continue;
          try {
            final stat = await entity.stat();
            totalOsmBytes += stat.size;
            tileEntries.add((entity, stat.modified, stat.size));
          } catch (_) {}
        }
        if (totalOsmBytes > maxOsmCacheBytes) {
          tileEntries.sort((a, b) => a.$2.compareTo(b.$2)); // oldest first
          for (final (file, _, size) in tileEntries) {
            if (totalOsmBytes <= maxOsmCacheBytes) break;
            try {
              await file.delete();
              totalOsmBytes -= size;
              removed++;
            } catch (_) {}
          }
        }
      }
    } catch (_) {}
    return removed;
  }

  /// Computes exact internal storage breakdown across active/trashed photos,
  /// videos, ambient audio, database, cache/map tiles, and orphaned files.
  Future<StorageUsageReport> computeStorageUsage(
    Set<String> activeRelativePaths, {
    int trashCount = 0,
    String? databaseFilePath,
  }) async {
    await ensureDirectories();
    final docs = await getDocsDir();
    final tempDir = await getTemporaryDirectory();
    final docsPath = docs.path;
    final tempPath = tempDir.path;
    final activeNormalized =
        activeRelativePaths.map((e) => e.replaceAll('\\', '/')).toSet();

    return Isolate.run(() {
      var photosBytes = 0;
      var videosBytes = 0;
      var audioBytes = 0;
      var databaseBytes = 0;
      var orphanBytes = 0;
      var orphanCount = 0;
      var cacheBytes = 0;

      if (databaseFilePath != null) {
        final dbFile = File(databaseFilePath);
        if (dbFile.existsSync()) {
          databaseBytes = dbFile.lengthSync();
        }
      }

      for (final folder in ['originals', 'images', 'thumbs', 'audio', 'videos']) {
        final dir = Directory(p.join(docsPath, folder));
        if (!dir.existsSync()) continue;
        for (final entity in dir.listSync(followLinks: false)) {
          if (entity is! File) continue;
          final base = p.basename(entity.path);
          if (base.endsWith('.tmp')) {
            cacheBytes += entity.lengthSync();
            continue;
          }
          final rel = '$folder/$base';
          final size = entity.lengthSync();
          if (activeNormalized.contains(rel)) {
            if (folder == 'videos') {
              videosBytes += size;
            } else if (folder == 'audio') {
              audioBytes += size;
            } else {
              photosBytes += size;
            }
          } else {
            orphanBytes += size;
            orphanCount++;
          }
        }
      }

      // Temp exports/captures + cached OSM tiles
      final tempRoot = Directory(tempPath);
      if (tempRoot.existsSync()) {
        for (final entity in tempRoot.listSync(followLinks: false)) {
          final name = p.basename(entity.path);
          if (name == 'osm_tiles' && entity is Directory) {
            for (final tile in entity.listSync(recursive: true)) {
              if (tile is File) cacheBytes += tile.lengthSync();
            }
          } else if (_staleTempPrefixes.any((pre) => name.startsWith(pre)) ||
              name.toLowerCase().endsWith('.jotlook')) {
            if (entity is File) {
              cacheBytes += entity.lengthSync();
            } else if (entity is Directory) {
              for (final child in entity.listSync(recursive: true)) {
                if (child is File) cacheBytes += child.lengthSync();
              }
            }
          }
        }
      }

      return StorageUsageReport(
        photosBytes: photosBytes,
        videosBytes: videosBytes,
        audioBytes: audioBytes,
        databaseBytes: databaseBytes,
        cacheBytes: cacheBytes,
        orphanBytes: orphanBytes,
        orphanCount: orphanCount,
        trashCount: trashCount,
      );
    });
  }

  /// Writes [bytes] to a sibling `.tmp` file, flushes & verifies exact byte
  /// length, then atomically renames into [targetPath] without pre-deleting the
  /// destination (POSIX atomic replace; safe `.bak` swap fallback on Windows).
  static void writeFileAtomicallySync(String targetPath, Uint8List bytes) {
    final tmpPath = '$targetPath.tmp';
    final tmpFile = File(tmpPath);
    try {
      tmpFile.parent.createSync(recursive: true);
      tmpFile.writeAsBytesSync(bytes, flush: true);
      if (!tmpFile.existsSync() || tmpFile.lengthSync() != bytes.length) {
        throw const FileSystemException('Atomic write verification failed');
      }
      try {
        tmpFile.renameSync(targetPath);
      } on FileSystemException {
        // Windows fallback when destination exists: rename dest -> .bak first
        // so original bytes remain recoverable if swap fails.
        final destFile = File(targetPath);
        final bakPath = '$targetPath.bak';
        final bakFile = File(bakPath);
        if (bakFile.existsSync()) bakFile.deleteSync();
        final hadDest = destFile.existsSync();
        if (hadDest) destFile.renameSync(bakPath);
        try {
          tmpFile.renameSync(targetPath);
          if (hadDest && bakFile.existsSync()) bakFile.deleteSync();
        } catch (_) {
          if (hadDest && bakFile.existsSync() && !destFile.existsSync()) {
            try {
              bakFile.renameSync(targetPath);
            } catch (_) {}
          }
          rethrow;
        }
      }
    } catch (_) {
      try {
        if (tmpFile.existsSync()) tmpFile.deleteSync();
      } catch (_) {}
      rethrow;
    }
  }

  /// Safely deletes temporary files, OSM map tile cache, and orphaned internal
  /// media files NOT referenced by SQLite (never touches active user photos or
  /// in-flight `.tmp` files written within the last 10 minutes!).
  Future<int> clearCacheAndOrphans(Set<String> activeRelativePaths) async {
    await ensureDirectories();
    final docs = await getDocsDir();
    final tempDir = await getTemporaryDirectory();
    final docsPath = docs.path;
    final tempPath = tempDir.path;
    final activeNormalized =
        activeRelativePaths.map((e) => e.replaceAll('\\', '/')).toSet();
    final tmpCutoff = DateTime.now().subtract(const Duration(minutes: 10));

    return Isolate.run(() {
      var freedBytes = 0;

      // 1. Delete orphan internal files not referenced in SQLite
      for (final folder in ['originals', 'images', 'thumbs', 'audio', 'videos']) {
        final dir = Directory(p.join(docsPath, folder));
        if (!dir.existsSync()) continue;
        for (final entity in dir.listSync(followLinks: false)) {
          if (entity is! File) continue;
          final base = p.basename(entity.path);
          if (base.endsWith('.tmp') || base.endsWith('.bak')) {
            try {
              if (entity.statSync().modified.isAfter(tmpCutoff)) continue;
            } catch (_) {
              continue;
            }
          }
          final rel = '$folder/$base';
          if (!activeNormalized.contains(rel)) {
            try {
              freedBytes += entity.lengthSync();
              entity.deleteSync();
            } catch (_) {}
          }
        }
      }

      // 2. Delete temp artifacts & cached OSM tiles
      final tempRoot = Directory(tempPath);
      if (tempRoot.existsSync()) {
        for (final entity in tempRoot.listSync(followLinks: false)) {
          final name = p.basename(entity.path);
          if (name == 'osm_tiles' && entity is Directory) {
            for (final tile in entity.listSync(recursive: true)) {
              if (tile is File) freedBytes += tile.lengthSync();
            }
            try {
              entity.deleteSync(recursive: true);
            } catch (_) {}
          } else if (_staleTempPrefixes.any((pre) => name.startsWith(pre)) ||
              name.toLowerCase().endsWith('.jotlook')) {
            try {
              if (entity is File) {
                freedBytes += entity.lengthSync();
              } else if (entity is Directory) {
                for (final child in entity.listSync(recursive: true)) {
                  if (child is File) freedBytes += child.lengthSync();
                }
              }
              entity.deleteSync(recursive: true);
            } catch (_) {}
          }
        }
      }

      return freedBytes;
    });
  }

  Future<String> resolveAbsolutePath(String relativePath) async {
    final docs = await getDocsDir();
    return p.joinAll([docs.path, ...relativePath.split('/')]);
  }

  Future<File> resolveFile(String relativePath) async {
    return File(await resolveAbsolutePath(relativePath));
  }

  /// Pure helper resolving whether a raw decoded camera buffer needs explicit
  /// hardware sensor rotation (immune to OEM Camera2 HALs that overwrite EXIF
  /// orientation with physical gravity when tilting sideways or upside-down).
  ///
  /// Returns rotation angle in degrees (`0`, `90`, `180`, `270`), or `null` to
  /// defer to standard `img.bakeOrientation` (used for gallery imports / iOS).
  static int? resolveChassisLockedRotation({
    required int rawWidth,
    required int rawHeight,
    required int? fixedSensorRotationDegrees,
  }) {
    if (fixedSensorRotationDegrees == null) return null;
    final norm = ((fixedSensorRotationDegrees % 360) + 360) % 360;
    if (norm == 90 || norm == 270) {
      // Standard portrait phone sensor mounted sideways relative to chassis:
      // - If raw buffer is landscape (w > h), ALWAYS rotate by exact hardware
      //   sensor angle (90 or 270), completely ignoring any gravity-corrupted EXIF!
      // - If raw buffer is already portrait (h >= w), HAL already baked pixels
      //   into portrait orientation -> keep 0° without letting gravity EXIF flip it!
      return rawWidth > rawHeight ? norm : 0;
    }
    return null;
  }

  /// Extracts a perceptually rich dominant ARGB color (`0xFFRRGGBB`) from an
  /// [img.Image] in < 1ms using saturation-weighted hue bucketing, gracefully
  /// falling back to a calm average tone for monochrome/minimalist photos.
  static int extractDominantColor(img.Image image) {
    final w = image.width;
    final h = image.height;
    if (w <= 0 || h <= 0) return 0xFF8A8882;

    final stepX = math.max(1, w ~/ 24);
    final stepY = math.max(1, h ~/ 24);

    final bucketWeight = List<double>.filled(12, 0.0);
    final bucketR = List<double>.filled(12, 0.0);
    final bucketG = List<double>.filled(12, 0.0);
    final bucketB = List<double>.filled(12, 0.0);

    var fallbackR = 0.0;
    var fallbackG = 0.0;
    var fallbackB = 0.0;
    var fallbackCount = 0;

    for (var y = stepY ~/ 2; y < h; y += stepY) {
      for (var x = stepX ~/ 2; x < w; x += stepX) {
        final px = image.getPixel(x, y);
        final r = px.r.toDouble().clamp(0.0, 255.0);
        final g = px.g.toDouble().clamp(0.0, 255.0);
        final b = px.b.toDouble().clamp(0.0, 255.0);

        fallbackR += r;
        fallbackG += g;
        fallbackB += b;
        fallbackCount++;

        final rn = r / 255.0;
        final gn = g / 255.0;
        final bn = b / 255.0;
        final maxC = math.max(rn, math.max(gn, bn));
        final minC = math.min(rn, math.min(gn, bn));
        final delta = maxC - minC;
        final lum = (maxC + minC) * 0.5;
        final sat =
            delta < 1e-4 ? 0.0 : delta / (1.0 - (2.0 * lum - 1.0).abs());

        if (sat < 0.14 || lum < 0.12 || lum > 0.90) continue;

        double hue;
        if (maxC == rn) {
          hue = ((gn - bn) / delta) % 6.0;
        } else if (maxC == gn) {
          hue = ((bn - rn) / delta) + 2.0;
        } else {
          hue = ((rn - gn) / delta) + 4.0;
        }
        hue *= 60.0;
        if (hue < 0) hue += 360.0;

        final bucket = (hue ~/ 30).clamp(0, 11);
        final midToneBonus = 1.0 - ((lum - 0.52).abs() * 1.4).clamp(0.0, 0.75);
        final weight = (0.35 + sat * 1.8) * midToneBonus;
        bucketWeight[bucket] += weight;
        bucketR[bucket] += r * weight;
        bucketG[bucket] += g * weight;
        bucketB[bucket] += b * weight;
      }
    }

    var bestIdx = -1;
    var bestW = 0.0;
    for (var i = 0; i < 12; i++) {
      if (bucketWeight[i] > bestW) {
        bestW = bucketWeight[i];
        bestIdx = i;
      }
    }

    int rr;
    int gg;
    int bb;
    if (bestIdx >= 0 && bestW > 2.5) {
      rr = (bucketR[bestIdx] / bestW).round().clamp(28, 240);
      gg = (bucketG[bestIdx] / bestW).round().clamp(28, 240);
      bb = (bucketB[bestIdx] / bestW).round().clamp(28, 240);
    } else if (fallbackCount > 0) {
      rr = (fallbackR / fallbackCount).round().clamp(44, 224);
      gg = (fallbackG / fallbackCount).round().clamp(44, 224);
      bb = (fallbackB / fallbackCount).round().clamp(44, 224);
    } else {
      return 0xFF8A8882;
    }

    return 0xFF000000 | (rr << 16) | (gg << 8) | bb;
  }

  /// Extracts dominant color off the UI thread from an existing stored photo.
  Future<int?> extractDominantColorFromRelativePath(String relativePath) async {
    try {
      final abs = await resolveAbsolutePath(relativePath);
      return await Isolate.run<int?>(() {
        final f = File(abs);
        if (!f.existsSync()) return null;
        final decoded = img.decodeImage(f.readAsBytesSync());
        if (decoded == null) return null;
        return extractDominantColor(decoded);
      });
    } catch (_) {
      return null;
    }
  }

  /// Processes a captured or imported photo off the UI thread:
  /// - Preserves the uncropped full-frame master in `originals/<momentId>.jpg`
  ///   (respecting sensor/EXIF orientation, selfie mirror, and manual turns so
  ///   all 4 corners & full aspect ratio remain 100% intact for original export!)
  /// - Produces derived 1:1 display preview `images/<momentId>.jpg` + 320x320
  ///   thumbnail `thumbs/<momentId>.jpg`.
  /// - Rejects corrupt/unreadable input cleanly BEFORE writing any output file.
  Future<ProcessedMediaResult> processAndSaveSquarePhoto({
    required String sourcePath,
    required String momentId,
    bool mirrorHorizontal = false,
    int? fixedSensorRotationDegrees,
    int extraQuarterTurns = 0,
    int targetSize = 1080,
    int jpegQuality = 86,
    JotlookFilmLook filmLook = JotlookFilmLook.original,
    String? customDocsPath,
  }) async {
    await ensureDirectories(customDocsPath: customDocsPath);
    final basePath = customDocsPath ?? (await getDocsDir()).path;
    final relOriginal = 'originals/$momentId.jpg';
    final relImage = 'images/$momentId.jpg';
    final relThumb = 'thumbs/$momentId.jpg';
    final absOriginal = p.join(basePath, 'originals', '$momentId.jpg');
    final absImage = p.join(basePath, 'images', '$momentId.jpg');
    final absThumb = p.join(basePath, 'thumbs', '$momentId.jpg');
    final safeSize = targetSize.clamp(720, 2048);
    final safeQuality = jpegQuality.clamp(75, 95);

    final dominantColor = await Isolate.run<int>(() {
      final srcFile = File(sourcePath);
      if (!srcFile.existsSync()) {
        throw FileSystemException('Source image not found', sourcePath);
      }
      final bytes = srcFile.readAsBytesSync();
      if (bytes.isEmpty) {
        throw FormatException('Empty image file at $sourcePath');
      }
      var decoded = img.decodeImage(bytes);
      if (decoded == null || decoded.width <= 0 || decoded.height <= 0) {
        throw FormatException('Corrupt or unsupported image at $sourcePath');
      }

      final lockedDeg = resolveChassisLockedRotation(
        rawWidth: decoded.width,
        rawHeight: decoded.height,
        fixedSensorRotationDegrees: fixedSensorRotationDegrees,
      );
      final origExifOrientation = decoded.exif.imageIfd.orientation ?? 1;
      var transformedPixels = false;

      if (lockedDeg != null) {
        decoded.exif.imageIfd.orientation = 1;
        if (lockedDeg != 0) {
          decoded = img.copyRotate(decoded, angle: lockedDeg);
          transformedPixels = true;
        }
      } else if (origExifOrientation != 1) {
        decoded = img.bakeOrientation(decoded);
        transformedPixels = true;
      }

      if (mirrorHorizontal) {
        decoded = img.flipHorizontal(decoded);
        transformedPixels = true;
      }

      final turns = ((extraQuarterTurns % 4) + 4) % 4;
      if (turns != 0) {
        decoded = img.copyRotate(decoded, angle: turns * 90);
        transformedPixels = true;
      }

      // 1. Persist uncropped full-frame master in `originals/<momentId>.jpg`:
      // If source is already a valid upright JPEG needing zero pixel transforms,
      // preserve exact original JPEG bytes losslessly; otherwise encode the
      // upright/mirrored full-frame uncropped image at quality 95!
      final isRawJpeg =
          bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xD8;
      final Uint8List originalMasterBytes = (!transformedPixels && isRawJpeg)
          ? bytes
          : Uint8List.fromList(img.encodeJpg(decoded, quality: 95));

      // 2. Build derived 1:1 square display preview + 320x320 thumbnail
      final side = math.min(decoded.width, decoded.height);
      final offsetX = (decoded.width - side) ~/ 2;
      final offsetY = (decoded.height - side) ~/ 2;
      final squared = img.copyCrop(
        decoded,
        x: offsetX,
        y: offsetY,
        width: side,
        height: side,
      );

      final outSide = math.min(side, safeSize);
      final mainImg = side == outSide
          ? squared
          : img.copyResize(
              squared,
              width: outSide,
              height: outSide,
              interpolation: img.Interpolation.cubic,
            );
      filmLook.applyToImage(mainImg);

      final thumbImg = img.copyResize(
        mainImg,
        width: 320,
        height: 320,
        interpolation: img.Interpolation.average,
      );
      final domColor = extractDominantColor(thumbImg);

      writeFileAtomicallySync(absOriginal, originalMasterBytes);
      writeFileAtomicallySync(
        absImage,
        Uint8List.fromList(img.encodeJpg(mainImg, quality: safeQuality)),
      );
      writeFileAtomicallySync(
        absThumb,
        Uint8List.fromList(img.encodeJpg(thumbImg, quality: 78)),
      );
      return domColor;
    });

    return ProcessedMediaResult(
      relativeImagePath: relImage,
      relativeThumbPath: relThumb,
      relativeOriginalPath: relOriginal,
      dominantColor: dominantColor,
    );
  }

  /// Rotates an already-saved moment's preview, thumbnail, AND full-frame
  /// original (when present) in-place by [quarterTurns] * 90° clockwise off
  /// the UI thread while preserving embedded metadata!
  Future<void> rotateSavedSquarePhoto({
    required String relativeImagePath,
    required String relativeThumbPath,
    String? relativeOriginalPath,
    required int quarterTurns,
    String? customDocsPath,
  }) async {
    final turns = ((quarterTurns % 4) + 4) % 4;
    if (turns == 0) return;
    final basePath = customDocsPath ?? (await getDocsDir()).path;
    String resolveLocal(String rel) => p.joinAll([basePath, ...rel.split('/')]);

    final targets = <(String, int, bool)>[
      (resolveLocal(relativeImagePath), 88, true),
      (resolveLocal(relativeThumbPath), 78, false),
      if (relativeOriginalPath != null &&
          relativeOriginalPath.trim().isNotEmpty)
        (resolveLocal(relativeOriginalPath), 95, true),
    ];

    await Isolate.run(() {
      for (final (pathStr, quality, preserveMeta) in targets) {
        final f = File(pathStr);
        if (!f.existsSync()) continue;
        final rawBytes = f.readAsBytesSync();
        final existingMeta = preserveMeta
            ? JotlookJpegMetadataCodec.extractMetadata(rawBytes)
            : null;
        final decoded = img.decodeImage(rawBytes);
        if (decoded == null) continue;
        final rotated = img.copyRotate(decoded, angle: turns * 90);
        var encoded = Uint8List.fromList(
          img.encodeJpg(rotated, quality: quality),
        );
        if (existingMeta != null) {
          encoded = JotlookJpegMetadataCodec.embedMetadata(
            encoded,
            existingMeta,
          );
        }
        MediaStorageService.writeFileAtomicallySync(pathStr, encoded);
      }
    });
  }

  Future<void> deleteMomentMedia({
    required String relativeImagePath,
    required String relativeThumbPath,
    String? relativeOriginalPath,
    String? relativeAudioPath,
    String? relativeVideoPath,
  }) async {
    if (relativeOriginalPath != null && relativeOriginalPath.trim().isNotEmpty) {
      try {
        final origFile = await resolveFile(relativeOriginalPath);
        if (await origFile.exists()) await origFile.delete();
      } catch (_) {}
    }
    if (relativeImagePath.trim().isNotEmpty) {
      try {
        final imgFile = await resolveFile(relativeImagePath);
        if (await imgFile.exists()) await imgFile.delete();
      } catch (_) {}
    }
    if (relativeThumbPath.trim().isNotEmpty) {
      try {
        final thumbFile = await resolveFile(relativeThumbPath);
        if (await thumbFile.exists()) await thumbFile.delete();
      } catch (_) {}
    }
    if (relativeAudioPath != null && relativeAudioPath.trim().isNotEmpty) {
      try {
        final audioFile = await resolveFile(relativeAudioPath);
        if (await audioFile.exists()) await audioFile.delete();
      } catch (_) {}
    }
    if (relativeVideoPath != null && relativeVideoPath.trim().isNotEmpty) {
      try {
        final videoFile = await resolveFile(relativeVideoPath);
        if (await videoFile.exists()) await videoFile.delete();
      } catch (_) {}
    }
  }

  Future<void> deleteAllMedia() async {
    final docs = await getDocsDir();
    for (final folder in [
      'originals',
      'images',
      'thumbs',
      'audio',
      'videos',
      'widgets',
    ]) {
      final dir = Directory(p.join(docs.path, folder));
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    }
    await ensureDirectories();
  }

  /// Extracts capture timestamp and GPS coordinates from EXIF if available.
  Future<ExifPhotoMetadata> extractExifMetadata(String sourcePath) async {
    try {
      final bytes = await File(sourcePath).readAsBytes();
      final tags = await readExifFromBytes(bytes);
      if (tags.isEmpty) return const ExifPhotoMetadata();

      DateTime? capturedAt;
      final dateStr = tags['EXIF DateTimeOriginal']?.printable ??
          tags['Image DateTime']?.printable;
      if (dateStr != null) {
        capturedAt = _parseExifDateTime(dateStr);
      }

      double? lat;
      double? lng;
      final latValues = tags['GPS GPSLatitude']?.values.toList();
      final latRef = tags['GPS GPSLatitudeRef']?.printable;
      final lngValues = tags['GPS GPSLongitude']?.values.toList();
      final lngRef = tags['GPS GPSLongitudeRef']?.printable;

      if (latValues != null &&
          latValues.length == 3 &&
          lngValues != null &&
          lngValues.length == 3) {
        lat = _dmsToDecimal(latValues, latRef == 'S');
        lng = _dmsToDecimal(lngValues, lngRef == 'W');
      }

      return ExifPhotoMetadata(capturedAt: capturedAt, lat: lat, lng: lng);
    } catch (_) {
      return const ExifPhotoMetadata();
    }
  }

  DateTime? _parseExifDateTime(String raw) {
    // Format: "YYYY:MM:DD HH:MM:SS"
    final parts = raw.trim().split(' ');
    if (parts.length != 2) return null;
    final dateParts = parts[0].split(':');
    final timeParts = parts[1].split(':');
    if (dateParts.length != 3 || timeParts.length != 3) return null;
    final y = int.tryParse(dateParts[0]);
    final m = int.tryParse(dateParts[1]);
    final d = int.tryParse(dateParts[2]);
    final hh = int.tryParse(timeParts[0]);
    final mm = int.tryParse(timeParts[1]);
    final ss = int.tryParse(timeParts[2]);
    if (y == null || m == null || d == null || hh == null || mm == null) {
      return null;
    }
    return DateTime(y, m, d, hh, mm, ss ?? 0);
  }

  double? _dmsToDecimal(List<dynamic> values, bool negative) {
    double ratioToDouble(dynamic r) {
      if (r is Ratio) {
        return r.denominator == 0 ? 0.0 : r.numerator / r.denominator;
      }
      return double.tryParse(r.toString()) ?? 0.0;
    }

    final deg = ratioToDouble(values[0]);
    final min = ratioToDouble(values[1]);
    final sec = ratioToDouble(values[2]);
    final res = deg + (min / 60.0) + (sec / 3600.0);
    if (res.isNaN || res.isInfinite) return null;
    return negative ? -res : res;
  }
}
