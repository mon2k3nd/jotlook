import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../core/dna/memory_dna_engine.dart';
import '../core/security/memory_access_policy.dart';
import '../core/utils/geo_math.dart';
import '../data/models/moment.dart';

@immutable
class ImageQualityAnalysis {
  const ImageQualityAnalysis({
    required this.blurVariance,
    required this.isLikelyBlurry,
    required this.exposureBalance,
    required this.contrastScore,
    required this.perceptualHash64,
    required this.brightness,
    required this.saturation,
  });

  /// Laplacian variance on normalized grayscale grid (higher = sharper).
  final double blurVariance;
  final bool isLikelyBlurry;
  final double exposureBalance; // 0..1 (1 = balanced mid-tones)
  final double contrastScore; // 0..1
  final String perceptualHash64; // 16-char hex 64-bit dHash
  final double brightness; // 0..1
  final double saturation; // 0..1
}

@immutable
class DuplicateCluster {
  const DuplicateCluster({
    required this.moments,
    required this.recommendedKeeperId,
  });

  final List<Moment> moments;
  final String recommendedKeeperId;
}

/// 100% On-Device Image & Memory Intelligence (V2 Section 15 & T33).
///
/// Zero cloud AI, zero paid APIs, zero third-party network calls, zero extra
/// heavyweight model downloads. Never auto-deletes photos, never overwrites
/// manual day covers, and never indexes sealed/locked memories.
class LocalIntelligenceService {
  const LocalIntelligenceService._();

  /// Analyzes raw image bytes purely on device:
  /// - Laplacian variance blur score
  /// - 64-bit difference perceptual hash (`dHash`) for duplicate grouping
  /// - Exposure balance, contrast, brightness & saturation for Smart Cover & DNA.
  static ImageQualityAnalysis? analyzeImageBytes(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    return analyzeImage(decoded);
  }

  static ImageQualityAnalysis analyzeImage(img.Image source) {
    // 1. Sharpness via discrete Laplacian variance on 128x128 grayscale
    final sharpGrid = img.copyResize(source, width: 128, height: 128);
    final lum = List<double>.filled(128 * 128, 0.0);
    var sumLum = 0.0;
    var sumSat = 0.0;

    for (var y = 0; y < 128; y++) {
      for (var x = 0; x < 128; x++) {
        final px = sharpGrid.getPixel(x, y);
        final r = px.r.toDouble() / 255.0;
        final g = px.g.toDouble() / 255.0;
        final b = px.b.toDouble() / 255.0;
        final l = 0.299 * r + 0.587 * g + 0.114 * b;
        lum[y * 128 + x] = l * 255.0;
        sumLum += l;
        final mx = math.max(r, math.max(g, b));
        final mn = math.min(r, math.min(g, b));
        sumSat += mx > 0 ? (mx - mn) / mx : 0.0;
      }
    }

    const totalPx = 128 * 128;
    final avgBrightness = (sumLum / totalPx).clamp(0.0, 1.0);
    final avgSat = (sumSat / totalPx).clamp(0.0, 1.0);

    var lumVarSum = 0.0;
    final avgLum255 = avgBrightness * 255.0;
    for (final v in lum) {
      final d = v - avgLum255;
      lumVarSum += d * d;
    }
    final contrastScore =
        (math.sqrt(lumVarSum / totalPx) / 72.0).clamp(0.0, 1.0);
    final exposureBalance =
        (1.0 - (avgBrightness - 0.5).abs() * 2.0).clamp(0.0, 1.0);

    var lapSum = 0.0;
    var lapSqSum = 0.0;
    var lapCount = 0;
    for (var y = 1; y < 127; y++) {
      for (var x = 1; x < 127; x++) {
        final idx = y * 128 + x;
        final lap = (lum[idx - 128] +
                lum[idx + 128] +
                lum[idx - 1] +
                lum[idx + 1]) -
            4.0 * lum[idx];
        lapSum += lap;
        lapSqSum += lap * lap;
        lapCount++;
      }
    }
    final lapMean = lapSum / lapCount;
    final blurVariance = (lapSqSum / lapCount) - (lapMean * lapMean);

    // 2. 64-bit Difference Hash (dHash) on 9x8 grayscale grid
    final small = img.copyResize(source, width: 9, height: 8);
    var hashHi = 0;
    var hashLo = 0;
    var bitIdx = 0;
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 8; x++) {
        final left = small.getPixel(x, y);
        final right = small.getPixel(x + 1, y);
        final l1 = 0.299 * left.r + 0.587 * left.g + 0.114 * left.b;
        final l2 = 0.299 * right.r + 0.587 * right.g + 0.114 * right.b;
        if (l1 > l2) {
          if (bitIdx < 32) {
            hashHi |= (1 << (31 - bitIdx));
          } else {
            hashLo |= (1 << (63 - bitIdx));
          }
        }
        bitIdx++;
      }
    }
    final hashHex = hashHi.toUnsigned(32).toRadixString(16).padLeft(8, '0') +
        hashLo.toUnsigned(32).toRadixString(16).padLeft(8, '0');

    return ImageQualityAnalysis(
      blurVariance: double.parse(blurVariance.toStringAsFixed(2)),
      isLikelyBlurry: blurVariance < 45.0,
      exposureBalance: double.parse(exposureBalance.toStringAsFixed(4)),
      contrastScore: double.parse(contrastScore.toStringAsFixed(4)),
      perceptualHash64: hashHex,
      brightness: double.parse(avgBrightness.toStringAsFixed(4)),
      saturation: double.parse(avgSat.toStringAsFixed(4)),
    );
  }

  /// Analyzes a JPEG/PNG file safely offline inside a background isolate so
  /// full-resolution decode & pixel loops NEVER block the UI thread or cause ANR.
  static Future<ImageQualityAnalysis?> analyzeFile(String absolutePath) async {
    return Isolate.run(() {
      try {
        final f = File(absolutePath);
        if (!f.existsSync()) return null;
        final bytes = f.readAsBytesSync();
        return analyzeImageBytes(bytes);
      } catch (_) {
        return null;
      }
    });
  }

  /// Computes Hamming distance (0..64) between two 16-char hex dHashes.
  static int hammingDistance(String hexA, String hexB) {
    if (hexA.length != 16 || hexB.length != 16) return 64;
    final aHi = int.tryParse(hexA.substring(0, 8), radix: 16);
    final aLo = int.tryParse(hexA.substring(8, 16), radix: 16);
    final bHi = int.tryParse(hexB.substring(0, 8), radix: 16);
    final bLo = int.tryParse(hexB.substring(8, 16), radix: 16);
    if (aHi == null || aLo == null || bHi == null || bLo == null) return 64;
    return _popCount32(aHi ^ bHi) + _popCount32(aLo ^ bLo);
  }

  static int _popCount32(int v) {
    var x = v & 0xFFFFFFFF;
    var count = 0;
    while (x != 0) {
      x &= (x - 1);
      count++;
    }
    return count;
  }

  /// Groups duplicate / near-duplicate unlocked moments (`hamming <= maxDistance`)
  /// and recommends the sharpest/favorite keeper without EVER auto-deleting!
  static List<DuplicateCluster> findDuplicateClusters({
    required List<Moment> moments,
    required MemoryAccessContext accessContext,
    int maxHammingDistance = 8,
  }) {
    final eligible = moments
        .where(
          (m) =>
              MemoryAccessPolicy.canViewContent(m, accessContext) &&
              (m.perceptualHash?.length == 16),
        )
        .toList();
    final visited = <String>{};
    final clusters = <DuplicateCluster>[];

    for (var i = 0; i < eligible.length; i++) {
      final seed = eligible[i];
      if (visited.contains(seed.id)) continue;
      final group = <Moment>[seed];
      visited.add(seed.id);
      for (var j = i + 1; j < eligible.length; j++) {
        final other = eligible[j];
        if (visited.contains(other.id)) continue;
        final d = hammingDistance(seed.perceptualHash!, other.perceptualHash!);
        if (d <= maxHammingDistance) {
          group.add(other);
          visited.add(other.id);
        }
      }
      if (group.length > 1) {
        final keeper = pickSmartCover(group, accessContext: accessContext) ??
            group.first;
        clusters.add(
          DuplicateCluster(moments: group, recommendedKeeperId: keeper.id),
        );
      }
    }
    return clusters;
  }

  /// Picks Smart Cover for a day based on sharpness, favorite, audio/caption
  /// richness — NEVER overrides an explicit user-chosen `isDayCover == true`!
  static Moment? pickSmartCover(
    List<Moment> dayMoments, {
    required MemoryAccessContext accessContext,
  }) {
    final visible = MemoryAccessPolicy.filterVisible(dayMoments, accessContext);
    if (visible.isEmpty) return null;

    // Respect manual user choice first!
    for (final m in visible) {
      if (m.isDayCover) return m;
    }

    double score(Moment m) {
      var s = 0.0;
      if (m.isFavorite) s += 3.0;
      if (m.blurScore != null) {
        s += (m.blurScore! / 250.0).clamp(0.0, 2.5);
      }
      if (m.caption.trim().isNotEmpty) s += 0.6;
      if (m.hasAudio || m.hasVideo) s += 0.5;
      return s;
    }

    var best = visible.first;
    var bestScore = score(best);
    for (var i = 1; i < visible.length; i++) {
      final sc = score(visible[i]);
      if (sc > bestScore ||
          (sc == bestScore && visible[i].createdAt > best.createdAt)) {
        best = visible[i];
        bestScore = sc;
      }
    }
    return best;
  }

  /// Finds visually, spatially, or acoustically similar unlocked memories.
  static List<Moment> findSimilarMemories({
    required Moment target,
    required List<Moment> pool,
    required MemoryAccessContext accessContext,
    int maxResults = 8,
  }) {
    if (!MemoryAccessPolicy.canViewContent(target, accessContext)) {
      return const [];
    }
    final scored = <(Moment, double)>[];
    for (final m in pool) {
      if (m.id == target.id) continue;
      if (!MemoryAccessPolicy.canViewContent(m, accessContext)) continue;

      var sim = 0.0;
      var weights = 0.0;
      if (target.dominantColor != null && m.dominantColor != null) {
        final dE =
            MemoryDnaEngine.cielabDeltaE(target.dominantColor!, m.dominantColor!);
        sim += (1.0 - (dE / 55.0).clamp(0.0, 1.0)) * 0.40;
        weights += 0.40;
      }
      if (target.perceptualHash?.length == 16 &&
          m.perceptualHash?.length == 16) {
        final hd = hammingDistance(target.perceptualHash!, m.perceptualHash!);
        sim += (1.0 - (hd / 32.0).clamp(0.0, 1.0)) * 0.35;
        weights += 0.35;
      }
      if (target.hasVisibleCoordinates && m.hasVisibleCoordinates) {
        final km =
            haversineDistanceKm(target.lat!, target.lng!, m.lat!, m.lng!);
        sim += (1.0 - (km / 2.0).clamp(0.0, 1.0)) * 0.25;
        weights += 0.25;
      }
      if (weights > 0) {
        final norm = sim / weights;
        if (norm >= 0.45) scored.add((m, norm));
      }
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return scored.take(maxResults).map((e) => e.$1).toList();
  }

  /// Smart Recap curation: evenly distributes moments across time, skips near-
  /// duplicate burst shots (`hamming <= 6`), and prioritizes favorites!
  static List<Moment> curateSmartRecap({
    required List<Moment> candidates,
    required MemoryAccessContext accessContext,
    int targetCount = 12,
  }) {
    final visible = MemoryAccessPolicy.filterVisible(candidates, accessContext)
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    if (visible.length <= targetCount) return visible;

    // 1. De-duplicate burst shots within same day
    final deduped = <Moment>[];
    for (final m in visible) {
      final isBurstDup = deduped.any(
        (prev) =>
            prev.localDate == m.localDate &&
            prev.perceptualHash?.length == 16 &&
            m.perceptualHash?.length == 16 &&
            hammingDistance(prev.perceptualHash!, m.perceptualHash!) <= 6,
      );
      if (!isBurstDup) {
        deduped.add(m);
      } else if (m.isFavorite && !deduped.last.isFavorite) {
        deduped[deduped.length - 1] = m;
      }
    }
    if (deduped.length <= targetCount) return deduped;

    // 2. Bucket across time evenly, picking sharpest/favorite per bucket
    final result = <Moment>[];
    final bucketSize = deduped.length / targetCount;
    for (var i = 0; i < targetCount; i++) {
      final start = (i * bucketSize).floor();
      final end = math.min(deduped.length, ((i + 1) * bucketSize).ceil());
      if (start >= end) continue;
      final slice = deduped.sublist(start, end);
      final best = pickSmartCover(slice, accessContext: accessContext) ??
          slice.first;
      result.add(best);
    }
    return result;
  }
}
