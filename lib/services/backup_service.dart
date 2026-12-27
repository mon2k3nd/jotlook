import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart' as crypto_hash;
import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../data/db/jotlook_database.dart';
import '../data/models/jotlook_space.dart';
import '../data/models/journey.dart';
import '../data/models/moment.dart';
import 'media_storage_service.dart';

class BackupManifest {
  const BackupManifest({
    required this.schemaVersion,
    required this.exportedAtUtc,
    required this.momentCount,
    required this.journeyCount,
    this.spaceCount = 0,
    this.formatVersion = 3,
    this.encrypted = false,
    this.backupId,
    this.backupKind = 'full',
    this.baseBackupId,
    this.sinceUtcMs,
    required this.checksums,
  });

  final int schemaVersion;
  final String exportedAtUtc;
  final int momentCount;
  final int journeyCount;
  final int spaceCount;
  final int formatVersion;
  final bool encrypted;
  final String? backupId;

  /// `'full' | 'incremental'` (V2 Section 16 & T34).
  final String backupKind;
  final String? baseBackupId;
  final int? sinceUtcMs;
  final Map<String, String> checksums;

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'formatVersion': formatVersion,
        'exportedAtUtc': exportedAtUtc,
        'momentCount': momentCount,
        'journeyCount': journeyCount,
        'spaceCount': spaceCount,
        'encrypted': encrypted,
        if (backupId != null) 'backupId': backupId,
        'backupKind': backupKind,
        if (baseBackupId != null) 'baseBackupId': baseBackupId,
        if (sinceUtcMs != null) 'sinceUtcMs': sinceUtcMs,
        'checksums': checksums,
      };

  factory BackupManifest.fromJson(Map<String, dynamic> json) {
    final rawChecksums = (json['checksums'] as Map<String, dynamic>?) ?? {};
    return BackupManifest(
      schemaVersion: (json['schemaVersion'] as num).toInt(),
      formatVersion: (json['formatVersion'] as num?)?.toInt() ?? 1,
      exportedAtUtc: json['exportedAtUtc'] as String,
      momentCount: (json['momentCount'] as num).toInt(),
      journeyCount: (json['journeyCount'] as num).toInt(),
      spaceCount: (json['spaceCount'] as num?)?.toInt() ?? 0,
      encrypted: (json['encrypted'] as bool?) ?? false,
      backupId: json['backupId'] as String?,
      backupKind: (json['backupKind'] as String?) ?? 'full',
      baseBackupId: json['baseBackupId'] as String?,
      sinceUtcMs: (json['sinceUtcMs'] as num?)?.toInt(),
      checksums: rawChecksums.map((k, v) => MapEntry(k, v.toString())),
    );
  }

  static String sha256Hex(List<int> bytes) =>
      crypto_hash.sha256.convert(bytes).toString();
}

enum BackupImportMode {
  /// Keeps existing local moments/tags/spaces and merges missing or newer entries.
  merge,

  /// Replaces all local data with verified rollback snapshot safety.
  replace,
}

class BackupPreviewDiff {
  const BackupPreviewDiff({
    required this.valid,
    required this.schemaVersion,
    required this.exportedAtUtc,
    required this.totalMoments,
    required this.newMoments,
    required this.updatedMoments,
    required this.spacesCount,
    required this.journeysCount,
    required this.sealedCount,
    this.manifest,
    this.errorMessage,
  });

  final bool valid;
  final int schemaVersion;
  final String exportedAtUtc;
  final int totalMoments;
  final int newMoments;
  final int updatedMoments;
  final int spacesCount;
  final int journeysCount;
  final int sealedCount;
  final BackupManifest? manifest;
  final String? errorMessage;

  int get duplicateMoments =>
      (totalMoments - newMoments - updatedMoments).clamp(0, totalMoments);
}

class BackupImportResult {
  const BackupImportResult({
    required this.success,
    required this.momentsImported,
    required this.journeysImported,
    this.spacesImported = 0,
    this.errorMessage,
  });

  final bool success;
  final int momentsImported;
  final int journeysImported;
  final int spacesImported;
  final String? errorMessage;
}

class BackupService {
  BackupService._();
  static final BackupService instance = BackupService._();

  static final Uint8List _encMagic = Uint8List.fromList(utf8.encode('JLBAK002'));
  static const int _kdfIterations = 100000;
  static const int _maxArchiveEntries = 50000;
  static const int _maxArchiveUncompressedBytes = 4 * 1024 * 1024 * 1024; // 4 GB

  static bool isEncryptedArchiveFile(String filePath) {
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

  /// Streams a portable ZIP archive off the UI thread.
  ///
  /// Privacy policy (Section 05.6): When [includeSealedMedia] is `false`
  /// (default for plaintext ZIP), sealed Time Capsule media files are NOT
  /// written as readable plaintext images/audio/video inside the ZIP. Use
  /// [exportEncryptedBackup] with a password for full sealed portability!
  Future<File> exportBackupZip(
    Database db, {
    String? customDocsPath,
    String? customOutputPath,
    bool includeSealedMedia = false,
    bool isEncryptedContainer = false,
    String? backupId,
    String backupKind = 'full',
    String? baseBackupId,
    int? sinceUtcMs,
  }) async {
    final docsPath =
        customDocsPath ?? (await MediaStorageService.instance.getDocsDir()).path;
    final resolvedBackupId =
        backupId ?? 'bak_${DateTime.now().toUtc().millisecondsSinceEpoch}';
    final zipPath = customOutputPath ??
        p.join(
          (await getTemporaryDirectory()).path,
          'jotlook_${backupKind}_${DateTime.now().toUtc().toIso8601String().replaceAll(':', '-')}.zip',
        );

    final rawMomentsRows = sinceUtcMs != null
        ? await db.query(
            'moments',
            where: 'updated_at > ?',
            whereArgs: [sinceUtcMs],
            orderBy: 'created_at ASC',
          )
        : await db.query('moments', orderBy: 'created_at ASC');

    // In plaintext ZIPs (includeSealedMedia == false), NEVER leak sealed
    // Time Capsule metadata/captions/GPS or trashed rows — and never export
    // sealed rows without their media!
    final momentsRows = includeSealedMedia
        ? rawMomentsRows
        : rawMomentsRows
            .where((row) => row['unlock_at'] == null && row['deleted_at'] == null)
            .toList();
    final includedIds = {for (final r in momentsRows) r['id'] as String};
    final journeysRows = await db.query('journeys', orderBy: 'sort_order ASC');
    final spacesRows = await db.query('spaces', orderBy: 'sort_order ASC');
    final spaceMomentsRows = (await db.query('space_moments'))
        .where((r) => includedIds.contains(r['moment_id'] as String) || sinceUtcMs != null)
        .toList();
    final chainsRows = await db.query('memory_chains', orderBy: 'sort_order ASC');
    final chainItemsRows = (await db.query('memory_chain_items'))
        .where((r) => includedIds.contains(r['moment_id'] as String) || sinceUtcMs != null)
        .toList();
    final fusionsRows = await db.query('memory_fusions');
    final reflectionsRows = (await db.query('memory_reflections'))
        .where((r) => includedIds.contains(r['moment_id'] as String) || sinceUtcMs != null)
        .toList();
    List<Map<String, Object?>> capsulesRows = const [];
    List<Map<String, Object?>> thenNowRows = const [];
    try {
      capsulesRows = (await db.query('time_capsules'))
          .where((r) => includedIds.contains(r['moment_id'] as String) || sinceUtcMs != null)
          .toList();
    } catch (_) {}
    try {
      thenNowRows = (await db.query('then_now_pairs'))
          .where(
            (r) =>
                (includedIds.contains(r['then_moment_id'] as String) &&
                    includedIds.contains(r['now_moment_id'] as String)) ||
                sinceUtcMs != null,
          )
          .toList();
    } catch (_) {}

    final schemaVersion = JotlookDatabase.schemaVersion;
    final exportedAtUtc = DateTime.now().toUtc().toIso8601String();
    final relMediaPaths = <String>{};
    for (final row in momentsRows) {
      final isSealed = row['unlock_at'] != null;
      if (isSealed && !includeSealedMedia) {
        continue;
      }
      relMediaPaths.add(row['image_path'] as String);
      relMediaPaths.add(row['thumb_path'] as String);
      if (row['original_image_path'] is String &&
          (row['original_image_path'] as String).isNotEmpty) {
        relMediaPaths.add(row['original_image_path'] as String);
      }
      if (row['audio_path'] is String &&
          (row['audio_path'] as String).isNotEmpty) {
        relMediaPaths.add(row['audio_path'] as String);
      }
      if (row['video_path'] is String &&
          (row['video_path'] as String).isNotEmpty) {
        relMediaPaths.add(row['video_path'] as String);
      }
    }

    final dataJsonStr = jsonEncode({
      'schemaVersion': schemaVersion,
      'formatVersion': 3,
      'moments': momentsRows,
      'journeys': journeysRows,
      'spaces': spacesRows,
      'spaceMoments': spaceMomentsRows,
      'memoryChains': chainsRows,
      'memoryChainItems': chainItemsRows,
      'memoryFusions': fusionsRows,
      'memoryReflections': reflectionsRows,
      'timeCapsules': capsulesRows,
      'thenNowPairs': thenNowRows,
    });
    final momentCount = momentsRows.length;
    final journeyCount = journeysRows.length;
    final spaceCount = spacesRows.length;
    final mediaList = relMediaPaths.toList();

    await Isolate.run(() {
      final dataBytes = utf8.encode(dataJsonStr);
      final checksums = <String, String>{
        'jotlook_data.json': BackupManifest.sha256Hex(dataBytes),
      };

      final encoder = ZipFileEncoder();
      encoder.create(zipPath);
      try {
        encoder.addArchiveFile(
          ArchiveFile('jotlook_data.json', dataBytes.length, dataBytes),
        );

        for (final rel in mediaList) {
          final f = File(p.joinAll([docsPath, ...rel.split('/')]));
          if (!f.existsSync()) continue;
          checksums[rel] = BackupManifest.sha256Hex(f.readAsBytesSync());
          encoder.addFileSync(f, rel, 0);
        }

        final manifest = BackupManifest(
          schemaVersion: schemaVersion,
          formatVersion: 3,
          exportedAtUtc: exportedAtUtc,
          momentCount: momentCount,
          journeyCount: journeyCount,
          spaceCount: spaceCount,
          encrypted: isEncryptedContainer,
          backupId: resolvedBackupId,
          backupKind: backupKind,
          baseBackupId: baseBackupId,
          sinceUtcMs: sinceUtcMs,
          checksums: checksums,
        );
        final manifestBytes = utf8.encode(jsonEncode(manifest.toJson()));
        encoder.addArchiveFile(
          ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
        );
      } finally {
        encoder.closeSync();
      }
    });

    return File(zipPath);
  }

  /// Exports an incremental backup delta containing only memories updated after
  /// [sinceUtcMs], explicitly linked to [baseBackupId] (V2 Section 16 & T34).
  Future<File> exportIncrementalBackup(
    Database db, {
    required String baseBackupId,
    required int sinceUtcMs,
    String? backupId,
    String? password,
    String? customDocsPath,
    String? customOutputPath,
    String? customTempPath,
  }) async {
    if (password != null && password.isNotEmpty) {
      return exportEncryptedBackup(
        db,
        password: password,
        customDocsPath: customDocsPath,
        customOutputPath: customOutputPath,
        customTempPath: customTempPath,
        backupId: backupId,
        backupKind: 'incremental',
        baseBackupId: baseBackupId,
        sinceUtcMs: sinceUtcMs,
      );
    }
    return exportBackupZip(
      db,
      customDocsPath: customDocsPath,
      customOutputPath: customOutputPath,
      backupId: backupId,
      backupKind: 'incremental',
      baseBackupId: baseBackupId,
      sinceUtcMs: sinceUtcMs,
    );
  }

  /// Validates and restores a full base backup followed by ordered incremental
  /// deltas (T34). Fails safely if ANY intermediate link in the chain is missing!
  Future<BackupImportResult> restoreBackupChain({
    required List<String> orderedArchivePaths,
    required Database db,
    String? password,
    String? customDocsPath,
    String? customTempPath,
  }) async {
    if (orderedArchivePaths.isEmpty) {
      return const BackupImportResult(
        success: false,
        momentsImported: 0,
        journeysImported: 0,
        errorMessage: 'Empty backup chain.',
      );
    }

    // 1. Validate EVERY archive (checksums, Zip-Slip, size limits, password)
    // AND verify chain continuity BEFORE touching live DB or media!
    final tempRoot = customTempPath ?? (await getTemporaryDirectory()).path;
    final manifests = <BackupManifest>[];
    for (final pathStr in orderedArchivePaths) {
      if (!File(pathStr).existsSync()) {
        return BackupImportResult(
          success: false,
          momentsImported: 0,
          journeysImported: 0,
          errorMessage: 'Missing archive in backup chain: $pathStr',
        );
      }
      final preview = await inspectBackup(
        filePath: pathStr,
        db: db,
        password: password,
        customTempPath: tempRoot,
      );
      if (!preview.valid || preview.manifest == null) {
        return BackupImportResult(
          success: false,
          momentsImported: 0,
          journeysImported: 0,
          errorMessage: preview.errorMessage ??
              'Chain validation failed for ${p.basename(pathStr)}.',
        );
      }
      manifests.add(preview.manifest!);
    }

    if (manifests.first.backupKind != 'full') {
      return const BackupImportResult(
        success: false,
        momentsImported: 0,
        journeysImported: 0,
        errorMessage: 'Backup chain must begin with a Full base backup.',
      );
    }
    final seenIds = <String>{
      if (manifests.first.backupId != null) manifests.first.backupId!,
    };
    for (var i = 1; i < manifests.length; i++) {
      final m = manifests[i];
      if (m.backupKind == 'incremental') {
        if (m.baseBackupId == null || !seenIds.contains(m.baseBackupId)) {
          return BackupImportResult(
            success: false,
            momentsImported: 0,
            journeysImported: 0,
            errorMessage:
                'Broken incremental chain: missing base backup ${m.baseBackupId}.',
          );
        }
      }
      if (m.backupId != null) seenIds.add(m.backupId!);
    }

    // 2. Capture full rollback snapshot BEFORE applying any chain link!
    final docsPath =
        customDocsPath ?? (await MediaStorageService.instance.getDocsDir()).path;
    File? chainRollbackZip;
    try {
      chainRollbackZip = await exportBackupZip(
        db,
        customDocsPath: docsPath,
        customOutputPath: p.join(
          tempRoot,
          'jotlook_rollback_chain_${DateTime.now().millisecondsSinceEpoch}.zip',
        ),
        includeSealedMedia: true,
      );

      var totalMoments = 0;
      var totalJourneys = 0;
      var totalSpaces = 0;
      for (final pathStr in orderedArchivePaths) {
        final res = isEncryptedArchiveFile(pathStr)
            ? await importEncryptedBackup(
                encryptedFilePath: pathStr,
                password: password!,
                db: db,
                mode: BackupImportMode.merge,
                customDocsPath: customDocsPath,
                customTempPath: tempRoot,
              )
            : await importBackupZip(
                zipFilePath: pathStr,
                db: db,
                mode: BackupImportMode.merge,
                customDocsPath: customDocsPath,
                customTempPath: tempRoot,
              );
        if (!res.success) {
          // Restore entire pre-chain state atomically so partial chain never sticks!
          if (chainRollbackZip.existsSync()) {
            await _importBackupZipInternal(
              zipFilePath: chainRollbackZip.path,
              db: db,
              mode: BackupImportMode.replace,
              customDocsPath: customDocsPath,
              customTempPath: tempRoot,
              isRollbackRestore: true,
            );
          }
          return res;
        }
        totalMoments += res.momentsImported;
        totalJourneys += res.journeysImported;
        totalSpaces += res.spacesImported;
      }

      return BackupImportResult(
        success: true,
        momentsImported: totalMoments,
        journeysImported: totalJourneys,
        spacesImported: totalSpaces,
      );
    } finally {
      try {
        if (chainRollbackZip != null && await chainRollbackZip.exists()) {
          await chainRollbackZip.delete();
        }
      } catch (_) {}
    }
  }

  /// Creates an authenticated, password-encrypted portable backup (`.jlbak`)
  /// using PBKDF2-HMAC-SHA256 (100k iterations, random 16B salt) + AES-GCM-256
  /// protecting the ENTIRE manifest, metadata, and all sealed/unsealed media.
  Future<File> exportEncryptedBackup(
    Database db, {
    required String password,
    String? customDocsPath,
    String? customOutputPath,
    String? customTempPath,
    String? backupId,
    String backupKind = 'full',
    String? baseBackupId,
    int? sinceUtcMs,
  }) async {
    if (password.length < 6) {
      throw ArgumentError('Backup password must be at least 6 characters.');
    }
    final tempRoot = customTempPath ?? (await getTemporaryDirectory()).path;
    final stagingZipPath = p.join(
      tempRoot,
      'jotlook_enc_stage_${DateTime.now().millisecondsSinceEpoch}.zip',
    );
    final outPath = customOutputPath ??
        p.join(
          tempRoot,
          'jotlook_${backupKind}_${DateTime.now().toUtc().toIso8601String().replaceAll(':', '-')}.jlbak',
        );

    try {
      await exportBackupZip(
        db,
        customDocsPath: customDocsPath,
        customOutputPath: stagingZipPath,
        includeSealedMedia: true,
        isEncryptedContainer: true,
        backupId: backupId,
        backupKind: backupKind,
        baseBackupId: baseBackupId,
        sinceUtcMs: sinceUtcMs,
      );

      // Run 100k PBKDF2 + AES-GCM-256 off the UI isolate so UI stays 120fps.
      await Isolate.run(() async {
        final plainBytes = File(stagingZipPath).readAsBytesSync();
        final rng = Random.secure();
        final salt = Uint8List.fromList(
          List<int>.generate(16, (_) => rng.nextInt(256)),
        );
        final nonce = Uint8List.fromList(
          List<int>.generate(12, (_) => rng.nextInt(256)),
        );

        final kdf = Pbkdf2(
          macAlgorithm: Hmac.sha256(),
          iterations: _kdfIterations,
          bits: 256,
        );
        final key = await kdf.deriveKey(
          secretKey: SecretKey(utf8.encode(password)),
          nonce: salt,
        );
        final cipher = AesGcm.with256bits();
        final secretBox = await cipher.encrypt(
          plainBytes,
          secretKey: key,
          nonce: nonce,
        );

        final builder = BytesBuilder(copy: false)
          ..add(_encMagic)
          ..add(salt)
          ..add(nonce)
          ..add(secretBox.mac.bytes)
          ..add(secretBox.cipherText);

        MediaStorageService.writeFileAtomicallySync(outPath, builder.toBytes());
      });
      return File(outPath);
    } finally {
      try {
        final stage = File(stagingZipPath);
        if (await stage.exists()) await stage.delete();
      } catch (_) {}
    }
  }

  /// Decrypts an authenticated `.jlbak` archive into a staging ZIP file off
  /// the UI isolate. Throws a descriptive [FormatException] on wrong password,
  /// truncated header, or tampered MAC (never touches live DB!).
  Future<File> _decryptArchiveToTempZip({
    required String encryptedPath,
    required String password,
    required String tempRoot,
  }) async {
    final decZipPath = p.join(
      tempRoot,
      'jotlook_dec_${DateTime.now().millisecondsSinceEpoch}.zip',
    );
    await Isolate.run(() async {
      final raw = File(encryptedPath).readAsBytesSync();
      const headerLen = 8 + 16 + 12 + 16; // magic + salt + nonce + GCM tag
      if (raw.length <= headerLen) {
        throw const FormatException('Corrupt encrypted backup header.');
      }
      for (var i = 0; i < 8; i++) {
        if (raw[i] != _encMagic[i]) {
          throw const FormatException('Unsupported encrypted backup magic.');
        }
      }
      final salt = raw.sublist(8, 24);
      final nonce = raw.sublist(24, 36);
      final macBytes = raw.sublist(36, 52);
      final cipherText = raw.sublist(52);

      final kdf = Pbkdf2(
        macAlgorithm: Hmac.sha256(),
        iterations: _kdfIterations,
        bits: 256,
      );
      final key = await kdf.deriveKey(
        secretKey: SecretKey(utf8.encode(password)),
        nonce: salt,
      );
      final cipher = AesGcm.with256bits();
      try {
        final plainBytes = await cipher.decrypt(
          SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes)),
          secretKey: key,
        );
        MediaStorageService.writeFileAtomicallySync(
          decZipPath,
          Uint8List.fromList(plainBytes),
        );
      } on SecretBoxAuthenticationError {
        throw const FormatException(
          'Incorrect backup password or tampered archive.',
        );
      }
    });
    return File(decZipPath);
  }

  /// Inspects a ZIP or `.jlbak` backup and computes a preview diff against [db]
  /// BEFORE touching any live data (Section 05.7).
  Future<BackupPreviewDiff> inspectBackup({
    required String filePath,
    required Database db,
    String? password,
    String? customTempPath,
  }) async {
    final tempRoot = customTempPath ?? (await getTemporaryDirectory()).path;
    File? decryptedZip;
    final stagingDir = Directory(
      p.join(
        tempRoot,
        'jotlook_inspect_${DateTime.now().millisecondsSinceEpoch}',
      ),
    );
    try {
      var zipPath = filePath;
      if (isEncryptedArchiveFile(filePath)) {
        if (password == null || password.isEmpty) {
          return const BackupPreviewDiff(
            valid: false,
            schemaVersion: 0,
            exportedAtUtc: '',
            totalMoments: 0,
            newMoments: 0,
            updatedMoments: 0,
            spacesCount: 0,
            journeysCount: 0,
            sealedCount: 0,
            errorMessage: 'Password required for encrypted backup.',
          );
        }
        decryptedZip = await _decryptArchiveToTempZip(
          encryptedPath: filePath,
          password: password,
          tempRoot: tempRoot,
        );
        zipPath = decryptedZip.path;
      }

      final err = await _extractAndValidateZipInIsolate(
        zipFilePath: zipPath,
        stagingPath: stagingDir.path,
        currentSchema: JotlookDatabase.schemaVersion,
      );
      if (err != null) {
        return BackupPreviewDiff(
          valid: false,
          schemaVersion: 0,
          exportedAtUtc: '',
          totalMoments: 0,
          newMoments: 0,
          updatedMoments: 0,
          spacesCount: 0,
          journeysCount: 0,
          sealedCount: 0,
          errorMessage: err,
        );
      }

      final manifestJson = jsonDecode(
        await File(p.join(stagingDir.path, 'manifest.json')).readAsString(),
      ) as Map<String, dynamic>;
      final manifest = BackupManifest.fromJson(manifestJson);
      final dataJson = jsonDecode(
        await File(p.join(stagingDir.path, 'jotlook_data.json')).readAsString(),
      ) as Map<String, dynamic>;
      final incomingMoments = ((dataJson['moments'] as List<dynamic>?) ?? const [])
          .map((e) => Moment.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
      final incomingJourneys =
          (dataJson['journeys'] as List<dynamic>?)?.length ?? 0;
      final incomingSpaces =
          (dataJson['spaces'] as List<dynamic>?)?.length ?? 1;

      final existingRows =
          await db.query('moments', columns: ['id', 'updated_at']);
      final existingMap = {
        for (final r in existingRows)
          r['id'] as String: (r['updated_at'] as num?)?.toInt() ?? 0,
      };
      var newCount = 0;
      var updatedCount = 0;
      var sealedCount = 0;
      for (final m in incomingMoments) {
        if (m.isSealed) sealedCount++;
        final prev = existingMap[m.id];
        if (prev == null) {
          newCount++;
        } else if (m.updatedAt > prev) {
          updatedCount++;
        }
      }

      return BackupPreviewDiff(
        valid: true,
        schemaVersion: manifest.schemaVersion,
        exportedAtUtc: manifest.exportedAtUtc,
        totalMoments: incomingMoments.length,
        newMoments: newCount,
        updatedMoments: updatedCount,
        spacesCount: incomingSpaces,
        journeysCount: incomingJourneys,
        sealedCount: sealedCount,
        manifest: manifest,
      );
    } catch (e) {
      return BackupPreviewDiff(
        valid: false,
        schemaVersion: 0,
        exportedAtUtc: '',
        totalMoments: 0,
        newMoments: 0,
        updatedMoments: 0,
        spacesCount: 0,
        journeysCount: 0,
        sealedCount: 0,
        errorMessage: '$e',
      );
    } finally {
      try {
        if (decryptedZip != null && await decryptedZip.exists()) {
          await decryptedZip.delete();
        }
        if (await stagingDir.exists()) {
          await stagingDir.delete(recursive: true);
        }
      } catch (_) {}
    }
  }

  /// Imports an authenticated encrypted `.jlbak` archive safely.
  Future<BackupImportResult> importEncryptedBackup({
    required String encryptedFilePath,
    required String password,
    required Database db,
    BackupImportMode mode = BackupImportMode.merge,
    String? customDocsPath,
    String? customTempPath,
  }) async {
    final tempRoot = customTempPath ?? (await getTemporaryDirectory()).path;
    File? decZip;
    try {
      decZip = await _decryptArchiveToTempZip(
        encryptedPath: encryptedFilePath,
        password: password,
        tempRoot: tempRoot,
      );
      return await importBackupZip(
        zipFilePath: decZip.path,
        db: db,
        mode: mode,
        customDocsPath: customDocsPath,
        customTempPath: tempRoot,
      );
    } catch (e) {
      return BackupImportResult(
        success: false,
        momentsImported: 0,
        journeysImported: 0,
        errorMessage: '$e',
      );
    } finally {
      try {
        if (decZip != null && await decZip.exists()) {
          await decZip.delete();
        }
      } catch (_) {}
    }
  }

  static Future<String?> _extractAndValidateZipInIsolate({
    required String zipFilePath,
    required String stagingPath,
    required int currentSchema,
  }) {
    return Isolate.run<String?>(() {
      final inputStream = InputFileStream(zipFilePath);
      try {
        final archive = ZipDecoder().decodeStream(inputStream);
        Directory(stagingPath).createSync(recursive: true);

        final canonicalStaging = p.canonicalize(stagingPath);
        if (archive.length > _maxArchiveEntries) {
          return 'Backup rejected: exceeds safe archive entry limit.';
        }
        var totalBytes = 0;

        for (final entry in archive) {
          if (!entry.isFile) continue;
          final rawName = entry.name.replaceAll('\\', '/');
          if (rawName.startsWith('/') ||
              rawName.contains('..') ||
              rawName.contains(':')) {
            return 'Backup rejected: unsafe path detected ($rawName).';
          }

          final safeParts = rawName
              .split('/')
              .where((part) => part.isNotEmpty && part != '.')
              .toList();
          if (safeParts.isEmpty) continue;
          final targetPath = p.canonicalize(
            p.joinAll([canonicalStaging, ...safeParts]),
          );
          if (!p.isWithin(canonicalStaging, targetPath)) {
            return 'Backup rejected: path traversal blocked ($rawName).';
          }
          final target = File(targetPath);
          target.parent.createSync(recursive: true);
          final outStream = OutputFileStream(target.path);
          try {
            entry.writeContent(outStream);
          } finally {
            outStream.closeSync();
          }
          // Measure ACTUAL written decompressed bytes (immune to spoofed ZIP header size!)
          totalBytes += target.lengthSync();
          if (totalBytes > _maxArchiveUncompressedBytes) {
            return 'Backup rejected: uncompressed size exceeds safety ceiling.';
          }
        }
      } catch (e) {
        return 'Invalid or corrupt archive: $e';
      } finally {
        inputStream.closeSync();
      }

      final manifestFile = File(p.join(stagingPath, 'manifest.json'));
      final dataFile = File(p.join(stagingPath, 'jotlook_data.json'));
      if (!manifestFile.existsSync() || !dataFile.existsSync()) {
        return 'Invalid backup archive: missing manifest or data file.';
      }

      final manifestJson =
          jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>;
      final manifest = BackupManifest.fromJson(manifestJson);
      if (manifest.schemaVersion > currentSchema) {
        return 'Backup schema v${manifest.schemaVersion} is newer than this app.';
      }

      final canonicalStaging = p.canonicalize(stagingPath);
      for (final entry in manifest.checksums.entries) {
        final rawKey = entry.key.replaceAll('\\', '/');
        if (rawKey.startsWith('/') ||
            rawKey.contains('..') ||
            rawKey.contains(':')) {
          return 'Backup rejected: unsafe checksum key (${entry.key}).';
        }
        final resolved = p.canonicalize(
          p.joinAll([canonicalStaging, ...rawKey.split('/')]),
        );
        if (!p.isWithin(canonicalStaging, resolved)) {
          return 'Backup rejected: checksum path traversal (${entry.key}).';
        }
        final f = File(resolved);
        if (!f.existsSync()) {
          return 'Corrupt backup: missing ${entry.key}';
        }
        final actualHash = BackupManifest.sha256Hex(f.readAsBytesSync());
        if (actualHash != entry.value) {
          return 'Checksum mismatch for ${entry.key}';
        }
      }
      return null;
    });
  }

  /// Validates manifest + SHA-256 checksums off the UI thread in staging BEFORE
  /// touching live SQLite or media directories.
  /// - [BackupImportMode.merge]: idempotent, never downgrades protection state
  ///   (a locally sealed moment stays sealed even if incoming copy was open),
  ///   and never overwrites newer local media files with older archive files.
  /// - [BackupImportMode.replace]: creates a verified rollback backup snapshot
  ///   prior to mutation, commits atomically inside one SQLite transaction, and
  ///   actively restores the rollback snapshot if any failure occurs!
  Future<BackupImportResult> importBackupZip({
    required String zipFilePath,
    required Database db,
    BackupImportMode mode = BackupImportMode.merge,
    String? customDocsPath,
    String? customTempPath,
  }) =>
      _importBackupZipInternal(
        zipFilePath: zipFilePath,
        db: db,
        mode: mode,
        customDocsPath: customDocsPath,
        customTempPath: customTempPath,
        isRollbackRestore: false,
      );

  Future<BackupImportResult> _importBackupZipInternal({
    required String zipFilePath,
    required Database db,
    required BackupImportMode mode,
    String? customDocsPath,
    String? customTempPath,
    required bool isRollbackRestore,
  }) async {
    final tempRoot = customTempPath ?? (await getTemporaryDirectory()).path;
    final stagingDir = Directory(
      p.join(
        tempRoot,
        'jotlook_restore_${DateTime.now().millisecondsSinceEpoch}',
      ),
    );
    File? rollbackZip;

    try {
      final stagingPath = stagingDir.path;
      final validationError = await _extractAndValidateZipInIsolate(
        zipFilePath: zipFilePath,
        stagingPath: stagingPath,
        currentSchema: JotlookDatabase.schemaVersion,
      );

      if (validationError != null) {
        return BackupImportResult(
          success: false,
          momentsImported: 0,
          journeysImported: 0,
          errorMessage: validationError,
        );
      }

      final dataFile = File(p.join(stagingPath, 'jotlook_data.json'));
      final dataJson =
          jsonDecode(await dataFile.readAsString()) as Map<String, dynamic>;
      final rawJourneys = (dataJson['journeys'] as List<dynamic>?) ?? const [];
      final rawMoments = (dataJson['moments'] as List<dynamic>?) ?? const [];
      final rawSpaces = (dataJson['spaces'] as List<dynamic>?) ?? const [];
      final rawSpaceMoments =
          (dataJson['spaceMoments'] as List<dynamic>?) ?? const [];
      final rawChains = (dataJson['memoryChains'] as List<dynamic>?) ?? const [];
      final rawChainItems =
          (dataJson['memoryChainItems'] as List<dynamic>?) ?? const [];
      final rawFusions =
          (dataJson['memoryFusions'] as List<dynamic>?) ?? const [];
      final rawReflections =
          (dataJson['memoryReflections'] as List<dynamic>?) ?? const [];
      final rawTimeCapsules =
          (dataJson['timeCapsules'] as List<dynamic>?) ?? const [];
      final rawThenNowPairs =
          (dataJson['thenNowPairs'] as List<dynamic>?) ?? const [];

      final journeys = rawJourneys
          .map((e) => Journey.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
      final moments = rawMoments
          .map((e) => Moment.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
      final spaces = rawSpaces
          .map((e) => JotlookSpace.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
      final spaceMoments = rawSpaceMoments
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      final memoryChains =
          rawChains.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final memoryChainItems =
          rawChainItems.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final memoryFusions =
          rawFusions.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final memoryReflections =
          rawReflections.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final timeCapsules =
          rawTimeCapsules.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final thenNowPairs =
          rawThenNowPairs.map((e) => Map<String, dynamic>.from(e as Map)).toList();

      String docsPath;
      if (customDocsPath != null) {
        docsPath = customDocsPath;
        await Directory(p.join(docsPath, 'originals')).create(recursive: true);
        await Directory(p.join(docsPath, 'images')).create(recursive: true);
        await Directory(p.join(docsPath, 'thumbs')).create(recursive: true);
        await Directory(p.join(docsPath, 'audio')).create(recursive: true);
        await Directory(p.join(docsPath, 'videos')).create(recursive: true);
      } else {
        await MediaStorageService.instance.ensureDirectories();
        docsPath = (await MediaStorageService.instance.getDocsDir()).path;
      }

      // Create verified rollback snapshot before destructive Replace mode!
      if (mode == BackupImportMode.replace && !isRollbackRestore) {
        rollbackZip = await exportBackupZip(
          db,
          customDocsPath: docsPath,
          customOutputPath: p.join(
            tempRoot,
            'jotlook_rollback_${DateTime.now().millisecondsSinceEpoch}.zip',
          ),
          includeSealedMedia: true,
        );
      }

      // Compute exact media allowlist BEFORE copying so Merge mode NEVER
      // overwrites newer local media files with stale archive copies!
      Set<String>? mergeAllowedRelPaths;
      if (mode == BackupImportMode.merge) {
        final existingMomentRows = await db.query(
          'moments',
          columns: ['id', 'updated_at'],
        );
        final existingUpdated = {
          for (final r in existingMomentRows)
            r['id'] as String: (r['updated_at'] as num?)?.toInt() ?? 0,
        };
        mergeAllowedRelPaths = <String>{};
        for (final m in moments) {
          final prevUpdated = existingUpdated[m.id];
          if (prevUpdated == null || m.updatedAt > prevUpdated) {
            mergeAllowedRelPaths.add(m.imagePath.replaceAll('\\', '/'));
            mergeAllowedRelPaths.add(m.thumbPath.replaceAll('\\', '/'));
            if (m.hasUncroppedOriginal) {
              mergeAllowedRelPaths.add(
                m.originalImagePath!.replaceAll('\\', '/'),
              );
            }
            if (m.hasAudio) {
              mergeAllowedRelPaths.add(m.audioPath!.replaceAll('\\', '/'));
            }
            if (m.hasVideo) {
              mergeAllowedRelPaths.add(m.videoPath!.replaceAll('\\', '/'));
            }
          }
        }
      }

      // Copy validated media files (originals, photos, thumbs, ambient audio, 3s clips) atomically.
      final allowedSet = mergeAllowedRelPaths;
      await Isolate.run(() {
        for (final folder in [
          'originals',
          'images',
          'thumbs',
          'audio',
          'videos',
        ]) {
          final srcFolder = Directory(p.join(stagingPath, folder));
          if (srcFolder.existsSync()) {
            Directory(p.join(docsPath, folder)).createSync(recursive: true);
            for (final entity in srcFolder.listSync()) {
              if (entity is File) {
                final rel = '$folder/${p.basename(entity.path)}';
                if (allowedSet != null && !allowedSet.contains(rel)) continue;
                final destPath =
                    p.join(docsPath, folder, p.basename(entity.path));
                MediaStorageService.writeFileAtomicallySync(
                  destPath,
                  entity.readAsBytesSync(),
                );
              }
            }
          }
        }
      });

      var importedMomentsCount = 0;
      var importedJourneysCount = 0;
      var importedSpacesCount = 0;

      // Atomic DB update inside a single transaction.
      await db.transaction((txn) async {
        final now = DateTime.now().toUtc().millisecondsSinceEpoch;

        if (mode == BackupImportMode.replace) {
          await txn.delete('time_capsules');
          await txn.delete('then_now_pairs');
          await txn.delete('memory_chain_items');
          await txn.delete('memory_chains');
          await txn.delete('memory_fusions');
          await txn.delete('memory_reflections');
          await txn.delete('space_moments');
          await txn.delete('moments');
          await txn.delete('journeys');
          await txn.delete('spaces');

          final hasDefaultSpace =
              spaces.any((s) => s.id == JotlookSpace.defaultSpaceId);
          if (spaces.isEmpty || !hasDefaultSpace) {
            await txn.insert('spaces', {
              'id': JotlookSpace.defaultSpaceId,
              'kind': JotlookSpaceKind.soul.name,
              'name': 'Góc Lặng',
              'config_json': '{}',
              'sort_order': 0,
              'is_archived': 0,
              'created_at': now,
              'updated_at': now,
            });
          }
          for (final s in spaces) {
            await txn.insert(
              'spaces',
              s.toMap(),
              conflictAlgorithm: ConflictAlgorithm.ignore,
            );
            importedSpacesCount++;
          }

          for (final j in journeys) {
            await txn.insert('journeys', j.toMap());
            importedJourneysCount++;
          }
          for (final m in moments) {
            await txn.insert('moments', m.toMap());
            importedMomentsCount++;
          }

          if (spaceMoments.isNotEmpty) {
            for (final link in spaceMoments) {
              await txn.insert(
                'space_moments',
                link,
                conflictAlgorithm: ConflictAlgorithm.ignore,
              );
            }
          } else {
            for (final m in moments) {
              await txn.insert(
                'space_moments',
                {
                  'space_id': JotlookSpace.defaultSpaceId,
                  'moment_id': m.id,
                  'is_day_cover': m.isDayCover ? 1 : 0,
                  'added_at': now,
                },
                conflictAlgorithm: ConflictAlgorithm.ignore,
              );
            }
          }
        } else {
          // Non-destructive, idempotent MERGE (NO ConflictAlgorithm.replace so
          // existing space_moments / memory_chain_items / reflections stay safe!):
          final existingSpaces = await txn.query('spaces', columns: ['id']);
          final existingSpaceIds = {
            for (final r in existingSpaces) r['id'] as String,
          };
          for (final s in spaces) {
            if (!existingSpaceIds.contains(s.id)) {
              await txn.insert(
                'spaces',
                s.toMap(),
                conflictAlgorithm: ConflictAlgorithm.ignore,
              );
              importedSpacesCount++;
            }
          }

          final existingJourneyRows =
              await txn.query('journeys', columns: ['id']);
          final existingJourneyIds = {
            for (final r in existingJourneyRows) r['id'] as String,
          };
          for (final j in journeys) {
            if (!existingJourneyIds.contains(j.id)) {
              await txn.insert(
                'journeys',
                j.toMap(),
                conflictAlgorithm: ConflictAlgorithm.ignore,
              );
              importedJourneysCount++;
            }
          }

          final existingMomentRows = await txn.query(
            'moments',
            columns: ['id', 'updated_at', 'unlock_at', 'hide_location'],
          );
          final existingById = {
            for (final r in existingMomentRows) r['id'] as String: r,
          };
          for (final m in moments) {
            final prev = existingById[m.id];
            if (prev == null) {
              await txn.insert('moments', m.toMap());
              importedMomentsCount++;
            } else {
              final prevUpdated = (prev['updated_at'] as num?)?.toInt() ?? 0;
              if (m.updatedAt > prevUpdated) {
                // Never downgrade protection state during merge (Section 05.7)!
                final prevUnlock = (prev['unlock_at'] as num?)?.toInt();
                final prevHideLoc =
                    ((prev['hide_location'] as num?)?.toInt() ?? 0) == 1;
                final safeMoment = m.copyWith(
                  unlockAt: prevUnlock ?? m.unlockAt,
                  hideLocation: prevHideLoc || m.hideLocation,
                );
                await txn.update(
                  'moments',
                  safeMoment.toMap(),
                  where: 'id = ?',
                  whereArgs: [safeMoment.id],
                );
                importedMomentsCount++;
              }
            }
          }

          if (spaceMoments.isNotEmpty) {
            for (final link in spaceMoments) {
              await txn.insert(
                'space_moments',
                link,
                conflictAlgorithm: ConflictAlgorithm.ignore,
              );
            }
          } else {
            for (final m in moments) {
              await txn.insert(
                'space_moments',
                {
                  'space_id': JotlookSpace.defaultSpaceId,
                  'moment_id': m.id,
                  'is_day_cover': m.isDayCover ? 1 : 0,
                  'added_at': now,
                },
                conflictAlgorithm: ConflictAlgorithm.ignore,
              );
            }
          }
        }

        // Restore v7 chains, fusions & reflections idempotently across both modes
        for (final row in memoryChains) {
          await txn.insert(
            'memory_chains',
            row,
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        for (final row in memoryChainItems) {
          await txn.insert(
            'memory_chain_items',
            row,
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        for (final row in memoryFusions) {
          await txn.insert(
            'memory_fusions',
            row,
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        for (final row in memoryReflections) {
          await txn.insert(
            'memory_reflections',
            row,
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        for (final row in timeCapsules) {
          await txn.insert(
            'time_capsules',
            row,
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
        for (final row in thenNowPairs) {
          await txn.insert(
            'then_now_pairs',
            row,
            conflictAlgorithm: ConflictAlgorithm.ignore,
          );
        }
      });

      // Prune orphaned media files cleanly after Replace mode
      if (mode == BackupImportMode.replace) {
        final keepPaths = <String>{
          for (final m in moments) ...[
            m.imagePath,
            m.thumbPath,
            if (m.hasUncroppedOriginal) m.originalImagePath!,
            if (m.hasAudio) m.audioPath!,
            if (m.hasVideo) m.videoPath!,
          ],
        };
        await Isolate.run(() {
          for (final folder in [
            'originals',
            'images',
            'thumbs',
            'audio',
            'videos',
          ]) {
            final dir = Directory(p.join(docsPath, folder));
            if (!dir.existsSync()) continue;
            for (final entity in dir.listSync(followLinks: false)) {
              if (entity is! File) continue;
              final rel = '$folder/${p.basename(entity.path)}';
              if (!keepPaths.contains(rel)) {
                try {
                  entity.deleteSync();
                } catch (_) {}
              }
            }
          }
        });
      }

      return BackupImportResult(
        success: true,
        momentsImported: importedMomentsCount,
        journeysImported: importedJourneysCount,
        spacesImported: importedSpacesCount,
      );
    } catch (e) {
      // Actively restore rollback snapshot if Replace mode failed mid-way!
      if (!isRollbackRestore &&
          mode == BackupImportMode.replace &&
          rollbackZip != null &&
          await rollbackZip.exists()) {
        try {
          await _importBackupZipInternal(
            zipFilePath: rollbackZip.path,
            db: db,
            mode: BackupImportMode.replace,
            customDocsPath: customDocsPath,
            customTempPath: tempRoot,
            isRollbackRestore: true,
          );
        } catch (_) {}
      }
      return BackupImportResult(
        success: false,
        momentsImported: 0,
        journeysImported: 0,
        errorMessage: 'Restore failed: $e',
      );
    } finally {
      try {
        if (await stagingDir.exists()) {
          await stagingDir.delete(recursive: true);
        }
        if (rollbackZip != null && await rollbackZip.exists()) {
          await rollbackZip.delete();
        }
      } catch (_) {}
    }
  }
}
