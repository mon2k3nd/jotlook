import 'package:flutter/foundation.dart';

import '../core/config/app_config.dart';
import 'entitlements_service.dart';

/// AdMob / Ad interface (disabled in Jotlook zero-ad product promise).
abstract class AdService {
  Future<void> initialize();
  bool get isEnabled;
}

class NoopAdService implements AdService {
  const NoopAdService();

  @override
  bool get isEnabled => AppConfig.enableAds;

  @override
  Future<void> initialize() async {}
}

class StoreProductOffering {
  const StoreProductOffering({
    required this.productId,
    required this.localizedPrice,
    required this.billingPeriod,
    required this.isLifetime,
  });

  final String productId;
  final String localizedPrice;
  final String billingPeriod;
  final bool isLifetime;
}

enum PurchaseOutcome {
  purchased,
  pending,
  cancelled,
  networkError,
  unavailableInRelease,
}

/// Platform-neutral Store Billing interface (Play Billing / StoreKit ready).
abstract class PurchaseService {
  Future<bool> isProActive();
  Future<SubscriptionStatus> currentStatus();
  Future<List<StoreProductOffering>> queryOfferings({required bool isVi});
  Future<bool> purchaseProduct(String productId);
  Future<PurchaseOutcome> purchaseWithOutcome(String productId);
  Future<bool> restorePurchases();
}

/// Safe offline-first PurchaseService (Section 13 & T21):
/// - NEVER unlocks Plus via a fake button in release builds (`kReleaseMode`)!
/// - When `AppConfig.enableIap == false` in debug/test, stays cleanly sandboxed
///   and reports `unavailableInRelease` on release builds until Play Billing /
///   StoreKit credentials and product IDs are provisioned.
class LocalProPreviewService implements PurchaseService {
  LocalProPreviewService({
    required this._readLocalPro,
    required this._writeLocalPro,
    this.releaseModeOverride,
  });

  final Future<bool> Function() _readLocalPro;
  final Future<void> Function(bool value) _writeLocalPro;
  final bool? releaseModeOverride;

  bool get _isRelease => releaseModeOverride ?? kReleaseMode;

  static const List<String> productIds = [
    AppConfig.proLifetimeEarlyId,
    AppConfig.proLifetimeId,
    AppConfig.themePackId,
    AppConfig.proMonthlyId,
    AppConfig.proYearlyId,
  ];

  @override
  Future<bool> isProActive() async {
    if (_isRelease && !AppConfig.enableIap) return false;
    return _readLocalPro();
  }

  @override
  Future<SubscriptionStatus> currentStatus() async {
    final active = await isProActive();
    return active ? SubscriptionStatus.lifetime : SubscriptionStatus.free;
  }

  @override
  Future<List<StoreProductOffering>> queryOfferings({required bool isVi}) async {
    // Official Directive Section 06: TWO tiers ONLY (Jotlook Free & Jotlook Pro Lifetime).
    // No forced subscription, no piecemeal packs at launch; store prices come from
    // Play Billing / StoreKit in production (below are hypothesis reference values).
    return [
      StoreProductOffering(
        productId: AppConfig.proLifetimeEarlyId,
        localizedPrice: isVi ? '199.000đ' : '\$9.99',
        billingPeriod: isVi ? 'trọn đời (Ưu đãi sớm)' : 'lifetime (Early)',
        isLifetime: true,
      ),
      StoreProductOffering(
        productId: AppConfig.proLifetimeId,
        localizedPrice: isVi ? '399.000đ' : '\$19.99',
        billingPeriod: isVi ? 'mua 1 lần · trọn đời' : 'one-time · lifetime',
        isLifetime: true,
      ),
    ];
  }

  @override
  Future<PurchaseOutcome> purchaseWithOutcome(String productId) async {
    if (!productIds.contains(productId)) return PurchaseOutcome.cancelled;
    // Section 13 & T21: NEVER grant Plus from a local button in release builds!
    if (_isRelease && !AppConfig.enableIap) {
      return PurchaseOutcome.unavailableInRelease;
    }
    if (!AppConfig.enableIap) {
      // Optional Theme Pack is a standalone cosmetic pack — NEVER grants full Pro!
      if (productId != AppConfig.themePackId) {
        await _writeLocalPro(true);
      }
      return PurchaseOutcome.purchased;
    }
    return PurchaseOutcome.unavailableInRelease;
  }

  @override
  Future<bool> purchaseProduct(String productId) async {
    return (await purchaseWithOutcome(productId)) == PurchaseOutcome.purchased;
  }

  @override
  Future<bool> restorePurchases() async {
    if (_isRelease && !AppConfig.enableIap) return false;
    return _readLocalPro();
  }
}

/// Deterministic Sandbox Billing Adapter for automated T17 testing
/// (success, pending, cancelled, networkError, restore, refund, expiry,
/// lifetime+subscription precedence, and offline cached entitlement).
class SandboxStoreBillingAdapter implements PurchaseService {
  SandboxStoreBillingAdapter({
    this.nextOutcome = PurchaseOutcome.purchased,
    this.isOffline = false,
  });

  PurchaseOutcome nextOutcome;
  bool isOffline;
  SubscriptionStatus _status = SubscriptionStatus.free;
  final Set<String> _ownedProducts = {};

  bool get _hasLifetimeProduct =>
      _ownedProducts.contains(AppConfig.proLifetimeId) ||
      _ownedProducts.contains(AppConfig.proLifetimeEarlyId);

  bool get _hasSubscriptionProduct =>
      _ownedProducts.contains(AppConfig.proMonthlyId) ||
      _ownedProducts.contains(AppConfig.proYearlyId);

  void simulateExpireSubscription() {
    if (_hasLifetimeProduct) {
      _status = SubscriptionStatus.lifetime;
      return;
    }
    _status = SubscriptionStatus.expired;
  }

  void simulateRefund(String productId) {
    _ownedProducts.remove(productId);
    if (_hasLifetimeProduct) {
      _status = SubscriptionStatus.lifetime;
    } else if (_hasSubscriptionProduct) {
      _status = SubscriptionStatus.activeSubscription;
    } else {
      _status = SubscriptionStatus.refunded;
    }
  }

  @override
  Future<bool> isProActive() async => EntitlementsService.hasPlusAccess(_status);

  @override
  Future<SubscriptionStatus> currentStatus() async => _status;

  @override
  Future<List<StoreProductOffering>> queryOfferings({required bool isVi}) async {
    if (isOffline) return const [];
    return [
      StoreProductOffering(
        productId: AppConfig.proMonthlyId,
        localizedPrice: isVi ? '49.000đ' : '\$2.99',
        billingPeriod: isVi ? '/ tháng' : '/ mo',
        isLifetime: false,
      ),
      StoreProductOffering(
        productId: AppConfig.proYearlyId,
        localizedPrice: isVi ? '299.000đ' : '\$19.99',
        billingPeriod: isVi ? '/ năm' : '/ yr',
        isLifetime: false,
      ),
      StoreProductOffering(
        productId: AppConfig.proLifetimeId,
        localizedPrice: isVi ? '699.000đ' : '\$49.99',
        billingPeriod: isVi ? 'một lần' : 'once',
        isLifetime: true,
      ),
    ];
  }

  @override
  Future<PurchaseOutcome> purchaseWithOutcome(String productId) async {
    if (isOffline) return PurchaseOutcome.networkError;
    if (!LocalProPreviewService.productIds.contains(productId)) {
      return PurchaseOutcome.cancelled;
    }
    if (nextOutcome == PurchaseOutcome.pending) {
      _status = SubscriptionStatus.pending;
      return PurchaseOutcome.pending;
    }
    if (nextOutcome != PurchaseOutcome.purchased) {
      return nextOutcome;
    }
    _ownedProducts.add(productId);
    if (_hasLifetimeProduct) {
      _status = SubscriptionStatus.lifetime;
    } else if (_hasSubscriptionProduct) {
      _status = SubscriptionStatus.activeSubscription;
    }
    return PurchaseOutcome.purchased;
  }

  @override
  Future<bool> purchaseProduct(String productId) async =>
      (await purchaseWithOutcome(productId)) == PurchaseOutcome.purchased;

  @override
  Future<bool> restorePurchases() async {
    if (isOffline) return false;
    if (_hasLifetimeProduct) {
      _status = SubscriptionStatus.lifetime;
      return true;
    }
    if (_hasSubscriptionProduct) {
      _status = SubscriptionStatus.activeSubscription;
      return true;
    }
    return false;
  }
}

/// Cloud backup interface (disabled by default in 100% offline 1.0).
abstract class CloudBackupService {
  bool get isEnabled;
  String get requiredScope;
  Future<String> syncNow();
}

class GoogleDriveBackupService implements CloudBackupService {
  const GoogleDriveBackupService();

  @override
  bool get isEnabled => AppConfig.enableGoogleDriveSync;

  @override
  String get requiredScope => AppConfig.googleDriveAppDataScope;

  @override
  Future<String> syncNow() async {
    if (!isEnabled) {
      return 'Google Drive AppData sync is disabled in offline mode (scope: $requiredScope).';
    }
    return 'Synced';
  }
}
