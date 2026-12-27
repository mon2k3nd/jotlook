import 'dart:convert';
import 'dart:typed_data';

class _Mp4Box {
  const _Mp4Box({
    required this.type,
    required this.start,
    required this.headerSize,
    required this.end,
  });

  final String type;
  final int start;
  final int headerSize;
  final int end;

  int get payloadStart => start + headerSize;
  int get payloadLength => end - payloadStart;
  int get totalLength => end - start;
}

class _ByteRange {
  const _ByteRange(this.start, this.end);

  final int start;
  final int end;

  bool overlaps(_ByteRange other) => start < other.end && other.start < end;
}

class Mp4InspectResult {
  const Mp4InspectResult({
    required this.isValidMp4,
    required this.hasVideoTrack,
    required this.hasAudioTrack,
    required this.audioTrackCount,
    required this.isFragmented,
    this.errorReason,
  });

  final bool isValidMp4;
  final bool hasVideoTrack;
  final bool hasAudioTrack;
  final int audioTrackCount;
  final bool isFragmented;
  final String? errorReason;
}

class Mp4StripResult {
  const Mp4StripResult({
    required this.supported,
    required this.strippedAudioTracks,
    this.sanitizedBytes,
    this.reason,
  });

  factory Mp4StripResult.unsupported(String reason) => Mp4StripResult(
        supported: false,
        strippedAudioTracks: 0,
        reason: reason,
      );

  factory Mp4StripResult.ok({
    required Uint8List bytes,
    required int strippedAudioTracks,
  }) =>
      Mp4StripResult(
        supported: true,
        strippedAudioTracks: strippedAudioTracks,
        sanitizedBytes: bytes,
      );

  final bool supported;
  final int strippedAudioTracks;
  final Uint8List? sanitizedBytes;
  final String? reason;
}

/// Pure-Dart ISO-BMFF (ISO/IEC 14496-12) MP4 audio track inspector & sanitizer.
///
/// Used when exporting `.jotlook` Capsules with `includeAudio == false`:
/// - Non-destructively inspects every `trak` inside `moov` without mutating
///   source media bytes.
/// - Zeroes every audio sample byte range inside `mdat` (using exact `stco`/
///   `co64` + `stsc` + `stsz` tables) AND replaces each `soun` `trak` box with
///   an equal-size `free` box so video chunk offsets never shift.
/// - Default-deny: if an MP4 is fragmented (`mvex`/`moof`), malformed, or has
///   unverifiable sample tables, returns [Mp4StripResult.unsupported] so the
///   caller NEVER silently ships audio when audio was turned OFF.
class Mp4AudioSanitizer {
  const Mp4AudioSanitizer._();

  static List<_Mp4Box>? _parseChildBoxes(
    Uint8List bytes,
    int rangeStart,
    int rangeEnd,
  ) {
    final boxes = <_Mp4Box>[];
    final bd = ByteData.sublistView(bytes);
    var pos = rangeStart;
    while (pos < rangeEnd) {
      if (rangeEnd - pos < 8) return null;
      final size32 = bd.getUint32(pos, Endian.big);
      final type = latin1.decode(bytes.sublist(pos + 4, pos + 8));
      int headerSize = 8;
      int boxSize;
      if (size32 == 0) {
        boxSize = rangeEnd - pos;
      } else if (size32 == 1) {
        if (rangeEnd - pos < 16) return null;
        final size64 = bd.getUint64(pos + 8, Endian.big);
        headerSize = 16;
        boxSize = size64;
      } else {
        boxSize = size32;
      }
      if (boxSize < headerSize || pos + boxSize > rangeEnd) {
        return null;
      }
      boxes.add(
        _Mp4Box(
          type: type,
          start: pos,
          headerSize: headerSize,
          end: pos + boxSize,
        ),
      );
      pos += boxSize;
    }
    return boxes;
  }

  static _Mp4Box? _findFirst(List<_Mp4Box> boxes, String type) {
    for (final b in boxes) {
      if (b.type == type) return b;
    }
    return null;
  }

  static String? _readTrackHandlerType(Uint8List bytes, _Mp4Box trakBox) {
    final trakChildren = _parseChildBoxes(
      bytes,
      trakBox.payloadStart,
      trakBox.end,
    );
    if (trakChildren == null) return null;
    final mdia = _findFirst(trakChildren, 'mdia');
    if (mdia == null) return null;
    final mdiaChildren = _parseChildBoxes(bytes, mdia.payloadStart, mdia.end);
    if (mdiaChildren == null) return null;
    final hdlr = _findFirst(mdiaChildren, 'hdlr');
    if (hdlr == null || hdlr.payloadLength < 12) return null;
    return latin1.decode(
      bytes.sublist(hdlr.payloadStart + 8, hdlr.payloadStart + 12),
    );
  }

  /// Extracts exact byte ranges of every sample in [trakBox] from `stbl`.
  /// Returns `null` if tables are missing, truncated, or inconsistent.
  static List<_ByteRange>? _extractTrackSampleRanges(
    Uint8List bytes,
    _Mp4Box trakBox,
  ) {
    final trakChildren = _parseChildBoxes(
      bytes,
      trakBox.payloadStart,
      trakBox.end,
    );
    if (trakChildren == null) return null;
    final mdia = _findFirst(trakChildren, 'mdia');
    if (mdia == null) return null;
    final mdiaChildren = _parseChildBoxes(bytes, mdia.payloadStart, mdia.end);
    if (mdiaChildren == null) return null;
    final minf = _findFirst(mdiaChildren, 'minf');
    if (minf == null) return null;
    final minfChildren = _parseChildBoxes(bytes, minf.payloadStart, minf.end);
    if (minfChildren == null) return null;
    final stbl = _findFirst(minfChildren, 'stbl');
    if (stbl == null) return null;
    final stblChildren = _parseChildBoxes(bytes, stbl.payloadStart, stbl.end);
    if (stblChildren == null) return null;

    final stsc = _findFirst(stblChildren, 'stsc');
    final stsz = _findFirst(stblChildren, 'stsz');
    final stco = _findFirst(stblChildren, 'stco');
    final co64 = _findFirst(stblChildren, 'co64');
    if (stsc == null || stsz == null || (stco == null && co64 == null)) {
      return null;
    }

    final bd = ByteData.sublistView(bytes);

    // 1. Parse chunk offsets (stco or co64)
    final chunkOffsets = <int>[];
    if (stco != null) {
      if (stco.payloadLength < 8) return null;
      final count = bd.getUint32(stco.payloadStart + 4, Endian.big);
      if (stco.payloadLength < 8 + count * 4) return null;
      for (var i = 0; i < count; i++) {
        chunkOffsets.add(bd.getUint32(stco.payloadStart + 8 + i * 4, Endian.big));
      }
    } else if (co64 != null) {
      if (co64.payloadLength < 8) return null;
      final count = bd.getUint32(co64.payloadStart + 4, Endian.big);
      if (co64.payloadLength < 8 + count * 8) return null;
      for (var i = 0; i < count; i++) {
        chunkOffsets.add(bd.getUint64(co64.payloadStart + 8 + i * 8, Endian.big));
      }
    }

    // 2. Parse sample sizes (stsz)
    if (stsz.payloadLength < 12) return null;
    final defaultSampleSize = bd.getUint32(stsz.payloadStart + 4, Endian.big);
    final sampleCount = bd.getUint32(stsz.payloadStart + 8, Endian.big);
    final sampleSizes = <int>[];
    if (defaultSampleSize > 0) {
      for (var i = 0; i < sampleCount; i++) {
        sampleSizes.add(defaultSampleSize);
      }
    } else {
      if (stsz.payloadLength < 12 + sampleCount * 4) return null;
      for (var i = 0; i < sampleCount; i++) {
        sampleSizes.add(
          bd.getUint32(stsz.payloadStart + 12 + i * 4, Endian.big),
        );
      }
    }

    if (sampleCount == 0) return const [];

    // 3. Parse sample-to-chunk runs (stsc)
    if (stsc.payloadLength < 8) return null;
    final entryCount = bd.getUint32(stsc.payloadStart + 4, Endian.big);
    if (entryCount == 0 || stsc.payloadLength < 8 + entryCount * 12) {
      return null;
    }
    final stscFirstChunk = <int>[];
    final stscSamplesPerChunk = <int>[];
    for (var i = 0; i < entryCount; i++) {
      final base = stsc.payloadStart + 8 + i * 12;
      stscFirstChunk.add(bd.getUint32(base, Endian.big));
      stscSamplesPerChunk.add(bd.getUint32(base + 4, Endian.big));
    }

    // 4. Resolve each chunk's sample byte spans
    final ranges = <_ByteRange>[];
    var sampleIdx = 0;
    for (var chunkOneBased = 1;
        chunkOneBased <= chunkOffsets.length && sampleIdx < sampleCount;
        chunkOneBased++) {
      // Find active stsc rule for chunkOneBased
      var spc = stscSamplesPerChunk.first;
      for (var r = 0; r < entryCount; r++) {
        if (stscFirstChunk[r] <= chunkOneBased) {
          spc = stscSamplesPerChunk[r];
        } else {
          break;
        }
      }
      var offset = chunkOffsets[chunkOneBased - 1];
      for (var s = 0; s < spc && sampleIdx < sampleCount; s++) {
        final sz = sampleSizes[sampleIdx++];
        if (offset < 0 || offset + sz > bytes.length) return null;
        if (sz > 0) {
          ranges.add(_ByteRange(offset, offset + sz));
        }
        offset += sz;
      }
    }
    if (sampleIdx != sampleCount) return null;
    return ranges;
  }

  static Mp4InspectResult inspectMp4Bytes(Uint8List bytes) {
    final top = _parseChildBoxes(bytes, 0, bytes.length);
    if (top == null || top.isEmpty) {
      return const Mp4InspectResult(
        isValidMp4: false,
        hasVideoTrack: false,
        hasAudioTrack: false,
        audioTrackCount: 0,
        isFragmented: false,
        errorReason: 'Invalid ISO-BMFF top-level box structure.',
      );
    }
    final ftyp = _findFirst(top, 'ftyp');
    final moov = _findFirst(top, 'moov');
    if (ftyp == null || moov == null) {
      return const Mp4InspectResult(
        isValidMp4: false,
        hasVideoTrack: false,
        hasAudioTrack: false,
        audioTrackCount: 0,
        isFragmented: false,
        errorReason: 'Missing ftyp or moov box.',
      );
    }
    final moovChildren = _parseChildBoxes(bytes, moov.payloadStart, moov.end);
    if (moovChildren == null) {
      return const Mp4InspectResult(
        isValidMp4: false,
        hasVideoTrack: false,
        hasAudioTrack: false,
        audioTrackCount: 0,
        isFragmented: false,
        errorReason: 'Malformed moov container.',
      );
    }
    final hasMoof = top.any((b) => b.type == 'moof');
    final hasMvex = moovChildren.any((b) => b.type == 'mvex');
    var hasVideo = false;
    var audioCount = 0;
    for (final child in moovChildren) {
      if (child.type != 'trak') continue;
      final hdlr = _readTrackHandlerType(bytes, child);
      if (hdlr == 'vide') hasVideo = true;
      if (hdlr == 'soun') audioCount++;
    }
    return Mp4InspectResult(
      isValidMp4: true,
      hasVideoTrack: hasVideo,
      hasAudioTrack: audioCount > 0,
      audioTrackCount: audioCount,
      isFragmented: hasMoof || hasMvex,
    );
  }

  /// Strips all `'soun'` audio tracks AND zeroes their sample payloads in
  /// `mdat` on a freshly copied byte buffer. Never mutates [sourceBytes].
  static Mp4StripResult stripAudioTracks(Uint8List sourceBytes) {
    final info = inspectMp4Bytes(sourceBytes);
    if (!info.isValidMp4) {
      return Mp4StripResult.unsupported(
        info.errorReason ?? 'Not a valid MP4 container.',
      );
    }
    if (!info.hasAudioTrack) {
      return Mp4StripResult.ok(
        bytes: Uint8List.fromList(sourceBytes),
        strippedAudioTracks: 0,
      );
    }
    if (info.isFragmented) {
      return Mp4StripResult.unsupported(
        'Fragmented MP4 audio stripping is not supported safely.',
      );
    }
    if (!info.hasVideoTrack) {
      return Mp4StripResult.unsupported(
        'Audio-only MP4 has no video track to preserve.',
      );
    }

    final top = _parseChildBoxes(sourceBytes, 0, sourceBytes.length)!;
    final mdatRanges = [
      for (final b in top)
        if (b.type == 'mdat') _ByteRange(b.payloadStart, b.end),
    ];
    final moov = _findFirst(top, 'moov')!;
    final moovChildren =
        _parseChildBoxes(sourceBytes, moov.payloadStart, moov.end)!;

    final audioTrakBoxes = <_Mp4Box>[];
    final audioSampleRanges = <_ByteRange>[];
    final nonAudioSampleRanges = <_ByteRange>[];

    for (final child in moovChildren) {
      if (child.type != 'trak') continue;
      final hdlr = _readTrackHandlerType(sourceBytes, child);
      if (hdlr == 'soun') {
        audioTrakBoxes.add(child);
        final ranges = _extractTrackSampleRanges(sourceBytes, child);
        if (ranges == null) {
          return Mp4StripResult.unsupported(
            'Audio track sample table could not be verified for safe stripping.',
          );
        }
        // Every audio sample span must lie strictly inside an mdat payload
        for (final r in ranges) {
          final insideMdat =
              mdatRanges.any((m) => r.start >= m.start && r.end <= m.end);
          if (!insideMdat) {
            return Mp4StripResult.unsupported(
              'Audio sample range lies outside mdat.',
            );
          }
        }
        audioSampleRanges.addAll(ranges);
      } else if (hdlr == 'vide') {
        final ranges = _extractTrackSampleRanges(sourceBytes, child);
        if (ranges == null) {
          return Mp4StripResult.unsupported(
            'Video track sample table could not be verified.',
          );
        }
        nonAudioSampleRanges.addAll(ranges);
      }
    }

    // Ensure no audio range overlaps any video sample span
    for (final a in audioSampleRanges) {
      for (final v in nonAudioSampleRanges) {
        if (a.overlaps(v)) {
          return Mp4StripResult.unsupported(
            'Audio and video sample spans overlap unexpectedly.',
          );
        }
      }
    }

    final out = Uint8List.fromList(sourceBytes);
    final bd = ByteData.sublistView(out);

    // 1. Zero out every audio sample payload inside mdat
    for (final r in audioSampleRanges) {
      out.fillRange(r.start, r.end, 0);
    }

    // 2. Replace each `soun` trak box inside `moov` with an equal-length `free` box
    for (final trak in audioTrakBoxes) {
      final len = trak.totalLength;
      if (len < 8) {
        return Mp4StripResult.unsupported('Invalid audio trak length.');
      }
      if (trak.headerSize == 16) {
        bd.setUint32(trak.start, 1, Endian.big);
        out[trak.start + 4] = 0x66; // 'f'
        out[trak.start + 5] = 0x72; // 'r'
        out[trak.start + 6] = 0x65; // 'e'
        out[trak.start + 7] = 0x65; // 'e'
        bd.setUint64(trak.start + 8, len, Endian.big);
        out.fillRange(trak.start + 16, trak.end, 0);
      } else {
        bd.setUint32(trak.start, len, Endian.big);
        out[trak.start + 4] = 0x66; // 'f'
        out[trak.start + 5] = 0x72; // 'r'
        out[trak.start + 6] = 0x65; // 'e'
        out[trak.start + 7] = 0x65; // 'e'
        out.fillRange(trak.start + 8, trak.end, 0);
      }
    }

    // 3. Self-verify sanitized buffer has 0 audio tracks & preserves video
    final verify = inspectMp4Bytes(out);
    if (!verify.isValidMp4 || verify.hasAudioTrack || !verify.hasVideoTrack) {
      return Mp4StripResult.unsupported(
        'Post-strip verification failed.',
      );
    }

    return Mp4StripResult.ok(
      bytes: out,
      strippedAudioTracks: audioTrakBoxes.length,
    );
  }
}
