import 'package:flutter/foundation.dart';

import '../../data/models/moment.dart';

/// Global runtime guard signaling that audio/LIVE video playback MUST pause
/// immediately because the app is backgrounded, inactive, or behind PIN lock.
final ValueNotifier<bool> appPrivacySuspendedNotifier =
    ValueNotifier<bool>(false);

/// Immutable evaluation context for [MemoryAccessPolicy].
class MemoryAccessContext {
  MemoryAccessContext({
    required this.isAppLocked,
    DateTime? nowUtc,
    this.allowWidgetPhotos = false,
  }) : nowUtc = (nowUtc ?? DateTime.now()).toUtc();

  final bool isAppLocked;
  final DateTime nowUtc;
  final bool allowWidgetPhotos;
}

/// Explicit privacy controls applied before sharing a Signature Card, Recap,
/// MP4, or PDF (Section 05.5 & Section 10).
/// Defaults strip GPS, EXIF, child/subject names, and location labels.
class ShareRedactionOptions {
  const ShareRedactionOptions({
    this.includeDate = true,
    this.includeTime = true,
    this.includeCaption = true,
    this.includeLocation = false,
    this.includeHexColor = true,
    this.includeSubjectName = false,
    this.includeJotlookMark = true,
    this.includeAudio = false,
  });

  final bool includeDate;
  final bool includeTime;
  final bool includeCaption;
  final bool includeLocation;
  final bool includeHexColor;
  final bool includeSubjectName;
  final bool includeJotlookMark;
  final bool includeAudio;

  ShareRedactionOptions copyWith({
    bool? includeDate,
    bool? includeTime,
    bool? includeCaption,
    bool? includeLocation,
    bool? includeHexColor,
    bool? includeSubjectName,
    bool? includeJotlookMark,
    bool? includeAudio,
  }) {
    return ShareRedactionOptions(
      includeDate: includeDate ?? this.includeDate,
      includeTime: includeTime ?? this.includeTime,
      includeCaption: includeCaption ?? this.includeCaption,
      includeLocation: includeLocation ?? this.includeLocation,
      includeHexColor: includeHexColor ?? this.includeHexColor,
      includeSubjectName: includeSubjectName ?? this.includeSubjectName,
      includeJotlookMark: includeJotlookMark ?? this.includeJotlookMark,
      includeAudio: includeAudio ?? this.includeAudio,
    );
  }
}

enum DeepLinkDecision {
  allowOpen,
  allowSealedEnvelope,
  requireUnlock,
  denyMissingOrDeleted,
}

/// Central default-deny privacy & access control policy (Section 05.3).
///
/// Every surface (Desk, Calendar, Timeline, Map, Recap, PDF, MP4, Widgets,
/// Audio/Video playback, Deep Links, and Plaintext Backup) consults this single
/// policy so sealed, trashed, or app-locked memories NEVER leak via side paths.
class MemoryAccessPolicy {
  const MemoryAccessPolicy._();

  static bool isFutureLocked(Moment moment, {DateTime? nowUtc}) {
    if (moment.unlockAt == null) return false;
    final refMs = (nowUtc ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
    return moment.unlockAt! > refMs;
  }

  static bool isReadyToUnseal(Moment moment, {DateTime? nowUtc}) {
    if (moment.unlockAt == null) return false;
    final refMs = (nowUtc ?? DateTime.now()).toUtc().millisecondsSinceEpoch;
    return moment.unlockAt! <= refMs;
  }

  /// Default-deny gate for viewing pixels, captions, audio, or video.
  static bool canViewContent(Moment? moment, MemoryAccessContext ctx) {
    if (moment == null) return false;
    if (ctx.isAppLocked) return false;
    if (moment.isDeleted) return false;
    if (moment.isSealed) return false;
    if (moment.storageState != 'committed') return false;
    return true;
  }

  static bool canPlayMedia(Moment? moment, MemoryAccessContext ctx) =>
      canViewContent(moment, ctx);

  static bool canShowPhotoInWidget(Moment? moment, MemoryAccessContext ctx) {
    if (!ctx.allowWidgetPhotos) return false;
    return canViewContent(moment, ctx);
  }

  static bool canShowColorInWidget(Moment? moment, MemoryAccessContext ctx) =>
      canViewContent(moment, ctx);

  static bool canShowInMap(Moment? moment, MemoryAccessContext ctx) {
    if (!canViewContent(moment, ctx)) return false;
    return moment!.hasVisibleCoordinates;
  }

  static bool canShowInRecap(Moment? moment, MemoryAccessContext ctx) =>
      canViewContent(moment, ctx);

  static bool canShowInMemoriesSurface(
    Moment? moment,
    MemoryAccessContext ctx,
  ) {
    if (!canViewContent(moment, ctx)) return false;
    return !moment!.hideFromMemories;
  }

  static bool canExportPlaintextMedia(
    Moment? moment,
    MemoryAccessContext ctx,
  ) =>
      canViewContent(moment, ctx);

  static List<Moment> filterVisible(
    Iterable<Moment> input,
    MemoryAccessContext ctx,
  ) {
    return input.where((m) => canViewContent(m, ctx)).toList();
  }

  /// Strictly enforces authentication & target validity on deep links (T08).
  static DeepLinkDecision evaluateDeepLink({
    required MemoryAccessContext ctx,
    required Moment? targetMoment,
  }) {
    if (ctx.isAppLocked) return DeepLinkDecision.requireUnlock;
    if (targetMoment == null || targetMoment.isDeleted) {
      return DeepLinkDecision.denyMissingOrDeleted;
    }
    if (targetMoment.isSealed) {
      return DeepLinkDecision.allowSealedEnvelope;
    }
    return DeepLinkDecision.allowOpen;
  }

  /// Strips sensitive fields (GPS, location label, caption, device gallery URI,
  /// OCR text, and private financial/rating metrics) according to
  /// [ShareRedactionOptions] before rendering any exported card, PDF, capsule,
  /// or MP4. Always honors [moment.hideLocation].
  static Moment redactForShare(
    Moment moment, {
    ShareRedactionOptions options = const ShareRedactionOptions(),
  }) {
    final stripLocation = !options.includeLocation || moment.hideLocation;
    return moment.copyWith(
      caption: options.includeCaption ? moment.caption : '',
      clearLocation: stripLocation,
      hideLocation: stripLocation,
      clearAudio: !options.includeAudio,
      clearDeviceGalleryUri: true,
      clearOcrText: true,
      clearRating: true,
      clearCost: true,
      clearMetric: true,
    );
  }
}
