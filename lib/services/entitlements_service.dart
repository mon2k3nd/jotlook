import '../core/config/app_config.dart';

enum JotlookFeature {
  createExtraSpace,
  advancedRecapTemplates,
  highResVideoExport,
  pdfMemoryBook,
  thenAndNow,
  routeReplay,
  advancedWidgets,
}

enum SubscriptionStatus {
  free,
  activeSubscription,
  lifetime,
  expired,
  refunded,
  pending,
}

/// Centralized Free vs Plus entitlement policy (Section 13).
///
/// Key guarantees:
/// 1. When [AppConfig.enforcePlusGates] is `false` (default until commercial
///    launch decision), all features remain unlocked without nagging paywalls.
/// 2. Even when [enforceGates] is `true` and Plus expires or is refunded,
///    users ALWAYS retain 100% read, view, manage, backup, and original export
///    access across ALL existing Spaces and memories!
class EntitlementsService {
  const EntitlementsService._();

  static bool hasPlusAccess(SubscriptionStatus status) =>
      status == SubscriptionStatus.activeSubscription ||
      status == SubscriptionStatus.lifetime;

  /// Always true regardless of Free / Expired / Refunded state (Section 13).
  static bool canReadAndExportOwnData(SubscriptionStatus _) => true;

  static bool canUseFeature(
    JotlookFeature feature, {
    required SubscriptionStatus status,
    int currentSpaceCount = 1,
    bool? enforceGatesOverride,
  }) {
    final enforce = enforceGatesOverride ?? AppConfig.enforcePlusGates;
    if (!enforce) return true;
    if (hasPlusAccess(status)) return true;

    switch (feature) {
      case JotlookFeature.createExtraSpace:
        // Free allows 1 Space; extra Spaces require Plus only when creating NEW ones.
        return currentSpaceCount < 1;
      case JotlookFeature.advancedRecapTemplates:
      case JotlookFeature.highResVideoExport:
      case JotlookFeature.pdfMemoryBook:
      case JotlookFeature.thenAndNow:
      case JotlookFeature.routeReplay:
      case JotlookFeature.advancedWidgets:
        return false;
    }
  }
}
