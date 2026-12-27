import 'dart:convert';
import 'dart:typed_data';

import '../../data/models/journey.dart';
import '../../data/models/moment.dart';

/// Complete self-contained Jotlook photo payload embedded directly inside a
/// JPEG `COM` (`0xFF 0xFE`) segment so every saved photo carries 100% of its
/// authentic capture data (timestamp, organic lens cut shape, GPS, location,
/// caption, tag, camera lens/zoom/flash, rating, cost, metric) across app
/// uninstalls & reinstalls with ZERO server dependency!
class JotlookEmbeddedMeta {
  const JotlookEmbeddedMeta({
    required this.id,
    required this.createdAt,
    required this.localDate,
    required this.caption,
    this.blobSpecJson,
    this.journeyId,
    this.journeyName,
    this.journeyIcon,
    this.lat,
    this.lng,
    this.locationLabel,
    this.hideLocation = false,
    this.rating,
    this.cost,
    this.metricValue,
    this.isDayCover = false,
    this.cameraLens,
    this.zoomRatio,
    this.flashMode,
    this.unlockAt,
    this.dominantColor,
    this.updatedAt,
  });

  final String id;
  final int createdAt;
  final String localDate;
  final String caption;
  final String? blobSpecJson;
  final String? journeyId;
  final String? journeyName;
  final String? journeyIcon;
  final double? lat;
  final double? lng;
  final String? locationLabel;
  final bool hideLocation;
  final int? rating;
  final double? cost;
  final double? metricValue;
  final bool isDayCover;
  final String? cameraLens;
  final double? zoomRatio;
  final String? flashMode;
  final int? unlockAt;
  final int? dominantColor;
  final int? updatedAt;

  factory JotlookEmbeddedMeta.fromMoment(Moment m, {Journey? journey}) {
    return JotlookEmbeddedMeta(
      id: m.id,
      createdAt: m.createdAt,
      localDate: m.localDate,
      caption: m.caption,
      blobSpecJson: m.blobSpecJson,
      journeyId: m.journeyId,
      journeyName: journey?.name,
      journeyIcon: journey?.iconName,
      lat: m.lat,
      lng: m.lng,
      locationLabel: m.locationLabel,
      hideLocation: m.hideLocation,
      rating: m.rating,
      cost: m.cost,
      metricValue: m.metricValue,
      isDayCover: m.isDayCover,
      cameraLens: m.cameraLens,
      zoomRatio: m.zoomRatio,
      flashMode: m.flashMode,
      unlockAt: m.unlockAt,
      dominantColor: m.dominantColor,
      updatedAt: m.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'v': 1,
      'app': 'jotlook',
      'id': id,
      'createdAt': createdAt,
      'localDate': localDate,
      'caption': caption,
      if (blobSpecJson != null) 'blob': blobSpecJson,
      if (journeyId != null) 'journeyId': journeyId,
      if (journeyName != null) 'journeyName': journeyName,
      if (journeyIcon != null) 'journeyIcon': journeyIcon,
      if (!hideLocation && lat != null) 'lat': lat,
      if (!hideLocation && lng != null) 'lng': lng,
      if (!hideLocation && locationLabel != null)
        'locationLabel': locationLabel,
      if (hideLocation) 'hideLocation': true,
      if (rating != null) 'rating': rating,
      if (cost != null) 'cost': cost,
      if (metricValue != null) 'metricValue': metricValue,
      if (isDayCover) 'isDayCover': true,
      if (cameraLens != null) 'cameraLens': cameraLens,
      if (zoomRatio != null) 'zoomRatio': zoomRatio,
      if (flashMode != null) 'flashMode': flashMode,
      if (unlockAt != null) 'unlockAt': unlockAt,
      if (dominantColor != null) 'dominantColor': dominantColor,
      if (updatedAt != null) 'updatedAt': updatedAt,
    };
  }

  static JotlookEmbeddedMeta? fromJson(Map<String, dynamic> json) {
    final id = json['id'] as String?;
    final createdAt = (json['createdAt'] as num?)?.toInt();
    final localDate = json['localDate'] as String?;
    if (id == null || createdAt == null || localDate == null) return null;

    return JotlookEmbeddedMeta(
      id: id,
      createdAt: createdAt,
      localDate: localDate,
      caption: (json['caption'] as String?) ?? '',
      blobSpecJson: json['blob'] as String?,
      journeyId: json['journeyId'] as String?,
      journeyName: json['journeyName'] as String?,
      journeyIcon: json['journeyIcon'] as String?,
      lat: (json['lat'] as num?)?.toDouble(),
      lng: (json['lng'] as num?)?.toDouble(),
      locationLabel: json['locationLabel'] as String?,
      hideLocation: (json['hideLocation'] as bool?) ?? false,
      rating: (json['rating'] as num?)?.toInt(),
      cost: (json['cost'] as num?)?.toDouble(),
      metricValue: (json['metricValue'] as num?)?.toDouble(),
      isDayCover: (json['isDayCover'] as bool?) ?? false,
      cameraLens: json['cameraLens'] as String?,
      zoomRatio: (json['zoomRatio'] as num?)?.toDouble(),
      flashMode: json['flashMode'] as String?,
      unlockAt: (json['unlockAt'] as num?)?.toInt(),
      dominantColor: (json['dominantColor'] as num?)?.toInt(),
      updatedAt: (json['updatedAt'] as num?)?.toInt(),
    );
  }
}

/// Lossless JPEG metadata codec embedding BOTH:
/// 1. Standard EXIF APP1 (`0xFF 0xE1`) — `Orientation=1`, `Software=Jotlook`,
///    `DateTimeOriginal` & `GPSLatitude/Longitude` (so Google Photos, Apple
///    Photos, Samsung Gallery, and desktop viewers show authentic capture time
///    and map location out-of-the-box!).
/// 2. Self-contained `JOTLOOK_META_V1` COM (`0xFF 0xFE`) segment — preserving
///    exact organic lens shape, caption, tag, rating/cost/metric across
///    reinstalls with zero pixel re-encoding!
class JotlookJpegMetadataCodec {
  JotlookJpegMetadataCodec._();

  static const String _magicPrefix = 'JOTLOOK_META_V1:';
  static final Uint8List _magicBytes =
      Uint8List.fromList(utf8.encode(_magicPrefix));
  static final Uint8List _exifHeader =
      Uint8List.fromList([0x45, 0x78, 0x69, 0x66, 0x00, 0x00]); // "Exif\0\0"

  /// Builds a standard big-endian TIFF EXIF APP1 payload (`Exif\0\0...`)
  /// containing Orientation, Software, DateTime/DateTimeOriginal/Digitized,
  /// and (when visible) GPS latitude/longitude rationals.
  static Uint8List buildStandardExifPayload(JotlookEmbeddedMeta meta) {
    final dt = DateTime.fromMillisecondsSinceEpoch(
      meta.createdAt,
      isUtc: true,
    ).toLocal();
    String p2(int n) => n.toString().padLeft(2, '0');
    final dateAscii =
        '${dt.year.toString().padLeft(4, '0')}:${p2(dt.month)}:${p2(dt.day)} '
        '${p2(dt.hour)}:${p2(dt.minute)}:${p2(dt.second)}\x00';
    final dateBytes = Uint8List.fromList(utf8.encode(dateAscii)); // 20 bytes
    final softwareBytes = Uint8List.fromList(utf8.encode('Jotlook\x00')); // 8 bytes

    final hasGps = !meta.hideLocation &&
        meta.lat != null &&
        meta.lng != null &&
        meta.lat!.isFinite &&
        meta.lng!.isFinite;

    // Layout offsets within TIFF block (starting after "Exif\0\0"):
    // [0..7]   TIFF header ("MM", 0x002A, IFD0 offset = 8)
    // IFD0: 2 + count*12 + 4 bytes
    final ifd0Count = hasGps ? 5 : 4;
    const ifd0Offset = 8;
    final ifd0Size = 2 + ifd0Count * 12 + 4;

    // IFD0 out-of-line data: Software (8B) + DateTime (20B)
    final softwareOffset = ifd0Offset + ifd0Size;
    final dateTime0Offset = softwareOffset + softwareBytes.length;

    // Exif SubIFD: 2 entries (DateTimeOriginal, DateTimeDigitized)
    final exifIfdOffset = dateTime0Offset + dateBytes.length;
    const exifIfdSize = 2 + 2 * 12 + 4;
    final dateOrigOffset = exifIfdOffset + exifIfdSize;
    final dateDigiOffset = dateOrigOffset + dateBytes.length;

    // Optional GPS SubIFD: 5 entries (Version, LatRef, Lat, LngRef, Lng)
    final gpsIfdOffset = dateDigiOffset + dateBytes.length;
    const gpsIfdSize = 2 + 5 * 12 + 4;
    final gpsLatDataOffset = gpsIfdOffset + gpsIfdSize;
    final gpsLngDataOffset = gpsLatDataOffset + 24;

    final tiff = BytesBuilder(copy: false);
    void u16(int v) {
      tiff.addByte((v >> 8) & 0xFF);
      tiff.addByte(v & 0xFF);
    }

    void u32(int v) {
      tiff.addByte((v >> 24) & 0xFF);
      tiff.addByte((v >> 16) & 0xFF);
      tiff.addByte((v >> 8) & 0xFF);
      tiff.addByte(v & 0xFF);
    }

    void ifdEntry(int tag, int type, int count, int valueOrOffset) {
      u16(tag);
      u16(type);
      u32(count);
      u32(valueOrOffset);
    }

    void writeDmsRational(double degDecimal) {
      final abs = degDecimal.abs();
      final d = abs.floor();
      final remMin = (abs - d) * 60.0;
      final m = remMin.floor();
      final secScaled = ((remMin - m) * 60.0 * 10000.0).round().clamp(0, 599999);
      u32(d);
      u32(1);
      u32(m);
      u32(1);
      u32(secScaled);
      u32(10000);
    }

    // TIFF header: Big-Endian "MM", 42, IFD0 @ 8
    tiff.add([0x4D, 0x4D, 0x00, 0x2A]);
    u32(ifd0Offset);

    // IFD0 (tags strictly sorted ascending!)
    u16(ifd0Count);
    // 0x0112 Orientation (SHORT=3, count=1, value=1 left-aligned in 4B -> 0x00010000)
    ifdEntry(0x0112, 3, 1, 0x00010000);
    // 0x0131 Software (ASCII=2)
    ifdEntry(0x0131, 2, softwareBytes.length, softwareOffset);
    // 0x0132 DateTime (ASCII=2)
    ifdEntry(0x0132, 2, dateBytes.length, dateTime0Offset);
    // 0x8769 ExifIFDPointer (LONG=4)
    ifdEntry(0x8769, 4, 1, exifIfdOffset);
    if (hasGps) {
      // 0x8825 GPSInfoIFDPointer (LONG=4)
      ifdEntry(0x8825, 4, 1, gpsIfdOffset);
    }
    u32(0); // next IFD = none

    // IFD0 payload
    tiff.add(softwareBytes);
    tiff.add(dateBytes);

    // Exif SubIFD
    u16(2);
    ifdEntry(0x9003, 2, dateBytes.length, dateOrigOffset); // DateTimeOriginal
    ifdEntry(0x9004, 2, dateBytes.length, dateDigiOffset); // DateTimeDigitized
    u32(0);
    tiff.add(dateBytes);
    tiff.add(dateBytes);

    // GPS SubIFD
    if (hasGps) {
      final latRefByte = meta.lat! >= 0 ? 0x4E : 0x53; // 'N' or 'S'
      final lngRefByte = meta.lng! >= 0 ? 0x45 : 0x57; // 'E' or 'W'
      u16(5);
      // 0x0000 GPSVersionID (BYTE=1, count=4 -> [2, 3, 0, 0])
      ifdEntry(0x0000, 1, 4, 0x02030000);
      // 0x0001 GPSLatitudeRef (ASCII=2, count=2 -> inline [ref, 0, 0, 0])
      ifdEntry(0x0001, 2, 2, latRefByte << 24);
      // 0x0002 GPSLatitude (RATIONAL=5, count=3)
      ifdEntry(0x0002, 5, 3, gpsLatDataOffset);
      // 0x0003 GPSLongitudeRef (ASCII=2, count=2)
      ifdEntry(0x0003, 2, 2, lngRefByte << 24);
      // 0x0004 GPSLongitude (RATIONAL=5, count=3)
      ifdEntry(0x0004, 5, 3, gpsLngDataOffset);
      u32(0);
      writeDmsRational(meta.lat!);
      writeDmsRational(meta.lng!);
    }

    final payload = BytesBuilder(copy: false)
      ..add(_exifHeader)
      ..add(tiff.toBytes());
    return payload.toBytes();
  }

  /// Inserts (or replaces) standard EXIF APP1 (`0xFF 0xE1`) and `JOTLOOK_META_V1`
  /// JPEG `COM` (`0xFF 0xFE`) right after SOI (`FF D8`) without re-encoding pixels.
  static Uint8List embedMetadata(
    Uint8List jpegBytes,
    JotlookEmbeddedMeta meta,
  ) {
    if (jpegBytes.length < 4 || jpegBytes[0] != 0xFF || jpegBytes[1] != 0xD8) {
      return jpegBytes;
    }

    final payloadStr = '$_magicPrefix${jsonEncode(meta.toJson())}';
    final payloadBytes = utf8.encode(payloadStr);
    final segLen = payloadBytes.length + 2;
    if (segLen > 0xFFFF) return jpegBytes;

    final exifPayload = buildStandardExifPayload(meta);
    final exifSegLen = exifPayload.length + 2;

    final out = BytesBuilder(copy: false);
    // SOI
    out.addByte(0xFF);
    out.addByte(0xD8);
    // Fresh standard EXIF APP1 segment (DateTimeOriginal + GPS + Orientation=1)
    if (exifSegLen <= 0xFFFF) {
      out.addByte(0xFF);
      out.addByte(0xE1);
      out.addByte((exifSegLen >> 8) & 0xFF);
      out.addByte(exifSegLen & 0xFF);
      out.add(exifPayload);
    }
    // Fresh JOTLOOK_META_V1 COM segment
    out.addByte(0xFF);
    out.addByte(0xFE);
    out.addByte((segLen >> 8) & 0xFF);
    out.addByte(segLen & 0xFF);
    out.add(payloadBytes);

    // Copy remaining segments, skipping older Exif APP1 or JOTLOOK_META_V1 COM
    var offset = 2;
    while (offset + 1 < jpegBytes.length) {
      if (jpegBytes[offset] != 0xFF) {
        out.add(jpegBytes.sublist(offset));
        break;
      }
      final marker = jpegBytes[offset + 1];
      // Start of Scan (0xDA) or EOI (0xD9): copy the entire rest verbatim
      if (marker == 0xDA || marker == 0xD9) {
        out.add(jpegBytes.sublist(offset));
        break;
      }
      // Standalone markers without length (RST0..RST7, TEM)
      if ((marker >= 0xD0 && marker <= 0xD7) || marker == 0x01) {
        out.addByte(0xFF);
        out.addByte(marker);
        offset += 2;
        continue;
      }
      if (offset + 3 >= jpegBytes.length) {
        out.add(jpegBytes.sublist(offset));
        break;
      }
      final len = (jpegBytes[offset + 2] << 8) | jpegBytes[offset + 3];
      final end = offset + 2 + len;
      if (len < 2 || end > jpegBytes.length) {
        out.add(jpegBytes.sublist(offset));
        break;
      }
      final segDataLen = end - (offset + 4);
      final isOldExifApp1 = marker == 0xE1 &&
          _startsWithBytes(jpegBytes, offset + 4, segDataLen, _exifHeader);
      final isOldJotlookCom = marker == 0xFE &&
          _startsWithBytes(jpegBytes, offset + 4, segDataLen, _magicBytes);
      if (!isOldExifApp1 && !isOldJotlookCom) {
        out.add(jpegBytes.sublist(offset, end));
      }
      offset = end;
    }

    return out.toBytes();
  }

  /// Losslessly strips ALL EXIF/XMP (APP1 `0xE1`), IPTC (APP13 `0xED`), and
  /// comment (COM `0xFE`, including `JOTLOOK_META_V1`) segments from a JPEG
  /// without re-encoding pixels. Used before exporting `.jotlook` capsules,
  /// PDFs, or redacted shares so raw GPS/EXIF NEVER leaks out of the app.
  static Uint8List stripAllMetadata(Uint8List jpegBytes) {
    if (jpegBytes.length < 4 || jpegBytes[0] != 0xFF || jpegBytes[1] != 0xD8) {
      return jpegBytes;
    }
    final out = BytesBuilder(copy: false)
      ..addByte(0xFF)
      ..addByte(0xD8);
    var offset = 2;
    while (offset + 1 < jpegBytes.length) {
      if (jpegBytes[offset] != 0xFF) {
        out.add(jpegBytes.sublist(offset));
        break;
      }
      final marker = jpegBytes[offset + 1];
      if (marker == 0xDA || marker == 0xD9) {
        out.add(jpegBytes.sublist(offset));
        break;
      }
      if ((marker >= 0xD0 && marker <= 0xD7) || marker == 0x01) {
        out.addByte(0xFF);
        out.addByte(marker);
        offset += 2;
        continue;
      }
      if (offset + 3 >= jpegBytes.length) {
        out.add(jpegBytes.sublist(offset));
        break;
      }
      final len = (jpegBytes[offset + 2] << 8) | jpegBytes[offset + 3];
      final end = offset + 2 + len;
      if (len < 2 || end > jpegBytes.length) {
        out.add(jpegBytes.sublist(offset));
        break;
      }
      final shouldStrip = marker == 0xE1 || marker == 0xED || marker == 0xFE;
      if (!shouldStrip) {
        out.add(jpegBytes.sublist(offset, end));
      }
      offset = end;
    }
    return out.toBytes();
  }

  /// Fast header-only scan extracting [JotlookEmbeddedMeta] if present.
  static JotlookEmbeddedMeta? extractMetadata(Uint8List jpegBytes) {
    if (jpegBytes.length < 4 || jpegBytes[0] != 0xFF || jpegBytes[1] != 0xD8) {
      return null;
    }

    var offset = 2;
    while (offset + 3 < jpegBytes.length) {
      if (jpegBytes[offset] != 0xFF) break;
      final marker = jpegBytes[offset + 1];
      if (marker == 0xDA || marker == 0xD9) break;
      if ((marker >= 0xD0 && marker <= 0xD7) || marker == 0x01) {
        offset += 2;
        continue;
      }
      final len = (jpegBytes[offset + 2] << 8) | jpegBytes[offset + 3];
      final end = offset + 2 + len;
      if (len < 2 || end > jpegBytes.length) break;

      if (marker == 0xFE) {
        final dataStart = offset + 4;
        final dataLen = end - dataStart;
        if (_startsWithBytes(jpegBytes, dataStart, dataLen, _magicBytes)) {
          try {
            final jsonText = utf8.decode(
              jpegBytes.sublist(dataStart + _magicBytes.length, end),
            );
            final decoded = jsonDecode(jsonText);
            if (decoded is Map<String, dynamic>) {
              return JotlookEmbeddedMeta.fromJson(decoded);
            }
          } catch (_) {
            return null;
          }
        }
      }
      offset = end;
    }
    return null;
  }

  static bool _startsWithBytes(
    Uint8List bytes,
    int start,
    int len,
    Uint8List prefix,
  ) {
    if (len < prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[start + i] != prefix[i]) return false;
    }
    return true;
  }
}
