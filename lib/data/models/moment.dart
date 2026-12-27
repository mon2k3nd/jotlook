import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/dna/memory_dna_engine.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/organic_blob.dart';

/// Five optional, non-intrusive emotional tones with unified Lucide icons
/// and localized Vietnamese/English labels (never uses raw emoji!).
enum MomentMood {
  calm(1, 'Bình yên', 'Calm', LucideIcons.wind),
  radiant(2, 'Rực rỡ', 'Radiant', LucideIcons.sun),
  grateful(3, 'Biết ơn', 'Grateful', LucideIcons.sparkles),
  quiet(4, 'Trầm lắng', 'Quiet', LucideIcons.moon),
  tender(5, 'Ấm áp', 'Tender', LucideIcons.heart);

  const MomentMood(this.level, this.viLabel, this.enLabel, this.icon);

  final int level;
  final String viLabel;
  final String enLabel;
  final IconData icon;

  String label(bool isVi) => isVi ? viLabel : enLabel;

  static MomentMood? fromLevel(int? level) {
    if (level == null) return null;
    for (final m in MomentMood.values) {
      if (m.level == level) return m;
    }
    return null;
  }
}

class Moment {
  const Moment({
    required this.id,
    required this.createdAt,
    required this.localDate,
    required this.caption,
    required this.imagePath,
    required this.thumbPath,
    this.originalImagePath,
    this.moodId,
    this.journeyId,
    this.lat,
    this.lng,
    this.locationLabel,
    this.hideLocation = false,
    this.rating,
    this.cost,
    this.metricValue,
    this.isDayCover = false,
    this.blobSpecJson,
    this.cameraLens,
    this.zoomRatio,
    this.flashMode,
    this.deviceGalleryUri,
    this.audioPath,
    this.videoPath,
    this.unlockAt,
    this.dominantColor,
    this.deletedAt,
    this.isFavorite = false,
    this.moodLevel,
    this.tzOffsetMinutes,
    this.source = 'camera',
    this.storageState = 'committed',
    this.focalX = 0.5,
    this.focalY = 0.5,
    this.hideFromMemories = false,
    this.dnaJson,
    this.audioRms,
    this.audioCentroid,
    this.blurScore,
    this.perceptualHash,
    this.ocrText,
    required this.updatedAt,
  });

  final String id;
  final int createdAt;
  final String localDate;
  final String caption;
  final String imagePath;
  final String thumbPath;

  /// Optional relative path (`originals/<id>.jpg`) to the uncropped full-frame
  /// master photo (Schema v8+). `null` for legacy square-only records — NEVER
  /// falsely claim an uncropped original exists when `originalImagePath == null`.
  final String? originalImagePath;
  final MoodThemeId? moodId;
  final String? journeyId;
  final double? lat;
  final double? lng;
  final String? locationLabel;
  final bool hideLocation;
  final int? rating;
  final double? cost;
  final double? metricValue;
  final bool isDayCover;

  /// Exact serialized [OrganicBlobSpec] captured at shutter release.
  final String? blobSpecJson;

  /// Real capture telemetry ('rear' | 'front', zoom e.g. 1.0, flash 'off'|'auto'|'always').
  final String? cameraLens;
  final double? zoomRatio;
  final String? flashMode;

  /// Content URI / file reference of the device-saved copy in Pictures/Jotlook/.
  final String? deviceGalleryUri;

  /// Optional relative path (`audio/<id>.m4a`) to a 4–5s ambient sound bite.
  final String? audioPath;

  /// Optional relative path (`videos/<id>.mp4`) to a 3s living motion clip.
  final String? videoPath;

  /// Optional UTC epoch ms when a Time-Locked memory unlocks (`null` = unlocked).
  final int? unlockAt;

  /// Perceptual dominant ARGB color (`0xFFRRGGBB`) extracted from the real photo.
  final int? dominantColor;

  /// Soft-delete timestamp (UTC epoch ms) for 30-day Trash retention (`null` = active).
  final int? deletedAt;

  /// User favorite mark.
  final bool isFavorite;

  /// Optional 1..5 emotional tone ([MomentMood]).
  final int? moodLevel;

  /// Original capture timezone offset in minutes (preserves wall-clock intent).
  final int? tzOffsetMinutes;

  /// Origin of moment (`'camera' | 'import' | 'backup'`).
  final String source;

  /// Durability commit stage (`'staged' | 'committed'`).
  final String storageState;

  /// Non-destructive crop focal point (`0.0..1.0`).
  final double focalX;
  final double focalY;

  /// Excludes sensitive moments from On This Day and Memory Roulette surfaces.
  final bool hideFromMemories;

  /// V2 Memory DNA JSON (deterministic shape, palette & motion profile).
  final String? dnaJson;
  final double? audioRms;
  final double? audioCentroid;
  final double? blurScore;
  final String? perceptualHash;
  final String? ocrText;

  final int updatedAt;

  bool get isDeleted => deletedAt != null;

  MomentMood? get mood => MomentMood.fromLevel(moodLevel);

  bool get hasVisibleCoordinates =>
      !hideLocation && lat != null && lng != null;

  bool get hasAudio => audioPath != null && audioPath!.trim().isNotEmpty;

  bool get hasVideo => videoPath != null && videoPath!.trim().isNotEmpty;

  bool get hasUncroppedOriginal =>
      originalImagePath != null && originalImagePath!.trim().isNotEmpty;

  /// True for ANY Time Capsule that has not yet been unsealed by the user
  /// (both future-locked AND ready-to-unseal), preventing spoilers across
  /// Widgets, Map, Recap, and Gallery until the user performs the unseal ritual!
  bool get isSealed => unlockAt != null;

  /// True while a Time-Locked memory is sealed until a future date.
  bool get isTimeLocked =>
      unlockAt != null &&
      unlockAt! > DateTime.now().toUtc().millisecondsSinceEpoch;

  /// True if this memory was sealed for the future and its unlock date has arrived.
  bool get isReadyToUnseal =>
      unlockAt != null &&
      unlockAt! <= DateTime.now().toUtc().millisecondsSinceEpoch;

  DateTime? get unlockDateTime => unlockAt == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(unlockAt!, isUtc: true).toLocal();

  DateTime get createdDateTime =>
      DateTime.fromMillisecondsSinceEpoch(createdAt, isUtc: true).toLocal();

  /// Returns remaining whole days before automatic 30-day trash purge.
  int trashDaysRemaining({
    DateTime? now,
    Duration retention = const Duration(days: 30),
  }) {
    if (deletedAt == null) return retention.inDays;
    final refMs = (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
    final expireMs = deletedAt! + retention.inMilliseconds;
    final remMs = expireMs - refMs;
    if (remMs <= 0) return 0;
    return (remMs / Duration.millisecondsPerDay).ceil();
  }

  /// Returns the exact organic shape used when capturing this moment (or a
  /// deterministic organic shape derived from [id] for legacy/imported photos).
  OrganicBlobSpec get effectiveBlobSpec =>
      OrganicBlobSpec.fromJsonString(blobSpecJson) ??
      OrganicBlobSpec.random(MemoryDnaEngine.stableSeedFromId(id));

  /// Returns stored [MemoryDna] verbatim if present, or derives a stable
  /// deterministic [MemoryDna] anchored to [effectiveBlobSpec] so legacy
  /// memories NEVER change silhouette across restarts or updates (T22).
  MemoryDna get effectiveMemoryDna =>
      MemoryDna.fromJsonString(dnaJson) ??
      MemoryDnaEngine.generate(
        stableMemoryId: id,
        captureTimestampUtcMs: createdAt,
        dominantColor: dominantColor,
        audioRms: audioRms,
        audioSpectralCentroid: audioCentroid,
        motionIntensity: hasVideo ? 0.55 : 0.0,
        userMoodLevel: moodLevel,
        focalX: focalX,
        focalY: focalY,
        frozenBaseBlob: effectiveBlobSpec,
      );

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'created_at': createdAt,
      'local_date': localDate,
      'caption': caption,
      'image_path': imagePath,
      'thumb_path': thumbPath,
      'original_image_path': originalImagePath,
      'mood_id': moodId?.key,
      'journey_id': journeyId,
      'lat': lat,
      'lng': lng,
      'location_label': locationLabel,
      'hide_location': hideLocation ? 1 : 0,
      'rating': rating,
      'cost': cost,
      'metric_value': metricValue,
      'is_day_cover': isDayCover ? 1 : 0,
      'blob_spec_json': blobSpecJson,
      'camera_lens': cameraLens,
      'zoom_ratio': zoomRatio,
      'flash_mode': flashMode,
      'device_gallery_uri': deviceGalleryUri,
      'audio_path': audioPath,
      'video_path': videoPath,
      'unlock_at': unlockAt,
      'dominant_color': dominantColor,
      'deleted_at': deletedAt,
      'is_favorite': isFavorite ? 1 : 0,
      'mood_level': moodLevel,
      'tz_offset_minutes': tzOffsetMinutes,
      'source': source,
      'storage_state': storageState,
      'focal_x': focalX,
      'focal_y': focalY,
      'hide_from_memories': hideFromMemories ? 1 : 0,
      'dna_json': dnaJson,
      'audio_rms': audioRms,
      'audio_centroid': audioCentroid,
      'blur_score': blurScore,
      'perceptual_hash': perceptualHash,
      'ocr_text': ocrText,
      'updated_at': updatedAt,
    };
  }

  factory Moment.fromMap(Map<String, dynamic> map) {
    return Moment(
      id: map['id'] as String,
      createdAt: (map['created_at'] as num).toInt(),
      localDate: map['local_date'] as String,
      caption: (map['caption'] as String?) ?? '',
      imagePath: map['image_path'] as String,
      thumbPath: map['thumb_path'] as String,
      originalImagePath: map['original_image_path'] as String?,
      moodId: MoodThemeIdX.fromNullableKey(map['mood_id'] as String?),
      journeyId: map['journey_id'] as String?,
      lat: (map['lat'] as num?)?.toDouble(),
      lng: (map['lng'] as num?)?.toDouble(),
      locationLabel: map['location_label'] as String?,
      hideLocation: ((map['hide_location'] as num?)?.toInt() ?? 0) == 1,
      rating: (map['rating'] as num?)?.toInt(),
      cost: (map['cost'] as num?)?.toDouble(),
      metricValue: (map['metric_value'] as num?)?.toDouble(),
      isDayCover: ((map['is_day_cover'] as num?)?.toInt() ?? 0) == 1,
      blobSpecJson: map['blob_spec_json'] as String?,
      cameraLens: map['camera_lens'] as String?,
      zoomRatio: (map['zoom_ratio'] as num?)?.toDouble(),
      flashMode: map['flash_mode'] as String?,
      deviceGalleryUri: map['device_gallery_uri'] as String?,
      audioPath: map['audio_path'] as String?,
      videoPath: map['video_path'] as String?,
      unlockAt: (map['unlock_at'] as num?)?.toInt(),
      dominantColor: (map['dominant_color'] as num?)?.toInt(),
      deletedAt: (map['deleted_at'] as num?)?.toInt(),
      isFavorite: ((map['is_favorite'] as num?)?.toInt() ?? 0) == 1,
      moodLevel: (map['mood_level'] as num?)?.toInt(),
      tzOffsetMinutes: (map['tz_offset_minutes'] as num?)?.toInt(),
      source: (map['source'] as String?) ?? 'camera',
      storageState: (map['storage_state'] as String?) ?? 'committed',
      focalX: ((map['focal_x'] as num?)?.toDouble() ?? 0.5).clamp(0.0, 1.0),
      focalY: ((map['focal_y'] as num?)?.toDouble() ?? 0.5).clamp(0.0, 1.0),
      hideFromMemories:
          ((map['hide_from_memories'] as num?)?.toInt() ?? 0) == 1,
      dnaJson: map['dna_json'] as String?,
      audioRms: (map['audio_rms'] as num?)?.toDouble(),
      audioCentroid: (map['audio_centroid'] as num?)?.toDouble(),
      blurScore: (map['blur_score'] as num?)?.toDouble(),
      perceptualHash: map['perceptual_hash'] as String?,
      ocrText: map['ocr_text'] as String?,
      updatedAt: (map['updated_at'] as num).toInt(),
    );
  }

  Moment copyWith({
    String? id,
    int? createdAt,
    String? localDate,
    String? caption,
    String? imagePath,
    String? thumbPath,
    String? originalImagePath,
    bool clearOriginalImagePath = false,
    MoodThemeId? moodId,
    bool clearMood = false,
    String? journeyId,
    bool clearJourney = false,
    double? lat,
    double? lng,
    String? locationLabel,
    bool clearLocationLabel = false,
    bool clearLocation = false,
    bool? hideLocation,
    int? rating,
    bool clearRating = false,
    double? cost,
    bool clearCost = false,
    double? metricValue,
    bool clearMetric = false,
    bool? isDayCover,
    String? blobSpecJson,
    String? cameraLens,
    double? zoomRatio,
    String? flashMode,
    String? deviceGalleryUri,
    bool clearDeviceGalleryUri = false,
    String? audioPath,
    bool clearAudio = false,
    String? videoPath,
    bool clearVideo = false,
    int? unlockAt,
    bool clearUnlockAt = false,
    int? dominantColor,
    int? deletedAt,
    bool clearDeletedAt = false,
    bool? isFavorite,
    int? moodLevel,
    bool clearMoodLevel = false,
    int? tzOffsetMinutes,
    String? source,
    String? storageState,
    double? focalX,
    double? focalY,
    bool? hideFromMemories,
    String? dnaJson,
    double? audioRms,
    double? audioCentroid,
    double? blurScore,
    String? perceptualHash,
    String? ocrText,
    bool clearOcrText = false,
    int? updatedAt,
  }) {
    return Moment(
      id: id ?? this.id,
      createdAt: createdAt ?? this.createdAt,
      localDate: localDate ?? this.localDate,
      caption: caption ?? this.caption,
      imagePath: imagePath ?? this.imagePath,
      thumbPath: thumbPath ?? this.thumbPath,
      originalImagePath: clearOriginalImagePath
          ? null
          : (originalImagePath ?? this.originalImagePath),
      moodId: clearMood ? null : (moodId ?? this.moodId),
      journeyId: clearJourney ? null : (journeyId ?? this.journeyId),
      lat: clearLocation ? null : (lat ?? this.lat),
      lng: clearLocation ? null : (lng ?? this.lng),
      locationLabel: (clearLocation || clearLocationLabel)
          ? null
          : (locationLabel ?? this.locationLabel),
      hideLocation: hideLocation ?? this.hideLocation,
      rating: clearRating ? null : (rating ?? this.rating),
      cost: clearCost ? null : (cost ?? this.cost),
      metricValue: clearMetric ? null : (metricValue ?? this.metricValue),
      isDayCover: isDayCover ?? this.isDayCover,
      blobSpecJson: blobSpecJson ?? this.blobSpecJson,
      cameraLens: cameraLens ?? this.cameraLens,
      zoomRatio: zoomRatio ?? this.zoomRatio,
      flashMode: flashMode ?? this.flashMode,
      deviceGalleryUri: clearDeviceGalleryUri
          ? null
          : (deviceGalleryUri ?? this.deviceGalleryUri),
      audioPath: clearAudio ? null : (audioPath ?? this.audioPath),
      videoPath: clearVideo ? null : (videoPath ?? this.videoPath),
      unlockAt: clearUnlockAt ? null : (unlockAt ?? this.unlockAt),
      dominantColor: dominantColor ?? this.dominantColor,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      isFavorite: isFavorite ?? this.isFavorite,
      moodLevel: clearMoodLevel ? null : (moodLevel ?? this.moodLevel),
      tzOffsetMinutes: tzOffsetMinutes ?? this.tzOffsetMinutes,
      source: source ?? this.source,
      storageState: storageState ?? this.storageState,
      focalX: focalX ?? this.focalX,
      focalY: focalY ?? this.focalY,
      hideFromMemories: hideFromMemories ?? this.hideFromMemories,
      dnaJson: dnaJson ?? this.dnaJson,
      audioRms: audioRms ?? this.audioRms,
      audioCentroid: audioCentroid ?? this.audioCentroid,
      blurScore: blurScore ?? this.blurScore,
      perceptualHash: perceptualHash ?? this.perceptualHash,
      ocrText: clearOcrText ? null : (ocrText ?? this.ocrText),
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
