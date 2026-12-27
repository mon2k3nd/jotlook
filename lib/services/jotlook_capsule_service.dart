import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart' as crypto_hash;
import 'package:cryptography/cryptography.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../core/security/memory_access_policy.dart';
import '../core/utils/jotlook_jpeg_metadata.dart';
import '../core/utils/mp4_audio_sanitizer.dart';
import '../data/models/jotlook_space.dart';
import '../data/models/moment.dart';
import 'media_storage_service.dart';

/// Controls how [JotlookCapsuleService.exportCapsule] handles an MP4 video
/// whose embedded audio track cannot be safely stripped when
/// `redaction.includeAudio == false`.
enum CapsuleUnsupportedVideoPolicy {
  /// Default-deny: refuse export and throw [CapsuleUnsupportedVideoAudioException].
  block,

  /// Drop the unstrippable video clip and export only the moment's static photo.
  fallbackToStaticImage,
}

class CapsuleMissingMediaException implements Exception {
  const CapsuleMissingMediaException(this.missingPaths);

  final List<String> missingPaths;

  @override
  String toString() =>
      'CapsuleMissingMediaException: Missing required media files: ${missingPaths.join(', ')}';
}

class CapsuleUnsupportedVideoAudioException implements Exception {
  const CapsuleUnsupportedVideoAudioException({
    required this.momentIds,
    required this.reason,
  });

  final List<String> momentIds;
  final String reason;

  @override
  String toString() =>
      'CapsuleUnsupportedVideoAudioException(${momentIds.join(', ')}): $reason';
}

@immutable
class JotlookCapsuleManifest {
  const JotlookCapsuleManifest({
    required this.formatVersion,
    required this.capsuleId,
    required this.createdAtUtc,
    required this.title,
    required this.description,
    required this.momentCount,
    required this.encrypted,
    required this.gpsStripped,
    required this.checksums,
    this.openingDateUtc,
  });

  static const int currentFormatVersion = 1;

  final int formatVersion;
  final String capsuleId;
  final String createdAtUtc;
  final String title;
  final String description;
  final int momentCount;
  final bool encrypted;
  final bool gpsStripped;
  final Map<String, String> checksums;
  final String? openingDateUtc;

  Map<String, dynamic> toJson() => {
        'formatVersion': formatVersion,
        'capsuleId': capsuleId,
        'createdAtUtc': createdAtUtc,
        'title': title,
        'description': description,
        'momentCount': momentCount,
        'encrypted': encrypted,
        'gpsStripped': gpsStripped,
        'openingDateUtc': openingDateUtc,
        'checksums': checksums,
      };

  factory JotlookCapsuleManifest.fromJson(Map<String, dynamic> json) {
    final raw = (json['checksums'] as Map<String, dynamic>?) ?? {};
    return JotlookCapsuleManifest(
      formatVersion: (json['formatVersion'] as num?)?.toInt() ?? 1,
      capsuleId: (json['capsuleId'] as String?) ?? '',
      createdAtUtc: (json['createdAtUtc'] as String?) ?? '',
      title: (json['title'] as String?) ?? 'Jotlook Capsule',
      description: (json['description'] as String?) ?? '',
      momentCount: (json['momentCount'] as num?)?.toInt() ?? 0,
      encrypted: (json['encrypted'] as bool?) ?? false,
      gpsStripped: (json['gpsStripped'] as bool?) ?? true,
      openingDateUtc: json['openingDateUtc'] as String?,
      checksums: raw.map((k, v) => MapEntry(k, v.toString())),
    );
  }
}

@immutable
class CapsulePreviewResult {
  const CapsulePreviewResult({
    required this.valid,
    this.manifest,
    this.moments = const [],
    this.duplicateMomentIds = const {},
    this.errorMessage,
  });

  final bool valid;
  final JotlookCapsuleManifest? manifest;
  final List<Moment> moments;
  final Set<String> duplicateMomentIds;
  final String? errorMessage;
}

@immutable
class CapsuleImportResult {
  const CapsuleImportResult({
    required this.success,
    required this.importedCount,
    required this.skippedDuplicates,
    this.capsuleTitle,
    this.errorMessage,
  });

  final bool success;
  final int importedCount;
  final int skippedDuplicates;
  final String? capsuleTitle;
  final String? errorMessage;
}

/// Cross-platform selective offline sharing format `.jotlook` (V2 Section 13, T30 & T31).
///
/// Strictly separated from `.jlbak` Full Backup:
/// - Strips GPS, EXIF location, PIN/secrets, DB config, and sealed/trashed
///   memories by default.
/// - Preserves Memory DNA, selected captions, images, audio & LIVE video across
///   Android <-> iOS without any backend or cloud hosting link.
/// - Supports optional authenticated AES-GCM-256 + PBKDF2 password protection
///   (`JLCAP001`) OR explicit plaintext sharing mode.
class JotlookCapsuleService {
  JotlookCapsuleService._();
  static final JotlookCapsuleService instance = JotlookCapsuleService._();

  static final Uint8List _encMagic = Uint8List.fromList(utf8.encode('JLCAP001'));
  static const int _kdfIterations = 100000;
  static const int _maxEntries = 10000;
  static const int _maxBytes = 2 * 1024 * 1024 * 1024; // 2 GB safety guard

  static bool isEncryptedCapsuleFile(String filePath) {
    try {
      final raf = File(filePath).openSync(mode: FileMode.read);
      try {
        final head = raf.readSync(8);
        if (head.length < 8) return false;
        for (var i = 0; i < 8; i++) {
          if (head[i] != _encMagic[i]) return false;
        }
        return true;
      } finally {
        raf.closeSync();
      }
    } catch (_) {
      return false;
    }
  }

  /// Exports selected unlocked moments into a portable `.jotlook` Capsule file.
  ///
  /// Privacy & integrity invariants (V4.0 Section A3):
  /// - When `redaction.includeAudio == false`, strips BOTH separate `.m4a`
  ///   recordings AND embedded MP4 `'soun'` audio tracks (zeroing sample bytes
  ///   inside `mdat` on an isolated copy — NEVER mutating source files!).
  /// - If an MP4 cannot be stripped safely, follows [unsupportedVideoPolicy]
  ///   (default [CapsuleUnsupportedVideoPolicy.block] or explicit user-approved
  ///   [CapsuleUnsupportedVideoPolicy.fallbackToStaticImage]).
  /// - NEVER silently skips missing required media files — throws
  ///   [CapsuleMissingMediaException] instead.
  Future<File> exportCapsule({
    required String title,
    String description = '',
    required List<Moment> selectedMoments,
    required MemoryAccessContext accessContext,
    ShareRedactionOptions redaction = const ShareRedactionOptions(),
    CapsuleUnsupportedVideoPolicy unsupportedVideoPolicy =
        CapsuleUnsupportedVideoPolicy.block,
    String? password,
    DateTime? optionalOpeningDateUtc,
    String? customDocsPath,
    String? customOutputPath,
    String? customTempPath,
  }) async {
    if (password != null && password.isNotEmpty && password.length < 6) {
      throw ArgumentError('Capsule password must be at least 6 characters.');
    }

    // Filter strictly through central default-deny Access Policy & redaction.
    // Clear `originalImagePath` because capsule exports redacted display media.
    final sanitized = selectedMoments
        .where((m) => MemoryAccessPolicy.canExportPlaintextMedia(m, accessContext))
        .map(
          (m) => MemoryAccessPolicy.redactForShare(m, options: redaction)
              .copyWith(clearOriginalImagePath: true),
        )
        .toList();
    if (sanitized.isEmpty) {
      throw StateError('No eligible unlocked memories selected for capsule.');
    }

    final docsPath =
        customDocsPath ?? (await MediaStorageService.instance.getDocsDir()).path;
    final tempRoot = customTempPath ?? (await getTemporaryDirectory()).path;
    final safeSlug = title
        .replaceAll(RegExp(r'[^A-Za-z0-9_\-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    final outPath = customOutputPath ??
        p.join(
          tempRoot,
          '${safeSlug.isEmpty ? 'Jotlook_Capsule' : safeSlug}.jotlook',
        );

    final capsuleId = const Uuid().v4();
    final resolvedTitle =
        title.trim().isEmpty ? 'Jotlook Capsule' : title.trim();
    final resolvedDesc = description.trim();
    final openingIso = optionalOpeningDateUtc?.toUtc().toIso8601String();
    final stripExif = !redaction.includeLocation;
    final includeAudio = redaction.includeAudio;
    final fallbackStatic =
        unsupportedVideoPolicy == CapsuleUnsupportedVideoPolicy.fallbackToStaticImage;

    // Pre-validate required media existence & MP4 audio stripping off the UI thread.
    // Return structured error tags from Isolate so typed exceptions propagate cleanly!
    final sanitizedMaps = sanitized.map((m) => m.toMap()).toList();
    final outcome = await Isolate.run<Map<String, dynamic>>(() async {
      final missing = <String>[];
      final unstrippableIds = <String>[];
      String? unstrippableReason;

      // Prepared sanitized payload bytes per archive relative path
      final preparedMedia = <String, Uint8List>{};
      final adjustedMaps = <Map<String, dynamic>>[];

      File resolveDisk(String rel) =>
          File(p.joinAll([docsPath, ...rel.split('/')]));

      for (final rawMap in sanitizedMaps) {
        final mMap = Map<String, dynamic>.from(rawMap);
        final momentId = mMap['id'] as String;
        final imgRel = (mMap['image_path'] as String?)?.trim() ?? '';
        final thumbRel = (mMap['thumb_path'] as String?)?.trim() ?? '';
        final audioRel = includeAudio
            ? ((mMap['audio_path'] as String?)?.trim() ?? '')
            : '';
        final videoRel = (mMap['video_path'] as String?)?.trim() ?? '';

        if (imgRel.isEmpty || !resolveDisk(imgRel).existsSync()) {
          missing.add(imgRel.isEmpty ? 'image($momentId)' : imgRel);
        }
        if (thumbRel.isEmpty || !resolveDisk(thumbRel).existsSync()) {
          missing.add(thumbRel.isEmpty ? 'thumb($momentId)' : thumbRel);
        }
        if (audioRel.isNotEmpty && !resolveDisk(audioRel).existsSync()) {
          missing.add(audioRel);
        }
        if (videoRel.isNotEmpty && !resolveDisk(videoRel).existsSync()) {
          missing.add(videoRel);
        }

        if (missing.isNotEmpty) {
          adjustedMaps.add(mMap);
          continue;
        }

        for (final rel in [imgRel, thumbRel]) {
          if (preparedMedia.containsKey(rel)) continue;
          var bytes = resolveDisk(rel).readAsBytesSync();
          final lower = rel.toLowerCase();
          if (stripExif && (lower.endsWith('.jpg') || lower.endsWith('.jpeg'))) {
            bytes = JotlookJpegMetadataCodec.stripAllMetadata(bytes);
          }
          preparedMedia[rel] = bytes;
        }

        if (audioRel.isNotEmpty && !preparedMedia.containsKey(audioRel)) {
          preparedMedia[audioRel] = resolveDisk(audioRel).readAsBytesSync();
        }

        if (videoRel.isNotEmpty) {
          final rawVid = resolveDisk(videoRel).readAsBytesSync();
          if (includeAudio) {
            preparedMedia[videoRel] = rawVid;
          } else {
            final stripped = Mp4AudioSanitizer.stripAudioTracks(rawVid);
            if (stripped.supported && stripped.sanitizedBytes != null) {
              preparedMedia[videoRel] = stripped.sanitizedBytes!;
            } else if (fallbackStatic) {
              // User explicitly chose static cover photo fallback instead of audio-bearing clip
              mMap['video_path'] = null;
            } else {
              unstrippableIds.add(momentId);
              unstrippableReason ??= stripped.reason ??
                  'Video audio track could not be stripped safely.';
            }
          }
        }

        adjustedMaps.add(mMap);
      }

      if (missing.isNotEmpty) {
        return {'error': 'missing', 'paths': missing};
      }
      if (unstrippableIds.isNotEmpty) {
        return {
          'error': 'unstrippable_video',
          'ids': unstrippableIds,
          'reason': unstrippableReason ?? 'Unsupported MP4 audio track.',
        };
      }

      final checksums = <String, String>{};
      final archive = Archive();

      final recordsJson = utf8.encode(
        jsonEncode({
          'formatVersion': JotlookCapsuleManifest.currentFormatVersion,
          'capsuleId': capsuleId,
          'moments': adjustedMaps,
        }),
      );
      checksums['capsule_records.json'] =
          crypto_hash.sha256.convert(recordsJson).toString();
      archive.addFile(
        ArchiveFile('capsule_records.json', recordsJson.length, recordsJson),
      );

      for (final entry in preparedMedia.entries) {
        checksums[entry.key] =
            crypto_hash.sha256.convert(entry.value).toString();
        archive.addFile(
          ArchiveFile(entry.key, entry.value.length, entry.value),
        );
      }

      final manifest = JotlookCapsuleManifest(
        formatVersion: JotlookCapsuleManifest.currentFormatVersion,
        capsuleId: capsuleId,
        createdAtUtc: DateTime.now().toUtc().toIso8601String(),
        title: resolvedTitle,
        description: resolvedDesc,
        momentCount: adjustedMaps.length,
        encrypted: password != null && password.isNotEmpty,
        gpsStripped: stripExif,
        openingDateUtc: openingIso,
        checksums: checksums,
      );
      final manifestBytes = utf8.encode(jsonEncode(manifest.toJson()));
      archive.addFile(
        ArchiveFile(
          'capsule_manifest.json',
          manifestBytes.length,
          manifestBytes,
        ),
      );

      final rawZip = Uint8List.fromList(ZipEncoder().encode(archive));

      if (password != null && password.isNotEmpty) {
        final rng = Random.secure();
        final salt =
            Uint8List.fromList(List.generate(16, (_) => rng.nextInt(256)));
        final nonce =
            Uint8List.fromList(List.generate(12, (_) => rng.nextInt(256)));
        final kdf = Pbkdf2(
          macAlgorithm: Hmac.sha256(),
          iterations: _kdfIterations,
          bits: 256,
        );
        final key = await kdf.deriveKey(
          secretKey: SecretKey(utf8.encode(password)),
          nonce: salt,
        );
        final box = await AesGcm.with256bits().encrypt(
          rawZip,
          secretKey: key,
          nonce: nonce,
        );
        final outBytes = BytesBuilder(copy: false)
          ..add(_encMagic)
          ..add(salt)
          ..add(nonce)
          ..add(box.mac.bytes)
          ..add(box.cipherText);
        MediaStorageService.writeFileAtomicallySync(outPath, outBytes.toBytes());
      } else {
        MediaStorageService.writeFileAtomicallySync(outPath, rawZip);
      }
      return {'ok': true};
    });

    if (outcome['error'] == 'missing') {
      throw CapsuleMissingMediaException(
        ((outcome['paths'] as List<dynamic>?) ?? const [])
            .map((e) => e.toString())
            .toList(),
      );
    }
    if (outcome['error'] == 'unstrippable_video') {
      throw CapsuleUnsupportedVideoAudioException(
        momentIds: ((outcome['ids'] as List<dynamic>?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        reason: (outcome['reason'] as String?) ?? 'Unsupported MP4 audio track.',
      );
    }

    return File(outPath);
  }

  Future<Uint8List> _readAndDecryptZipBytes({
    required String filePath,
    String? password,
  }) async {
    final encrypted = isEncryptedCapsuleFile(filePath);
    if (encrypted && (password == null || password.isEmpty)) {
      throw const FormatException('Password required to open encrypted capsule.');
    }
    return Isolate.run(() async {
      final raw = File(filePath).readAsBytesSync();
      if (!encrypted) return raw;
      const headerLen = 8 + 16 + 12 + 16;
      if (raw.length <= headerLen) {
        throw const FormatException('Corrupt encrypted capsule header.');
      }
      final salt = raw.sublist(8, 24);
      final nonce = raw.sublist(24, 36);
      final mac = raw.sublist(36, 52);
      final cipherText = raw.sublist(52);
      final kdf = Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: _kdfIterations,
        bits: 256,
      );
      final key = await kdf.deriveKey(
        secretKey: SecretKey(utf8.encode(password!)),
        nonce: salt,
      );
      try {
        final plain = await AesGcm.with256bits().decrypt(
          SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
          secretKey: key,
        );
        return Uint8List.fromList(plain);
      } on SecretBoxAuthenticationError {
        throw const FormatException(
          'Incorrect capsule password or tampered file.',
        );
      }
    });
  }

  static bool _isSafeArchiveRelativePath(String name) {
    final normalized = name.replaceAll('\\', '/');
    if (normalized.isEmpty ||
        normalized.startsWith('/') ||
        normalized.contains('..') ||
        normalized.contains(':')) {
      return false;
    }
    final canonical = p.posix.normalize(normalized);
    return !canonical.startsWith('/') && !canonical.startsWith('..');
  }

  /// Validates and previews a `.jotlook` Capsule BEFORE importing anything.
  Future<CapsulePreviewResult> previewCapsule({
    required String filePath,
    required Database db,
    String? password,
  }) async {
    try {
      final zipBytes = await _readAndDecryptZipBytes(
        filePath: filePath,
        password: password,
      );
      final archive = ZipDecoder().decodeBytes(zipBytes);
      if (archive.length > _maxEntries) {
        return const CapsulePreviewResult(
          valid: false,
          errorMessage: 'Capsule exceeds safe entry limit.',
        );
      }

      var totalSize = 0;
      ArchiveFile? manifestFile;
      ArchiveFile? recordsFile;
      final byName = <String, ArchiveFile>{};
      for (final f in archive) {
        if (!f.isFile) continue;
        final name = f.name.replaceAll('\\', '/');
        if (!_isSafeArchiveRelativePath(name)) {
          return CapsulePreviewResult(
            valid: false,
            errorMessage: 'Unsafe path in capsule: $name',
          );
        }
        final actualLen = (f.content as List<int>).length;
        totalSize += actualLen;
        if (totalSize > _maxBytes) {
          return const CapsulePreviewResult(
            valid: false,
            errorMessage: 'Capsule exceeds safe size ceiling.',
          );
        }
        byName[name] = f;
        if (name == 'capsule_manifest.json') manifestFile = f;
        if (name == 'capsule_records.json') recordsFile = f;
      }

      if (manifestFile == null || recordsFile == null) {
        return const CapsulePreviewResult(
          valid: false,
          errorMessage: 'Invalid .jotlook capsule: missing manifest or records.',
        );
      }

      final manifest = JotlookCapsuleManifest.fromJson(
        jsonDecode(utf8.decode(manifestFile.content as List<int>))
            as Map<String, dynamic>,
      );
      if (manifest.formatVersion > JotlookCapsuleManifest.currentFormatVersion) {
        return CapsulePreviewResult(
          valid: false,
          errorMessage:
              'Unsupported capsule format v${manifest.formatVersion}.',
        );
      }

      // Verify SHA-256 checksums & ensure referenced files exist
      for (final entry in manifest.checksums.entries) {
        final af = byName[entry.key];
        if (af == null) {
          return CapsulePreviewResult(
            valid: false,
            errorMessage: 'Capsule missing media file: ${entry.key}',
          );
        }
        final actual =
            crypto_hash.sha256.convert(af.content as List<int>).toString();
        if (actual != entry.value) {
          return CapsulePreviewResult(
            valid: false,
            errorMessage: 'Checksum mismatch for ${entry.key}',
          );
        }
      }

      final recordsMap = jsonDecode(
        utf8.decode(recordsFile.content as List<int>),
      ) as Map<String, dynamic>;
      final moments = ((recordsMap['moments'] as List<dynamic>?) ?? const [])
          .map((e) => Moment.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();

      final existingRows = await db.query('moments', columns: ['id']);
      final existingIds = existingRows.map((r) => r['id'] as String).toSet();
      final dups = moments
          .where((m) => existingIds.contains(m.id))
          .map((m) => m.id)
          .toSet();

      return CapsulePreviewResult(
        valid: true,
        manifest: manifest,
        moments: moments,
        duplicateMomentIds: dups,
      );
    } catch (e) {
      return CapsulePreviewResult(valid: false, errorMessage: '$e');
    }
  }

  /// Imports selected (or all) moments from a verified `.jotlook` Capsule
  /// without ever overwriting existing local data on failure!
  Future<CapsuleImportResult> importCapsule({
    required String filePath,
    required Database db,
    String? password,
    Set<String>? onlyMomentIds,
    String? targetSpaceId,
    String? customDocsPath,
  }) async {
    final preview = await previewCapsule(
      filePath: filePath,
      db: db,
      password: password,
    );
    if (!preview.valid || preview.manifest == null) {
      return CapsuleImportResult(
        success: false,
        importedCount: 0,
        skippedDuplicates: 0,
        errorMessage: preview.errorMessage ?? 'Invalid capsule.',
      );
    }

    try {
      final zipBytes = await _readAndDecryptZipBytes(
        filePath: filePath,
        password: password,
      );
      final archive = ZipDecoder().decodeBytes(zipBytes);
      final byName = {
        for (final f in archive)
          if (f.isFile) f.name.replaceAll('\\', '/'): f,
      };
      final docsPath = customDocsPath ??
          (await MediaStorageService.instance.getDocsDir()).path;
      final existingJourneys = {
        for (final r in await db.query('journeys', columns: ['id']))
          r['id'] as String,
      };
      final uuid = const Uuid();
      final resolvedSpaceId = targetSpaceId ?? JotlookSpace.defaultSpaceId;

      var imported = 0;
      var skipped = 0;
      final toInsert = <Moment>[];

      for (final m in preview.moments) {
        if (onlyMomentIds != null && !onlyMomentIds.contains(m.id)) continue;
        if (preview.duplicateMomentIds.contains(m.id)) {
          skipped++;
          continue;
        }

        // Generate fresh receiver-owned media paths so an untrusted .jotlook
        // archive can NEVER clobber existing local user files or widget assets!
        final safeMediaId = uuid.v4();
        String? writeSafeMedia(String? archiveRel, String folder, String ext) {
          if (archiveRel == null || archiveRel.isEmpty) return null;
          final af = byName[archiveRel.replaceAll('\\', '/')];
          if (af == null) return null;
          final newRel = '$folder/$safeMediaId$ext';
          final dest = p.join(docsPath, folder, '$safeMediaId$ext');
          MediaStorageService.writeFileAtomicallySync(
            dest,
            Uint8List.fromList(af.content as List<int>),
          );
          return newRel;
        }

        final newImg = writeSafeMedia(m.imagePath, 'images', '.jpg');
        final newThumb = writeSafeMedia(m.thumbPath, 'thumbs', '.jpg');
        if (newImg == null || newThumb == null) {
          return CapsuleImportResult(
            success: false,
            importedCount: 0,
            skippedDuplicates: skipped,
            errorMessage: 'Capsule missing image or thumbnail for ${m.id}',
          );
        }
        final newAudio =
            m.hasAudio ? writeSafeMedia(m.audioPath, 'audio', '.m4a') : null;
        if (m.hasAudio && newAudio == null) {
          return CapsuleImportResult(
            success: false,
            importedCount: 0,
            skippedDuplicates: skipped,
            errorMessage: 'Capsule missing audio media for ${m.id}',
          );
        }
        final newVideo =
            m.hasVideo ? writeSafeMedia(m.videoPath, 'videos', '.mp4') : null;
        if (m.hasVideo && newVideo == null) {
          return CapsuleImportResult(
            success: false,
            importedCount: 0,
            skippedDuplicates: skipped,
            errorMessage: 'Capsule missing video media for ${m.id}',
          );
        }

        // Apply optional capsule opening date if specified and still in future
        int? unlockAt = m.unlockAt;
        if (unlockAt == null && preview.manifest!.openingDateUtc != null) {
          final dt = DateTime.tryParse(preview.manifest!.openingDateUtc!);
          if (dt != null && dt.isAfter(DateTime.now().toUtc())) {
            unlockAt = dt.millisecondsSinceEpoch;
          }
        }

        // Validate journeyId against receiver DB to avoid FK constraint crash!
        final validJourney = m.journeyId != null &&
            existingJourneys.contains(m.journeyId!);

        toInsert.add(
          m.copyWith(
            imagePath: newImg,
            thumbPath: newThumb,
            clearOriginalImagePath: true,
            audioPath: newAudio,
            clearAudio: newAudio == null,
            videoPath: newVideo,
            clearVideo: newVideo == null,
            clearJourney: !validJourney,
            clearDeletedAt: true,
            clearDeviceGalleryUri: true,
            storageState: 'committed',
            source: 'capsule',
            unlockAt: unlockAt,
          ),
        );
      }

      // Atomic transaction so partial imports never pollute live SQLite!
      final nowMs = DateTime.now().toUtc().millisecondsSinceEpoch;
      await db.transaction((txn) async {
        for (final item in toInsert) {
          await txn.insert('moments', item.toMap());
          await txn.insert(
            'space_moments',
            {
              'space_id': resolvedSpaceId,
              'moment_id': item.id,
              'is_day_cover': 0,
              'added_at': nowMs,
            },
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
          imported++;
        }
      });

      return CapsuleImportResult(
        success: true,
        importedCount: imported,
        skippedDuplicates: skipped,
        capsuleTitle: preview.manifest!.title,
      );
    } catch (e) {
      return CapsuleImportResult(
        success: false,
        importedCount: 0,
        skippedDuplicates: 0,
        errorMessage: '$e',
      );
    }
  }
}
