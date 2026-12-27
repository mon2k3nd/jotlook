import 'dart:io';

import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:uuid/uuid.dart';

import '../core/utils/date_utils.dart';
import '../core/utils/jotlook_jpeg_metadata.dart';
import '../data/models/journey.dart';
import '../data/models/moment.dart';
import '../data/repositories/journey_repository.dart';
import '../data/repositories/moment_repository.dart';
import 'media_storage_service.dart';

class GalleryRecoveryResult {
  const GalleryRecoveryResult({
    required this.restoredCount,
    required this.permissionDenied,
  });

  final int restoredCount;
  final bool permissionDenied;
}

/// Manages saving Jotlook photos directly to the device gallery (`Pictures/Jotlook/`)
/// with embedded `JOTLOOK_META_V1` JSON headers AND automatically recovering 100%
/// of moments (exact timestamp, organic shape, caption, tag, GPS, camera telemetry)
/// after app uninstall & reinstall!
class DeviceGallerySyncService {
  DeviceGallerySyncService._();

  static final DeviceGallerySyncService instance = DeviceGallerySyncService._();

  static const MethodChannel _channel =
      MethodChannel('com.phd.jotlook/media_store');

  /// Generates a deterministic recognizable gallery file name for a moment.
  static String galleryFileNameFor(Moment moment) {
    final shortId = moment.id.replaceAll('-', '').substring(0, 8);
    return 'JOTLOOK_${moment.createdAt}_$shortId.jpg';
  }

  /// Pure privacy guard: Time-Locked capsules must NEVER be copied into the
  /// public device gallery (`Pictures/Jotlook/` / Google Photos) until unsealed!
  static bool shouldExposeToDeviceGallery({
    required Moment moment,
    required bool saveToDeviceGallery,
  }) {
    if (!saveToDeviceGallery) return false;
    if (moment.isSealed) return false;
    return true;
  }

  /// Embeds [JotlookEmbeddedMeta] losslessly into the internal 1080x1080 JPEG
  /// file and saves/updates a copy directly into `Pictures/Jotlook/` on device.
  /// If the moment is Time-Locked, automatically removes any previously synced
  /// public gallery copy and returns `null` so the future surprise stays sealed.
  Future<String?> syncMomentToDeviceGallery({
    required Moment moment,
    Journey? journey,
    required bool saveToDeviceGallery,
  }) async {
    try {
      final absImagePath = await MediaStorageService.instance
          .resolveAbsolutePath(moment.imagePath);
      final imgFile = File(absImagePath);
      if (!await imgFile.exists()) return moment.deviceGalleryUri;

      // Always embed JOTLOOK_META_V1 losslessly into the internal JPEG first
      final rawBytes = await imgFile.readAsBytes();
      final meta = JotlookEmbeddedMeta.fromMoment(moment, journey: journey);
      final embeddedBytes =
          JotlookJpegMetadataCodec.embedMetadata(rawBytes, meta);
      MediaStorageService.writeFileAtomicallySync(absImagePath, embeddedBytes);

      // Keep sealed Time Capsules strictly inside Jotlook's private vault until unsealed!
      if (moment.isSealed) {
        if ((moment.deviceGalleryUri ?? '').isNotEmpty) {
          await deleteMomentFromDeviceGallery(moment.deviceGalleryUri);
        }
        return null;
      }

      if (!shouldExposeToDeviceGallery(
        moment: moment,
        saveToDeviceGallery: saveToDeviceGallery,
      )) {
        return moment.deviceGalleryUri;
      }

      final fileName = galleryFileNameFor(moment);
      if (Platform.isAndroid) {
        final savedUri = await _channel.invokeMethod<String>(
          'saveOrUpdateGalleryPhoto',
          {
            'sourcePath': absImagePath,
            'fileName': fileName,
            'existingUri': moment.deviceGalleryUri,
            'dateTakenMs': moment.createdAt,
          },
        );
        return savedUri ?? moment.deviceGalleryUri;
      } else {
        // iOS: save via Gal into Jotlook album
        await Gal.putImage(absImagePath, album: 'Jotlook');
        return fileName;
      }
    } catch (_) {
      return moment.deviceGalleryUri;
    }
  }

  /// Deletes the app-owned MediaStore gallery copy when a moment is permanently
  /// deleted in Jotlook so deleted shots never linger or resurrect on scan.
  Future<bool> deleteMomentFromDeviceGallery(String? deviceGalleryUri) async {
    if (!Platform.isAndroid ||
        deviceGalleryUri == null ||
        deviceGalleryUri.trim().isEmpty) {
      return false;
    }
    try {
      final res = await _channel.invokeMethod<bool>(
        'deleteGalleryPhoto',
        {'uri': deviceGalleryUri},
      );
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Requests media read access if needed and scans `Pictures/Jotlook/` for any
  /// Jotlook photos missing from local SQLite, automatically restoring 100% of
  /// their embedded metadata, custom tags, organic shapes, and dates!
  Future<GalleryRecoveryResult> scanAndRecoverDevicePhotos({
    required MomentRepository momentRepo,
    required JourneyRepository journeyRepo,
    bool requestPermissionIfNeeded = true,
  }) async {
    if (!Platform.isAndroid) {
      return const GalleryRecoveryResult(
        restoredCount: 0,
        permissionDenied: false,
      );
    }

    // Check Android 13+ READ_MEDIA_IMAGES or legacy READ_EXTERNAL_STORAGE
    var photosStatus = await Permission.photos.status;
    var storageStatus = await Permission.storage.status;
    var granted = photosStatus.isGranted ||
        photosStatus.isLimited ||
        storageStatus.isGranted;

    if (!granted && requestPermissionIfNeeded) {
      photosStatus = await Permission.photos.request();
      if (!photosStatus.isGranted && !photosStatus.isLimited) {
        storageStatus = await Permission.storage.request();
      }
      granted = photosStatus.isGranted ||
          photosStatus.isLimited ||
          storageStatus.isGranted;
    }

    if (!granted) {
      return const GalleryRecoveryResult(
        restoredCount: 0,
        permissionDenied: true,
      );
    }

    final existingMoments = await momentRepo.getAll();
    final existingIds = existingMoments.map((m) => m.id).toSet();
    final existingFileNames =
        existingMoments.map(galleryFileNameFor).toSet().toList();
    final existingJourneys = await journeyRepo.getAll();
    final journeyIds = existingJourneys.map((j) => j.id).toSet();

    final tempRoot = await getTemporaryDirectory();
    final scanDir = Directory(p.join(tempRoot.path, 'jotlook_recovery_scan'));
    if (await scanDir.exists()) {
      await scanDir.delete(recursive: true);
    }
    await scanDir.create(recursive: true);

    var restored = 0;
    try {
      final rawItems = await _channel.invokeListMethod<dynamic>(
        'scanDeviceJotlookPhotos',
        {
          'destCacheDir': scanDir.path,
          'skipFileNames': existingFileNames,
        },
      );
      if (rawItems == null || rawItems.isEmpty) {
        return const GalleryRecoveryResult(
          restoredCount: 0,
          permissionDenied: false,
        );
      }

      for (final raw in rawItems) {
        if (raw is! Map) continue;
        final uri = raw['uri'] as String?;
        final tempPath = raw['tempPath'] as String?;
        final dateTakenMs = (raw['dateTakenMs'] as num?)?.toInt() ?? 0;
        if (tempPath == null) continue;

        final file = File(tempPath);
        if (!await file.exists()) continue;

        try {
          final bytes = await file.readAsBytes();
          final embedded = JotlookJpegMetadataCodec.extractMetadata(bytes);

          // Determine canonical moment ID
          final momentId = embedded?.id ?? const Uuid().v4();
          if (existingIds.contains(momentId)) {
            continue;
          }

          // Re-create missing custom Journey Tag automatically from embedded meta!
          String? journeyId = embedded?.journeyId;
          if (journeyId != null && !journeyIds.contains(journeyId)) {
            final restoredJourney = Journey(
              id: journeyId,
              name: (embedded?.journeyName ?? '').isNotEmpty
                  ? embedded!.journeyName!
                  : 'Tag',
              colorHex: '#F5F4F0',
              iconName: (embedded?.journeyIcon ?? '').isNotEmpty
                  ? embedded!.journeyIcon!
                  : '3d:✨',
              sortOrder: journeyIds.length,
              createdAt: embedded?.createdAt ??
                  DateTime.now().toUtc().millisecondsSinceEpoch,
            );
            await journeyRepo.upsertJourney(restoredJourney);
            journeyIds.add(journeyId);
          }

          // Save 1080px image + 320px thumbnail cleanly into internal app storage
          final media =
              await MediaStorageService.instance.processAndSaveSquarePhoto(
            sourcePath: tempPath,
            momentId: momentId,
            mirrorHorizontal: false,
          );

          // Preserve exact embedded metadata inside internal copy too
          if (embedded != null) {
            final absSaved = await MediaStorageService.instance
                .resolveAbsolutePath(media.relativeImagePath);
            final savedBytes = await File(absSaved).readAsBytes();
            MediaStorageService.writeFileAtomicallySync(
              absSaved,
              JotlookJpegMetadataCodec.embedMetadata(savedBytes, embedded),
            );
          }

          // Resolve exact capture timestamp & local date
          int createdAtMs;
          String localDate;
          if (embedded != null) {
            createdAtMs = embedded.createdAt;
            localDate = embedded.localDate;
          } else {
            final exif = await MediaStorageService.instance
                .extractExifMetadata(tempPath);
            final dt = exif.capturedAt ??
                (dateTakenMs > 0
                    ? DateTime.fromMillisecondsSinceEpoch(dateTakenMs)
                    : DateTime.now());
            createdAtMs = dt.toUtc().millisecondsSinceEpoch;
            localDate = formatLocalDate(dt);
          }

          final moment = Moment(
            id: momentId,
            createdAt: createdAtMs,
            localDate: localDate,
            caption: embedded?.caption ?? '',
            imagePath: media.relativeImagePath,
            thumbPath: media.relativeThumbPath,
            journeyId: journeyId,
            lat: embedded?.lat,
            lng: embedded?.lng,
            locationLabel: embedded?.locationLabel,
            hideLocation: embedded?.hideLocation ?? false,
            rating: embedded?.rating,
            cost: embedded?.cost,
            metricValue: embedded?.metricValue,
            isDayCover: embedded?.isDayCover ?? false,
            blobSpecJson: embedded?.blobSpecJson,
            cameraLens: embedded?.cameraLens,
            zoomRatio: embedded?.zoomRatio,
            flashMode: embedded?.flashMode,
            deviceGalleryUri: uri,
            unlockAt: embedded?.unlockAt,
            dominantColor: embedded?.dominantColor ?? media.dominantColor,
            updatedAt: embedded?.updatedAt ?? createdAtMs,
          );

          await momentRepo.insertMoment(moment);
          existingIds.add(momentId);
          restored++;
        } catch (_) {}
      }
    } finally {
      try {
        if (await scanDir.exists()) await scanDir.delete(recursive: true);
      } catch (_) {}
    }

    return GalleryRecoveryResult(
      restoredCount: restored,
      permissionDenied: false,
    );
  }
}
