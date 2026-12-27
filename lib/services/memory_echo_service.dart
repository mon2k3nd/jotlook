import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/dna/memory_dna_engine.dart';
import '../core/security/memory_access_policy.dart';
import '../core/utils/date_utils.dart';
import '../core/utils/geo_math.dart';
import '../data/models/jotlook_space.dart';
import '../data/models/moment.dart';

enum MemoryEchoKind {
  location,
  time,
  color,
  sound,
  mood,
  anniversary,
}

@immutable
class MemoryEchoPreferences {
  const MemoryEchoPreferences({
    this.enabled = true,
    this.enableLocation = true,
    this.enableTime = true,
    this.enableColor = true,
    this.enableSound = true,
    this.enableMood = true,
    this.enableAnniversary = true,
    this.mutedMomentIds = const {},
    this.mutedLocalDates = const {},
    this.mutedSpaceIds = const {},
  });

  final bool enabled;
  final bool enableLocation;
  final bool enableTime;
  final bool enableColor;
  final bool enableSound;
  final bool enableMood;
  final bool enableAnniversary;
  final Set<String> mutedMomentIds;
  final Set<String> mutedLocalDates;
  final Set<String> mutedSpaceIds;

  bool isKindEnabled(MemoryEchoKind kind) {
    if (!enabled) return false;
    return switch (kind) {
      MemoryEchoKind.location => enableLocation,
      MemoryEchoKind.time => enableTime,
      MemoryEchoKind.color => enableColor,
      MemoryEchoKind.sound => enableSound,
      MemoryEchoKind.mood => enableMood,
      MemoryEchoKind.anniversary => enableAnniversary,
    };
  }
}

@immutable
class MemoryEchoSuggestion {
  const MemoryEchoSuggestion({
    required this.moment,
    required this.primaryKind,
    required this.score,
    required this.headlineVi,
    required this.headlineEn,
    required this.daysAgo,
    this.distanceMeters,
  });

  final Moment moment;
  final MemoryEchoKind primaryKind;
  final double score; // 0..1 normalized across available signals only!
  final String headlineVi;
  final String headlineEn;
  final int daysAgo;
  final double? distanceMeters;

  String headline(bool isVi) => isVi ? headlineVi : headlineEn;
}

/// Local, zero-network Memory Echo suggestion & ranking engine (V2 Section 07 & T24).
///
/// Guarantees:
/// 1. Strictly filters every candidate through [MemoryAccessPolicy.canShowInMemoriesSurface]
///    so locked, sealed, trashed, or hidden memories NEVER appear.
/// 2. Normalizes weights strictly across AVAILABLE signals so memories missing
///    GPS or audio are NEVER penalized or falsely inflated by default placeholders.
/// 3. Enforces GPS accuracy ceiling (`<= 120m`) before suggesting Location Echo.
class MemoryEchoService {
  const MemoryEchoService._();

  static const Set<int> _kMilestoneDays = {7, 30, 100, 180, 365, 730, 1095, 1825};

  static List<MemoryEchoSuggestion> findEchoes({
    required List<Moment> candidates,
    required MemoryAccessContext accessContext,
    DateTime? nowLocal,
    MemoryEchoPreferences prefs = const MemoryEchoPreferences(),
    double? currentLat,
    double? currentLng,
    double? locationAccuracyMeters,
    double locationRadiusMeters = 150.0,
    int? referenceColorArgb,
    double? referenceAudioRms,
    double? referenceAudioCentroid,
    int? referenceMoodLevel,
    JotlookSpace? activeSpace,
    Map<String, Set<String>>? momentSpaceIds,
    Set<String> recentlyShownIds = const {},
    int maxResults = 6,
  }) {
    if (!prefs.enabled || accessContext.isAppLocked) return const [];

    final now = (nowLocal ?? DateTime.now()).toLocal();
    final todayCivil = DateTime.utc(now.year, now.month, now.day);
    final validLocation = currentLat != null &&
        currentLng != null &&
        (locationAccuracyMeters == null || locationAccuracyMeters <= 120.0);

    final scored = <MemoryEchoSuggestion>[];

    for (final m in candidates) {
      if (!MemoryAccessPolicy.canShowInMemoriesSurface(m, accessContext)) {
        continue;
      }
      if (prefs.mutedMomentIds.contains(m.id)) continue;
      if (prefs.mutedLocalDates.contains(m.localDate)) continue;
      if (momentSpaceIds != null && prefs.mutedSpaceIds.isNotEmpty) {
        final spaces = momentSpaceIds[m.id] ?? const <String>{};
        if (spaces.any(prefs.mutedSpaceIds.contains)) continue;
      }

      final mDate = parseLocalDate(m.localDate);
      final mCivil = DateTime.utc(mDate.year, mDate.month, mDate.day);
      final daysAgo = todayCivil.difference(mCivil).inDays;
      if (daysAgo <= 0) continue; // Only echo past days!

      var weightedSum = 0.0;
      var weightTotal = 0.0;
      MemoryEchoKind? topKind;
      var topSignal = 0.0;
      double? matchedDistM;
      String? viMsg;
      String? enMsg;

      void consider(
        MemoryEchoKind kind,
        double signal,
        double weight,
        String vi,
        String en, {
        double? distM,
      }) {
        if (!prefs.isKindEnabled(kind)) return;
        weightedSum += signal * weight;
        weightTotal += weight;
        if (signal * weight > topSignal) {
          topSignal = signal * weight;
          topKind = kind;
          viMsg = vi;
          enMsg = en;
          matchedDistM = distM;
        }
      }

      // A. Location Echo (foreground + accuracy-checked <= 120m + within radius)
      if (validLocation && m.hasVisibleCoordinates) {
        final distM =
            haversineDistanceKm(currentLat, currentLng, m.lat!, m.lng!) * 1000.0;
        if (distM <= locationRadiusMeters) {
          final sim = (1.0 - (distM / locationRadiusMeters)).clamp(0.25, 1.0);
          consider(
            MemoryEchoKind.location,
            sim,
            0.35,
            'Bạn từng ở đây $daysAgo ngày trước.',
            'You were right here $daysAgo days ago.',
            distM: distM,
          );
        }
      }

      // F. Anniversary Echo (7d, 30d, 100d, 6m, 1y, multi-year, Space anniversary)
      final sameMonthDay =
          mDate.month == now.month && mDate.day == now.day && mDate.year < now.year;
      final isExactMilestone = _kMilestoneDays.contains(daysAgo) || sameMonthDay;
      if (isExactMilestone) {
        final yearsAgo = now.year - mDate.year;
        consider(
          MemoryEchoKind.anniversary,
          1.0,
          0.32,
          sameMonthDay
              ? 'Ngày này $yearsAgo năm trước.'
              : 'Đúng $daysAgo ngày kể từ khoảnh khắc này.',
          sameMonthDay
              ? 'On this day $yearsAgo year${yearsAgo > 1 ? 's' : ''} ago.'
              : 'Exactly $daysAgo days since this memory.',
        );
      } else if (activeSpace?.anchorCivilDate != null) {
        final anc = activeSpace!.anchorCivilDate!;
        final anniv = JotlookSpace.resolveCivilAnniversary(
          targetYear: now.year,
          month: anc.month,
          day: anc.day,
        );
        if (anniv.month == now.month && anniv.day == now.day) {
          consider(
            MemoryEchoKind.anniversary,
            0.9,
            0.28,
            'Kỷ niệm cột mốc của ${activeSpace.name}.',
            'Milestone anniversary for ${activeSpace.name}.',
          );
        }
      }

      // B. Time Echo (same time-of-day window +/- 90 minutes)
      final mLocal = m.createdDateTime;
      final minuteDiff =
          ((mLocal.hour * 60 + mLocal.minute) - (now.hour * 60 + now.minute))
              .abs();
      final circularDiff = math.min(minuteDiff, 1440 - minuteDiff);
      if (circularDiff <= 90) {
        final sim = (1.0 - circularDiff / 90.0).clamp(0.2, 1.0);
        consider(
          MemoryEchoKind.time,
          sim,
          0.16,
          'Cùng khung giờ này $daysAgo ngày trước.',
          'Around this same hour $daysAgo days ago.',
        );
      }

      // C. Color Echo (CIELAB ΔE <= 22)
      if (referenceColorArgb != null && m.dominantColor != null) {
        final deltaE =
            MemoryDnaEngine.cielabDeltaE(referenceColorArgb, m.dominantColor!);
        if (deltaE <= 22.0) {
          final sim = (1.0 - deltaE / 22.0).clamp(0.2, 1.0);
          consider(
            MemoryEchoKind.color,
            sim,
            0.18,
            'Cùng bảng màu ánh sáng của khoảnh khắc này.',
            'Shares the same light and color palette.',
          );
        }
      }

      // D. Sound Echo (RMS + Spectral Centroid similarity over saved audio ONLY)
      if (referenceAudioRms != null &&
          m.hasAudio &&
          m.audioRms != null &&
          m.audioCentroid != null) {
        final rmsDiff = (referenceAudioRms - m.audioRms!).abs();
        final cenDiff = referenceAudioCentroid != null
            ? (referenceAudioCentroid - m.audioCentroid!).abs()
            : 0.0;
        final dist = math.sqrt(rmsDiff * rmsDiff + cenDiff * cenDiff);
        if (dist <= 0.25) {
          final sim = (1.0 - dist / 0.25).clamp(0.2, 1.0);
          consider(
            MemoryEchoKind.sound,
            sim,
            0.20,
            'Âm thanh có sắc thái gần với bản ghi này.',
            'Similar ambient sound texture to this moment.',
          );
        }
      }

      // E. Mood Echo (strictly user-selected mood only)
      if (referenceMoodLevel != null && m.moodLevel == referenceMoodLevel) {
        consider(
          MemoryEchoKind.mood,
          0.85,
          0.15,
          'Cùng cảm xúc ${m.mood?.viLabel ?? ''} bạn từng chọn.',
          'Same ${m.mood?.enLabel ?? ''} mood you logged.',
        );
      }

      if (topKind == null || weightTotal <= 0) continue;

      var normalized = (weightedSum / weightTotal).clamp(0.0, 1.0);
      if (m.isFavorite) normalized = (normalized + 0.08).clamp(0.0, 1.0);
      if (recentlyShownIds.contains(m.id)) {
        normalized = (normalized * 0.55).clamp(0.0, 1.0);
      }

      scored.add(
        MemoryEchoSuggestion(
          moment: m,
          primaryKind: topKind!,
          score: double.parse(normalized.toStringAsFixed(4)),
          headlineVi: viMsg!,
          headlineEn: enMsg!,
          daysAgo: daysAgo,
          distanceMeters: matchedDistM,
        ),
      );
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.take(maxResults).toList();
  }
}
