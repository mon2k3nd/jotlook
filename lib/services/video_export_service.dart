import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../data/models/moment.dart';
import 'media_storage_service.dart';

class VideoExportService {
  VideoExportService._();
  static final VideoExportService instance = VideoExportService._();

  static const MethodChannel _channel =
      MethodChannel('com.phd.jotlook/video_export');

  bool get isSupported => Platform.isAndroid;

  /// Exports a 9:16 H.264 MP4 slideshow 100% offline using Android native
  /// MediaCodec + MediaMuxer (zero FFmpeg). Muted by default per V5 spec;
  /// set [includeAudio] to weave attached ambient audio clips.
  Future<File?> exportSlideshowMp4({
    required List<Moment> moments,
    required int frameDurationMs,
    bool includeAudio = false,
    bool isPro = true,
  }) async {
    if (!isSupported || moments.isEmpty) return null;

    final imagePaths = <String>[];
    final dates = <String>[];
    final captions = <String>[];
    final blobSpecsJson = <String>[];
    final audioPaths = <String>[];
    final dominantColors = <int>[];
    for (final m in moments) {
      if (m.isSealed) continue;
      final abs =
          await MediaStorageService.instance.resolveAbsolutePath(m.imagePath);
      if (await File(abs).exists()) {
        imagePaths.add(abs);
        dates.add(m.localDate);
        captions.add(m.caption);
        blobSpecsJson.add(m.effectiveBlobSpec.toJsonString());
        dominantColors.add(m.dominantColor ?? 0xFF3A3A44);
        if (includeAudio && m.hasAudio) {
          final absAudio = await MediaStorageService.instance
              .resolveAbsolutePath(m.audioPath!);
          audioPaths.add(await File(absAudio).exists() ? absAudio : '');
        } else {
          audioPaths.add('');
        }
      }
    }
    if (imagePaths.isEmpty) return null;

    final tempDir = await getTemporaryDirectory();
    final outPath = p.join(
      tempDir.path,
      'jotlook_dump_${DateTime.now().millisecondsSinceEpoch}.mp4',
    );

    try {
      final resultPath = await _channel.invokeMethod<String>(
        'exportSlideshowMp4',
        {
          'imagePaths': imagePaths,
          'dates': dates,
          'captions': captions,
          'blobSpecsJson': blobSpecsJson,
          'audioPaths': audioPaths,
          'dominantColors': dominantColors,
          'frameDurationMs': frameDurationMs,
          'watermarkText': null,
          'outputPath': outPath,
        },
      );

      if (resultPath == null || resultPath.isEmpty) return null;
      final outFile = File(resultPath);
      if (!await outFile.exists() || await outFile.length() < 2048) {
        try {
          if (await outFile.exists()) await outFile.delete();
        } catch (_) {}
        return null;
      }
      return outFile;
    } catch (_) {
      try {
        final partial = File(outPath);
        if (await partial.exists()) await partial.delete();
      } catch (_) {}
      return null;
    }
  }

  /// Cancels an active slideshow export and deletes partial temporary files.
  Future<void> cancelSlideshowExport() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('cancelSlideshowExport');
    } catch (_) {}
  }

  /// Exports a single sensory moment (organic droplet photo + exact 4.5s real
  /// ambient sound) as a 9:16 "Living Memory" MP4 ready for Stories / Chat.
  Future<File?> exportLivingMomentMp4(Moment moment) async {
    if (!isSupported || moment.isSealed || !moment.hasAudio) return null;
    return exportSlideshowMp4(
      moments: [moment],
      frameDurationMs: 4500,
      includeAudio: true,
    );
  }
}
