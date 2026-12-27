import 'dart:typed_data';

import 'package:exif/exif.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jotlook/core/utils/jotlook_jpeg_metadata.dart';
import 'package:jotlook/core/utils/organic_blob.dart';

void main() {
  group('JotlookJpegMetadataCodec & OrganicBlobSpec serialization', () {
    Uint8List buildMinimalValidJpeg() {
      // SOI + APP0 (JFIF len 6) + SOS (len 4) + dummy scan data + EOI
      return Uint8List.fromList([
        0xFF, 0xD8, // SOI
        0xFF, 0xE0, 0x00, 0x06, 0x4A, 0x46, 0x49, 0x46, // APP0
        0xFF, 0xDA, 0x00, 0x04, 0x01, 0x02, // SOS
        0xAA, 0xBB, 0xCC, 0xDD, // scan entropy bytes
        0xFF, 0xD9, // EOI
      ]);
    }

    test('round-trips complete JotlookEmbeddedMeta + OrganicBlobSpec in JPEG COM segment', () {
      final blob = OrganicBlobSpec.random(42);
      final blobJson = blob.toJsonString();
      final decodedBlob = OrganicBlobSpec.fromJsonString(blobJson);
      expect(decodedBlob, isNotNull);
      expect(decodedBlob!.radialScales.length, blob.radialScales.length);
      expect(decodedBlob.rotationRadians, closeTo(blob.rotationRadians, 1e-3));

      final meta = JotlookEmbeddedMeta(
        id: 'moment-uuid-001',
        createdAt: 1766251200000,
        localDate: '2026-12-21',
        caption: 'Cà phê sáng bên hồ Tây',
        blobSpecJson: blobJson,
        journeyId: 'journey_food',
        journeyName: 'Ăn uống',
        journeyIcon: '3d:🍜',
        lat: 21.0583,
        lng: 105.8224,
        locationLabel: 'Tây Hồ, Hà Nội',
        rating: 5,
        cost: 55000,
        cameraLens: 'rear',
        zoomRatio: 1.5,
        flashMode: 'auto',
      );

      final jpeg = buildMinimalValidJpeg();
      final embedded = JotlookJpegMetadataCodec.embedMetadata(jpeg, meta);
      final extracted = JotlookJpegMetadataCodec.extractMetadata(embedded);

      expect(extracted, isNotNull);
      expect(extracted!.id, meta.id);
      expect(extracted.createdAt, meta.createdAt);
      expect(extracted.localDate, meta.localDate);
      expect(extracted.caption, meta.caption);
      expect(extracted.blobSpecJson, meta.blobSpecJson);
      expect(extracted.journeyId, 'journey_food');
      expect(extracted.journeyName, 'Ăn uống');
      expect(extracted.journeyIcon, '3d:🍜');
      expect(extracted.lat, closeTo(21.0583, 1e-4));
      expect(extracted.lng, closeTo(105.8224, 1e-4));
      expect(extracted.locationLabel, 'Tây Hồ, Hà Nội');
      expect(extracted.rating, 5);
      expect(extracted.cost, 55000);
      expect(extracted.cameraLens, 'rear');
      expect(extracted.zoomRatio, 1.5);
      expect(extracted.flashMode, 'auto');
    });

    test('writes standard readable EXIF APP1 (DateTimeOriginal + GPS) and respects hideLocation', () async {
      final jpeg = buildMinimalValidJpeg();
      const withGps = JotlookEmbeddedMeta(
        id: 'exif-test-1',
        createdAt: 1766251200000,
        localDate: '2026-12-21',
        caption: 'Hồ Tây',
        lat: 21.0583,
        lng: 105.8224,
      );
      final embedded = JotlookJpegMetadataCodec.embedMetadata(jpeg, withGps);
      final tags = await readExifFromBytes(embedded);

      expect(tags['Image Software']?.printable, 'Jotlook');
      expect(tags['EXIF DateTimeOriginal']?.printable, isNotNull);
      expect(tags['GPS GPSLatitudeRef']?.printable, 'N');
      expect(tags['GPS GPSLongitudeRef']?.printable, 'E');
      expect(tags['GPS GPSLatitude']?.values.length, 3);
      expect(tags['GPS GPSLongitude']?.values.length, 3);

      // When hideLocation is true, GPS IFD must be omitted from standard EXIF
      const hiddenGps = JotlookEmbeddedMeta(
        id: 'exif-test-1',
        createdAt: 1766251200000,
        localDate: '2026-12-21',
        caption: 'Riêng tư',
        lat: 21.0583,
        lng: 105.8224,
        hideLocation: true,
      );
      final stripped = JotlookJpegMetadataCodec.embedMetadata(embedded, hiddenGps);
      final strippedTags = await readExifFromBytes(stripped);
      expect(strippedTags['EXIF DateTimeOriginal']?.printable, isNotNull);
      expect(strippedTags['GPS GPSLatitude'], isNull);
    });

    test('re-embedding replaces previous EXIF & JOTLOOK_META_V1 cleanly without duplicating segments', () {
      final jpeg = buildMinimalValidJpeg();
      const first = JotlookEmbeddedMeta(
        id: 'm1',
        createdAt: 1766251200000,
        localDate: '2026-12-21',
        caption: '',
      );
      final once = JotlookJpegMetadataCodec.embedMetadata(jpeg, first);

      const updated = JotlookEmbeddedMeta(
        id: 'm1',
        createdAt: 1766251200000,
        localDate: '2026-12-21',
        caption: 'Đã thêm ghi chú sau khi chụp!',
        locationLabel: 'Ba Đình, Hà Nội',
      );
      final twice = JotlookJpegMetadataCodec.embedMetadata(once, updated);
      final extracted = JotlookJpegMetadataCodec.extractMetadata(twice);

      expect(extracted, isNotNull);
      expect(extracted!.caption, 'Đã thêm ghi chú sau khi chụp!');
      expect(extracted.locationLabel, 'Ba Đình, Hà Nội');
      // Verify EOI marker at the very end stayed intact
      expect(twice[twice.length - 2], 0xFF);
      expect(twice[twice.length - 1], 0xD9);
      // Re-embedding should not grow unboundedly
      final thrice = JotlookJpegMetadataCodec.embedMetadata(twice, updated);
      expect(thrice.length, twice.length);
    });
  });
}
