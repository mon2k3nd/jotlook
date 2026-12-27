import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jotlook/data/db/jotlook_database.dart';
import 'package:jotlook/data/models/moment.dart';
import 'package:jotlook/data/repositories/moment_repository.dart';
import 'package:jotlook/services/backup_service.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('BackupManifest & streaming BackupService', () {
    test('round-trips JSON and validates checksum', () {
      final sampleBytes = utf8.encode('{"moments":[]}');
      final digest = BackupManifest.sha256Hex(sampleBytes);

      final manifest = BackupManifest(
        schemaVersion: 1,
        exportedAtUtc: '2026-12-20T08:00:00Z',
        momentCount: 3,
        journeyCount: 4,
        checksums: {'jotlook_data.json': digest},
      );

      final decoded = BackupManifest.fromJson(
        jsonDecode(jsonEncode(manifest.toJson())) as Map<String, dynamic>,
      );

      expect(decoded.schemaVersion, 1);
      expect(decoded.momentCount, 3);
      expect(decoded.journeyCount, 4);
      expect(
        decoded.checksums['jotlook_data.json'],
        BackupManifest.sha256Hex(sampleBytes),
      );
    });

    test('streaming ZIP export supports non-destructive Merge and clean Replace', () async {
      final root = await Directory.systemTemp.createTemp('jotlook_backup_test_');
      try {
        final docsA = Directory(p.join(root.path, 'docsA'));
        final docsB = Directory(p.join(root.path, 'docsB'));
        await Directory(p.join(docsA.path, 'images')).create(recursive: true);
        await Directory(p.join(docsA.path, 'thumbs')).create(recursive: true);
        await Directory(p.join(docsB.path, 'images')).create(recursive: true);
        await Directory(p.join(docsB.path, 'thumbs')).create(recursive: true);

        final dbA = await JotlookDatabase.open(
          customPath: p.join(root.path, 'a.db'),
        );
        final repoA = MomentRepository(dbA);

        await File(p.join(docsA.path, 'images', 'm1.jpg'))
            .writeAsBytes([0xFF, 0xD8, 1, 2, 3, 0xFF, 0xD9]);
        await File(p.join(docsA.path, 'thumbs', 'm1.jpg'))
            .writeAsBytes([0xFF, 0xD8, 4, 5, 0xFF, 0xD9]);

        await repoA.insertMoment(
          const Moment(
            id: 'm1',
            createdAt: 1766251200000,
            localDate: '2026-12-21',
            caption: 'Từ backup',
            imagePath: 'images/m1.jpg',
            thumbPath: 'thumbs/m1.jpg',
            updatedAt: 2000,
          ),
        );

        final zipPath = p.join(root.path, 'out.zip');
        final zipFile = await BackupService.instance.exportBackupZip(
          dbA,
          customDocsPath: docsA.path,
          customOutputPath: zipPath,
        );
        expect(await zipFile.exists(), isTrue);
        expect(await zipFile.length(), greaterThan(100));

        // Prepare DB B with an existing newer local moment m2 + orphan file
        final dbB = await JotlookDatabase.open(
          customPath: p.join(root.path, 'b.db'),
        );
        final repoB = MomentRepository(dbB);
        await File(p.join(docsB.path, 'images', 'm2.jpg'))
            .writeAsBytes([0xFF, 0xD8, 9, 9, 0xFF, 0xD9]);
        await File(p.join(docsB.path, 'thumbs', 'm2.jpg'))
            .writeAsBytes([0xFF, 0xD8, 8, 8, 0xFF, 0xD9]);
        await repoB.insertMoment(
          const Moment(
            id: 'm2',
            createdAt: 1766337600000,
            localDate: '2026-12-22',
            caption: 'Ảnh mới chụp',
            imagePath: 'images/m2.jpg',
            thumbPath: 'thumbs/m2.jpg',
            updatedAt: 3000,
          ),
        );

        // 1. MERGE mode must keep m2 AND add m1
        final mergeRes = await BackupService.instance.importBackupZip(
          zipFilePath: zipFile.path,
          db: dbB,
          mode: BackupImportMode.merge,
          customDocsPath: docsB.path,
          customTempPath: root.path,
        );
        expect(mergeRes.success, isTrue);
        expect(mergeRes.momentsImported, 1);
        final afterMerge = await repoB.getAll();
        expect(afterMerge.map((m) => m.id).toSet(), {'m1', 'm2'});
        expect(File(p.join(docsB.path, 'images', 'm1.jpg')).existsSync(), isTrue);

        // 2. REPLACE mode must leave only m1 AND prune orphan m2.jpg!
        final replaceRes = await BackupService.instance.importBackupZip(
          zipFilePath: zipFile.path,
          db: dbB,
          mode: BackupImportMode.replace,
          customDocsPath: docsB.path,
          customTempPath: root.path,
        );
        expect(replaceRes.success, isTrue);
        final afterReplace = await repoB.getAll();
        expect(afterReplace.map((m) => m.id).toList(), ['m1']);
        expect(
          File(p.join(docsB.path, 'images', 'm2.jpg')).existsSync(),
          isFalse,
        );

        await dbA.close();
        await dbB.close();
      } finally {
        await root.delete(recursive: true);
      }
    });
  });
}
