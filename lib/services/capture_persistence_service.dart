import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/dna/memory_dna_engine.dart';
import '../core/utils/film_looks.dart';
import '../core/utils/organic_blob.dart';
import '../data/models/jotlook_space.dart';
import '../data/models/journey.dart';
import '../data/models/moment.dart';
import '../data/repositories/chain_fusion_repository.dart';
import '../data/repositories/moment_repository.dart';
import 'device_gallery_sync_service.dart';
import 'media_storage_service.dart';

enum CaptureSaveStatus { saving, saved, failed }

/// Immutable capture job pinned at exact shutter tap or import start (V4.0 A1).
/// Never reads the mutable current Space/settings later during background save!
@immutable
class CaptureJobPayload {
  const CaptureJobPayload({
    required this.momentId,
    required this.sourceTempPath,
    required this.targetSpaceId,
    required this.localDate,
    required this.capturedAtUtcMs,
    required this.blobSpecJson,
    this.journeyId,
    this.targetChainId,
    this.isFront = false,
    this.mirrorHorizontal = false,
    this.zoomRatio = 1.0,
    this.flashMode = 'off',
    this.fixedSensorRotationDegrees,
    this.photoQualityPixelSize = 1080,
    this.photoQualityJpegQuality = 86,
    this.filmLookKey = 'original',
    this.saveCopyToGallery = false,
    this.autoGpsTag = false,
    this.relativeVideoPath,
    this.audioPath,
    this.unlockAt,
    this.caption = '',
    this.extraQuarterTurns = 0,
    this.source = 'camera',
    this.lat,
    this.lng,
    this.locationLabel,
    this.hideLocation = false,
    this.rating,
    this.cost,
    this.metricValue,
    this.dominantColorOverride,
    this.tzOffsetMinutes,
    this.deleteSourceTempAfterCommit = true,
  });

  final String momentId;
  final String sourceTempPath;
  final String targetSpaceId;
  final String localDate;
  final int capturedAtUtcMs;
  final String blobSpecJson;
  final String? journeyId;
  final String? targetChainId;
  final bool isFront;
  final bool mirrorHorizontal;
  final double zoomRatio;
  final String flashMode;
  final int? fixedSensorRotationDegrees;
  final int photoQualityPixelSize;
  final int photoQualityJpegQuality;
  final String filmLookKey;
  final bool saveCopyToGallery;
  final bool autoGpsTag;
  final String? relativeVideoPath;
  final String? audioPath;
  final int? unlockAt;
  final String caption;
  final int extraQuarterTurns;
  final String source;
  final double? lat;
  final double? lng;
  final String? locationLabel;
  final bool hideLocation;
  final int? rating;
  final double? cost;
  final double? metricValue;
  final int? dominantColorOverride;
  final int? tzOffsetMinutes;
  final bool deleteSourceTempAfterCommit;

  CaptureJobPayload copyWith({
    String? caption,
    String? journeyId,
    bool clearJourneyId = false,
    String? audioPath,
    bool clearAudioPath = false,
    int? unlockAt,
    bool clearUnlockAt = false,
    int? extraQuarterTurns,
    double? lat,
    double? lng,
    String? locationLabel,
  }) {
    return CaptureJobPayload(
      momentId: momentId,
      sourceTempPath: sourceTempPath,
      targetSpaceId: targetSpaceId,
      localDate: localDate,
      capturedAtUtcMs: capturedAtUtcMs,
      blobSpecJson: blobSpecJson,
      journeyId: clearJourneyId ? null : (journeyId ?? this.journeyId),
      targetChainId: targetChainId,
      isFront: isFront,
      mirrorHorizontal: mirrorHorizontal,
      zoomRatio: zoomRatio,
      flashMode: flashMode,
      fixedSensorRotationDegrees: fixedSensorRotationDegrees,
      photoQualityPixelSize: photoQualityPixelSize,
      photoQualityJpegQuality: photoQualityJpegQuality,
      filmLookKey: filmLookKey,
      saveCopyToGallery: saveCopyToGallery,
      autoGpsTag: autoGpsTag,
      relativeVideoPath: relativeVideoPath,
      audioPath: clearAudioPath ? null : (audioPath ?? this.audioPath),
      unlockAt: clearUnlockAt ? null : (unlockAt ?? this.unlockAt),
      caption: caption ?? this.caption,
      extraQuarterTurns: extraQuarterTurns ?? this.extraQuarterTurns,
      source: source,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      locationLabel: locationLabel ?? this.locationLabel,
      hideLocation: hideLocation,
      rating: rating,
      cost: cost,
      metricValue: metricValue,
      dominantColorOverride: dominantColorOverride,
      tzOffsetMinutes: tzOffsetMinutes,
      deleteSourceTempAfterCommit: deleteSourceTempAfterCommit,
    );
  }

  Map<String, dynamic> toJson() => {
        'momentId': momentId,
        'sourceTempPath': sourceTempPath,
        'targetSpaceId': targetSpaceId,
        'localDate': localDate,
        'capturedAtUtcMs': capturedAtUtcMs,
        'blobSpecJson': blobSpecJson,
        'journeyId': journeyId,
        'targetChainId': targetChainId,
        'isFront': isFront,
        'mirrorHorizontal': mirrorHorizontal,
        'zoomRatio': zoomRatio,
        'flashMode': flashMode,
        'fixedSensorRotationDegrees': fixedSensorRotationDegrees,
        'photoQualityPixelSize': photoQualityPixelSize,
        'photoQualityJpegQuality': photoQualityJpegQuality,
        'filmLookKey': filmLookKey,
        'saveCopyToGallery': saveCopyToGallery,
        'autoGpsTag': autoGpsTag,
        'relativeVideoPath': relativeVideoPath,
        'audioPath': audioPath,
        'unlockAt': unlockAt,
        'caption': caption,
        'extraQuarterTurns': extraQuarterTurns,
        'source': source,
        'lat': lat,
        'lng': lng,
        'locationLabel': locationLabel,
        'hideLocation': hideLocation,
        'rating': rating,
        'cost': cost,
        'metricValue': metricValue,
        'dominantColorOverride': dominantColorOverride,
        'tzOffsetMinutes': tzOffsetMinutes,
        'deleteSourceTempAfterCommit': deleteSourceTempAfterCommit,
      };

  static CaptureJobPayload? tryFromJson(String raw) {
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final momentId = m['momentId'] as String?;
      final sourceTempPath = m['sourceTempPath'] as String?;
      final localDate = m['localDate'] as String?;
      final capturedAtUtcMs = (m['capturedAtUtcMs'] as num?)?.toInt();
      if (momentId == null ||
          sourceTempPath == null ||
          localDate == null ||
          capturedAtUtcMs == null) {
        return null;
      }
      return CaptureJobPayload(
        momentId: momentId,
        sourceTempPath: sourceTempPath,
        targetSpaceId:
            (m['targetSpaceId'] as String?) ?? JotlookSpace.defaultSpaceId,
        localDate: localDate,
        capturedAtUtcMs: capturedAtUtcMs,
        blobSpecJson: (m['blobSpecJson'] as String?) ??
            OrganicBlobSpec.random(
              MemoryDnaEngine.stableSeedFromId(momentId),
            ).toJsonString(),
        journeyId: m['journeyId'] as String?,
        targetChainId: m['targetChainId'] as String?,
        isFront: (m['isFront'] as bool?) ?? false,
        mirrorHorizontal: (m['mirrorHorizontal'] as bool?) ?? false,
        zoomRatio: (m['zoomRatio'] as num?)?.toDouble() ?? 1.0,
        flashMode: (m['flashMode'] as String?) ?? 'off',
        fixedSensorRotationDegrees:
            (m['fixedSensorRotationDegrees'] as num?)?.toInt(),
        photoQualityPixelSize:
            (m['photoQualityPixelSize'] as num?)?.toInt() ?? 1080,
        photoQualityJpegQuality:
            (m['photoQualityJpegQuality'] as num?)?.toInt() ?? 86,
        filmLookKey: (m['filmLookKey'] as String?) ?? 'original',
        saveCopyToGallery: (m['saveCopyToGallery'] as bool?) ?? false,
        autoGpsTag: (m['autoGpsTag'] as bool?) ?? false,
        relativeVideoPath: m['relativeVideoPath'] as String?,
        audioPath: m['audioPath'] as String?,
        unlockAt: (m['unlockAt'] as num?)?.toInt(),
        caption: (m['caption'] as String?) ?? '',
        extraQuarterTurns: (m['extraQuarterTurns'] as num?)?.toInt() ?? 0,
        source: (m['source'] as String?) ?? 'camera',
        lat: (m['lat'] as num?)?.toDouble(),
        lng: (m['lng'] as num?)?.toDouble(),
        locationLabel: m['locationLabel'] as String?,
        hideLocation: (m['hideLocation'] as bool?) ?? false,
        rating: (m['rating'] as num?)?.toInt(),
        cost: (m['cost'] as num?)?.toDouble(),
        metricValue: (m['metricValue'] as num?)?.toDouble(),
        dominantColorOverride: (m['dominantColorOverride'] as num?)?.toInt(),
        tzOffsetMinutes: (m['tzOffsetMinutes'] as num?)?.toInt(),
        deleteSourceTempAfterCommit:
            (m['deleteSourceTempAfterCommit'] as bool?) ?? true,
      );
    } catch (_) {
      return null;
    }
  }
}

@immutable
class CaptureSaveRecord {
  const CaptureSaveRecord({
    required this.momentId,
    required this.status,
    required this.targetSpaceId,
    required this.localDate,
    required this.updatedAtMs,
    this.relativeThumbPath,
    this.relativeImagePath,
    this.relativeOriginalPath,
    this.errorMessage,
    this.payload,
  });

  final String momentId;
  final CaptureSaveStatus status;
  final String targetSpaceId;
  final String localDate;
  final int updatedAtMs;
  final String? relativeThumbPath;
  final String? relativeImagePath;
  final String? relativeOriginalPath;
  final String? errorMessage;
  final CaptureJobPayload? payload;
}

@immutable
class PendingRecoverySummary {
  const PendingRecoverySummary({
    required this.recoveredCount,
    required this.alreadyCommittedCleaned,
    required this.failedCount,
    required this.unrecoverableCleaned,
  });

  final int recoveredCount;
  final int alreadyCommittedCleaned;
  final int failedCount;
  final int unrecoverableCleaned;
}

/// Decoupled crash-safe capture & import persistence service (V4.0 Section A1).
///
/// Survives screen disposal, tab switching, and process interruption:
/// 1. Writes a durable `pending_writes` journal row BEFORE pixel processing.
/// 2. Pins `momentId`, `targetSpaceId`, `localDate`, `journeyId`, and capture
///    settings at tap/import time (never reads mutable current Space later).
/// 3. Maintains a single authoritative [CaptureSaveStatus] per `momentId`.
/// 4. Commits `originals/`, `images/`, `thumbs/` + SQLite atomically FIRST,
///    deletes `pending_writes`, and ONLY THEN optionally syncs to device gallery.
/// 5. Exposes idempotent [retry] (zero duplicate SQLite rows) and startup
///    [recoverPendingWrites] that preserves & recovers valid pending media even
///    after long interruptions.
class CapturePersistenceService {
  CapturePersistenceService._();
  static final CapturePersistenceService instance =
      CapturePersistenceService._();

  final ValueNotifier<Map<String, CaptureSaveRecord>> statusMap =
      ValueNotifier<Map<String, CaptureSaveRecord>>(const {});
  final ValueNotifier<CaptureSaveRecord?> latestRecord =
      ValueNotifier<CaptureSaveRecord?>(null);

  final Map<String, CaptureJobPayload> _pendingPatches = {};
  final Set<String> _cancelledIds = {};
  final Set<String> _deletedIds = {};
  Future<void> _serialQueue = Future<void>.value();

  void _emit(CaptureSaveRecord record) {
    final next = Map<String, CaptureSaveRecord>.from(statusMap.value);
    next[record.momentId] = record;
    statusMap.value = next;
    latestRecord.value = record;
  }

  CaptureSaveStatus? statusFor(String momentId) =>
      statusMap.value[momentId]?.status;

  List<CaptureSaveRecord> get failedRecords => statusMap.value.values
      .where((r) => r.status == CaptureSaveStatus.failed)
      .toList();

  void markCancelledBeforeCommit(String momentId) {
    _cancelledIds.add(momentId);
  }

  /// Marks a moment as deleted by the user so no late background save or Live
  /// clip callback can ever resurrect or overwrite the deleted record.
  void markDeleted(String momentId) {
    _deletedIds.add(momentId);
    _cancelledIds.add(momentId);
  }

  bool isMarkedDeleted(String momentId) => _deletedIds.contains(momentId);

  /// Stages an unconfirmed Capture Preview draft durably into `pending_writes`
  /// BEFORE the user taps Save so an unexpected OS process kill never loses a
  /// freshly snapped photo (Simplification Section 4 & V4 A1).
  Future<void> stageDraftPreview({
    required CaptureJobPayload payload,
    required MomentRepository momentRepo,
  }) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    _pendingPatches[payload.momentId] = payload;
    await momentRepo.upsertPendingWrite(
      PendingWriteEntry(
        momentId: payload.momentId,
        stage: 'draft_preview',
        tempPath: payload.sourceTempPath,
        payloadJson: jsonEncode(payload.toJson()),
        createdAt: nowMs,
        updatedAt: nowMs,
      ),
    );
  }

  /// Cleanly discards an unconfirmed Capture Preview draft when the user taps
  /// Retake or X (removes the `pending_writes` row and temp capture artifacts).
  Future<void> discardDraftPreview({
    required String momentId,
    required MomentRepository momentRepo,
    String? tempPhotoPath,
    String? relativeAudioPath,
    String? relativeVideoPath,
  }) async {
    _pendingPatches.remove(momentId);
    await momentRepo.deletePendingWrite(momentId);
    if (tempPhotoPath != null && tempPhotoPath.isNotEmpty) {
      try {
        final f = File(tempPhotoPath);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
    if ((relativeAudioPath != null && relativeAudioPath.isNotEmpty) ||
        (relativeVideoPath != null && relativeVideoPath.isNotEmpty)) {
      await MediaStorageService.instance.deleteMomentMedia(
        relativeImagePath: '',
        relativeThumbPath: '',
        relativeAudioPath: relativeAudioPath,
        relativeVideoPath: relativeVideoPath,
      );
    }
  }

  void patchInFlightMetadata(
    String momentId, {
    String? caption,
    String? journeyId,
    bool clearJourneyId = false,
    String? audioPath,
    bool clearAudioPath = false,
    int? unlockAt,
    bool clearUnlockAt = false,
    int? extraQuarterTurns,
  }) {
    final prev = _pendingPatches[momentId] ?? statusMap.value[momentId]?.payload;
    if (prev == null) return;
    _pendingPatches[momentId] = prev.copyWith(
      caption: caption,
      journeyId: journeyId,
      clearJourneyId: clearJourneyId,
      audioPath: audioPath,
      clearAudioPath: clearAudioPath,
      unlockAt: unlockAt,
      clearUnlockAt: clearUnlockAt,
      extraQuarterTurns: extraQuarterTurns,
    );
  }

  /// Enqueues a durable photo/LIVE capture or gallery import job off screen lifecycle.
  Future<CaptureSaveRecord> enqueueCapture({
    required CaptureJobPayload payload,
    required MomentRepository momentRepo,
    ChainFusionRepository? chainRepo,
    String? customDocsPath,
    Future<void> Function(Moment committed, String pinnedSpaceId)? onCommitted,
    Future<Journey?> Function(String? journeyId)? resolveJourney,
    Future<String?> Function(Moment committed, Journey? journey)?
        syncToDeviceGallery,
  }) async {
    final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
    _pendingPatches[payload.momentId] = payload;

    // 1. Journal durability row BEFORE background pixel processing begins!
    await momentRepo.upsertPendingWrite(
      PendingWriteEntry(
        momentId: payload.momentId,
        stage: 'staged',
        tempPath: payload.sourceTempPath,
        payloadJson: jsonEncode(payload.toJson()),
        createdAt: nowMs,
        updatedAt: nowMs,
      ),
    );

    _emit(
      CaptureSaveRecord(
        momentId: payload.momentId,
        status: CaptureSaveStatus.saving,
        targetSpaceId: payload.targetSpaceId,
        localDate: payload.localDate,
        updatedAtMs: nowMs,
        payload: payload,
      ),
    );

    final completer = Completer<CaptureSaveRecord>();
    _serialQueue = _serialQueue.then((_) async {
      final res = await _executeJob(
        initialPayload: payload,
        momentRepo: momentRepo,
        chainRepo: chainRepo,
        customDocsPath: customDocsPath,
        onCommitted: onCommitted,
        resolveJourney: resolveJourney,
        syncToDeviceGallery: syncToDeviceGallery,
      );
      completer.complete(res);
    });
    return completer.future;
  }

  /// Idempotent retry for a previously failed capture ID (never duplicates DB rows).
  Future<CaptureSaveRecord?> retryFailed({
    required String momentId,
    required MomentRepository momentRepo,
    ChainFusionRepository? chainRepo,
    String? customDocsPath,
    Future<void> Function(Moment committed, String pinnedSpaceId)? onCommitted,
    Future<Journey?> Function(String? journeyId)? resolveJourney,
    Future<String?> Function(Moment committed, Journey? journey)?
        syncToDeviceGallery,
  }) async {
    CaptureJobPayload? payload = statusMap.value[momentId]?.payload;
    if (payload == null) {
      final entries = await momentRepo.getAllPendingWrites();
      final match = entries.where((e) => e.momentId == momentId).firstOrNull;
      if (match != null) {
        payload = CaptureJobPayload.tryFromJson(match.payloadJson);
      }
    }
    if (payload == null) return null;
    return enqueueCapture(
      payload: payload,
      momentRepo: momentRepo,
      chainRepo: chainRepo,
      customDocsPath: customDocsPath,
      onCommitted: onCommitted,
      resolveJourney: resolveJourney,
      syncToDeviceGallery: syncToDeviceGallery,
    );
  }

  Future<CaptureSaveRecord> _executeJob({
    required CaptureJobPayload initialPayload,
    required MomentRepository momentRepo,
    ChainFusionRepository? chainRepo,
    String? customDocsPath,
    Future<void> Function(Moment committed, String pinnedSpaceId)? onCommitted,
    Future<Journey?> Function(String? journeyId)? resolveJourney,
    Future<String?> Function(Moment committed, Journey? journey)?
        syncToDeviceGallery,
  }) async {
    final payload = _pendingPatches.remove(initialPayload.momentId) ??
        initialPayload;
    final momentId = payload.momentId;

    if (_cancelledIds.remove(momentId)) {
      await momentRepo.deletePendingWrite(momentId);
      if (payload.relativeVideoPath != null) {
        await MediaStorageService.instance.deleteMomentMedia(
          relativeImagePath: '',
          relativeThumbPath: '',
          relativeVideoPath: payload.relativeVideoPath,
        );
      }
      if (payload.deleteSourceTempAfterCommit) {
        try {
          final f = File(payload.sourceTempPath);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
      final cancelledRec = CaptureSaveRecord(
        momentId: momentId,
        status: CaptureSaveStatus.saved,
        targetSpaceId: payload.targetSpaceId,
        localDate: payload.localDate,
        updatedAtMs: DateTime.now().toUtc().millisecondsSinceEpoch,
      );
      return cancelledRec;
    }

    try {
      // If a previous attempt already committed (or user already deleted) this ID, finish safely!
      final alreadyCommitted = await momentRepo.getById(momentId);
      if (alreadyCommitted != null) {
        await momentRepo.deletePendingWrite(momentId);
        final rec = CaptureSaveRecord(
          momentId: momentId,
          status: CaptureSaveStatus.saved,
          targetSpaceId: payload.targetSpaceId,
          localDate: alreadyCommitted.localDate,
          relativeThumbPath: alreadyCommitted.thumbPath,
          relativeImagePath: alreadyCommitted.imagePath,
          relativeOriginalPath: alreadyCommitted.originalImagePath,
          updatedAtMs: DateTime.now().toUtc().millisecondsSinceEpoch,
          payload: payload,
        );
        if (!alreadyCommitted.isDeleted) {
          _emit(rec);
        }
        return rec;
      }

      final media = await MediaStorageService.instance.processAndSaveSquarePhoto(
        sourcePath: payload.sourceTempPath,
        momentId: momentId,
        mirrorHorizontal: payload.mirrorHorizontal,
        fixedSensorRotationDegrees: payload.fixedSensorRotationDegrees,
        extraQuarterTurns: payload.extraQuarterTurns,
        targetSize: payload.photoQualityPixelSize,
        jpegQuality: payload.photoQualityJpegQuality,
        filmLook: JotlookFilmLookX.fromKey(payload.filmLookKey),
        customDocsPath: customDocsPath,
      );

      // Re-check cancellation after isolate processing
      if (_cancelledIds.remove(momentId)) {
        await momentRepo.deletePendingWrite(momentId);
        await MediaStorageService.instance.deleteMomentMedia(
          relativeImagePath: media.relativeImagePath,
          relativeThumbPath: media.relativeThumbPath,
          relativeOriginalPath: media.relativeOriginalPath,
          relativeVideoPath: payload.relativeVideoPath,
        );
        return CaptureSaveRecord(
          momentId: momentId,
          status: CaptureSaveStatus.saved,
          targetSpaceId: payload.targetSpaceId,
          localDate: payload.localDate,
          updatedAtMs: DateTime.now().toUtc().millisecondsSinceEpoch,
        );
      }

      // Apply any metadata edits made while image processing was running
      final latestPatch = _pendingPatches.remove(momentId) ?? payload;
      final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
      var moment = Moment(
        id: momentId,
        createdAt: latestPatch.capturedAtUtcMs,
        localDate: latestPatch.localDate,
        caption: latestPatch.caption,
        imagePath: media.relativeImagePath,
        thumbPath: media.relativeThumbPath,
        originalImagePath: media.relativeOriginalPath,
        journeyId: latestPatch.journeyId,
        lat: latestPatch.lat,
        lng: latestPatch.lng,
        locationLabel: latestPatch.locationLabel,
        hideLocation: latestPatch.hideLocation,
        rating: latestPatch.rating,
        cost: latestPatch.cost,
        metricValue: latestPatch.metricValue,
        isDayCover: false,
        blobSpecJson: latestPatch.blobSpecJson,
        cameraLens: latestPatch.isFront ? 'front' : 'rear',
        zoomRatio: double.parse(latestPatch.zoomRatio.toStringAsFixed(2)),
        flashMode: latestPatch.flashMode,
        audioPath: latestPatch.audioPath,
        videoPath: latestPatch.relativeVideoPath,
        unlockAt: latestPatch.unlockAt,
        dominantColor:
            latestPatch.dominantColorOverride ?? media.dominantColor,
        tzOffsetMinutes: latestPatch.tzOffsetMinutes ??
            DateTime.now().timeZoneOffset.inMinutes,
        source: latestPatch.source,
        storageState: 'committed',
        updatedAt: nowMs,
      );
      moment = moment.copyWith(
        dnaJson: moment.effectiveMemoryDna.toJsonString(),
      );

      // 2. Commit durably to private SQLite vault in the PINNED targetSpaceId FIRST!
      await momentRepo.insertMoment(
        moment,
        spaceId: latestPatch.targetSpaceId,
      );
      if (chainRepo != null &&
          latestPatch.targetChainId != null &&
          latestPatch.targetChainId!.isNotEmpty) {
        await chainRepo.addMomentToChain(
          chainId: latestPatch.targetChainId!,
          momentId: moment.id,
        );
      }

      // 3. Remove pending write journal ONLY after SQLite commit succeeds!
      await momentRepo.deletePendingWrite(momentId);

      // 4. Optional Device Gallery sync happens strictly AFTER private vault commit
      //    so gallery permission denial or I/O error NEVER loses the private photo!
      if (latestPatch.saveCopyToGallery) {
        try {
          final journey = resolveJourney != null
              ? await resolveJourney(moment.journeyId)
              : null;
          final uri = syncToDeviceGallery != null
              ? await syncToDeviceGallery(moment, journey)
              : await DeviceGallerySyncService.instance
                  .syncMomentToDeviceGallery(
                  moment: moment,
                  journey: journey,
                  saveToDeviceGallery: true,
                );
          if (uri != null && uri.isNotEmpty) {
            moment = moment.copyWith(deviceGalleryUri: uri);
            await momentRepo.updateMoment(moment);
          }
        } catch (_) {
          // Private vault save already succeeded; never fail the capture!
        }
      }

      if (onCommitted != null) {
        await onCommitted(moment, latestPatch.targetSpaceId);
      }

      // 5. Remove temporary capture file cleanly AFTER private commit succeeds
      if (latestPatch.deleteSourceTempAfterCommit &&
          latestPatch.sourceTempPath.isNotEmpty) {
        try {
          final f = File(latestPatch.sourceTempPath);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }

      final okRecord = CaptureSaveRecord(
        momentId: momentId,
        status: CaptureSaveStatus.saved,
        targetSpaceId: latestPatch.targetSpaceId,
        localDate: moment.localDate,
        relativeThumbPath: media.relativeThumbPath,
        relativeImagePath: media.relativeImagePath,
        relativeOriginalPath: media.relativeOriginalPath,
        updatedAtMs: DateTime.now().toUtc().millisecondsSinceEpoch,
        payload: latestPatch,
      );
      _emit(okRecord);
      return okRecord;
    } catch (e) {
      // NEVER swallow errors silently! Keep pending_writes row & temp file intact
      // so user can retry or app restart can recover it!
      final failMs = DateTime.now().toUtc().millisecondsSinceEpoch;
      try {
        await momentRepo.upsertPendingWrite(
          PendingWriteEntry(
            momentId: momentId,
            stage: 'failed',
            tempPath: payload.sourceTempPath,
            payloadJson: jsonEncode(payload.toJson()),
            createdAt: payload.capturedAtUtcMs,
            updatedAt: failMs,
          ),
        );
      } catch (_) {}
      final failRecord = CaptureSaveRecord(
        momentId: momentId,
        status: CaptureSaveStatus.failed,
        targetSpaceId: payload.targetSpaceId,
        localDate: payload.localDate,
        errorMessage: '$e',
        updatedAtMs: failMs,
        payload: payload,
      );
      _emit(failRecord);
      return failRecord;
    }
  }

  /// Startup recovery invoked from `main.dart` (V4.0 Section A1):
  /// - Preserves & RECOVERS any pending capture whose source temp file still
  ///   exists on disk — even if older than 10 minutes!
  /// - Cleans journal rows already present in `moments`.
  /// - Only removes a journal row when its source media is genuinely missing
  ///   and cannot be recovered.
  Future<PendingRecoverySummary> recoverPendingWrites({
    required MomentRepository momentRepo,
    ChainFusionRepository? chainRepo,
    String? customDocsPath,
    Future<void> Function(Moment committed, String pinnedSpaceId)? onCommitted,
  }) async {
    var recovered = 0;
    var alreadyCommitted = 0;
    var failed = 0;
    var unrecoverable = 0;

    final entries = await momentRepo.getAllPendingWrites();
    for (final entry in entries) {
      final existing = await momentRepo.getById(entry.momentId);
      if (existing != null) {
        await momentRepo.deletePendingWrite(entry.momentId);
        alreadyCommitted++;
        continue;
      }

      final payload = CaptureJobPayload.tryFromJson(entry.payloadJson);
      final srcPath = payload?.sourceTempPath ?? entry.tempPath ?? '';
      final hasSourceFile = srcPath.isNotEmpty && File(srcPath).existsSync();

      if (payload != null && hasSourceFile) {
        final rec = await enqueueCapture(
          payload: payload,
          momentRepo: momentRepo,
          chainRepo: chainRepo,
          customDocsPath: customDocsPath,
          onCommitted: onCommitted,
        );
        if (rec.status == CaptureSaveStatus.saved) {
          recovered++;
        } else {
          failed++;
        }
      } else {
        // Source temp file no longer exists on disk — unrecoverable journal entry
        await momentRepo.deletePendingWrite(entry.momentId);
        unrecoverable++;
      }
    }

    return PendingRecoverySummary(
      recoveredCount: recovered,
      alreadyCommittedCleaned: alreadyCommitted,
      failedCount: failed,
      unrecoverableCleaned: unrecoverable,
    );
  }

  /// Clears in-memory status cache (useful for clean test isolation).
  @visibleForTesting
  void resetForTest() {
    statusMap.value = const {};
    latestRecord.value = null;
    _pendingPatches.clear();
    _cancelledIds.clear();
    _deletedIds.clear();
  }
}
