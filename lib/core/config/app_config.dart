/// Zero-server application configuration & feature flags for Jotlook.
///
/// All external integrations (Ads, IAP, Cloud Sync, 2.0 extensions) are
/// cleanly disabled by default so the app compiles, runs, and passes all
/// verification checks 100% offline with zero external credentials.
class AppConfig {
  const AppConfig._();

  static const String appName = 'Jotlook';
  static const String brandSloganEn = 'Every memory has its own shape.';
  static const String brandSloganVi = 'Mỗi ký ức đều có một hình dáng riêng.';
  static const String packageId = 'com.phd.jotlook';
  static const String appVersion = '2.0.0';

  /// Feature flags (zero-server defaults).
  static const bool enableAds = false;
  static const bool enableIap = false;
  static const bool enforcePlusGates = false;
  static const bool enableGoogleDriveSync = false;

  /// Jotlook 2.0 extension flags (Section 16 — strictly disabled by default).
  static const bool enableSyncV2 = false;
  static const bool enableFamilySpacesV2 = false;
  static const bool enablePrintBookV2 = false;

  /// Default Trash retention period before permanent cleanup (Section 04).
  static const int defaultTrashRetentionDays = 30;

  /// Built-in offline privacy policy is always shown when empty.
  static const String privacyPolicyUrl = '';

  /// Tasteful subtle footer signature on share cards when user opts in.
  static const String waterMarkText = 'kept on Jotlook';

  /// In-App Purchase product identifiers (V2 Lifetime-first, ready for StoreKit / Play Billing).
  static const String proLifetimeEarlyId = 'jotlook_pro_lifetime_early';
  static const String proLifetimeId = 'jotlook_pro_lifetime';
  static const String themePackId = 'jotlook_theme_pack_1';

  /// Legacy subscription product IDs kept solely for existing user compatibility.
  static const String proMonthlyId = 'jotlook_pro_monthly';
  static const String proYearlyId = 'jotlook_pro_yearly';

  /// Strictly scoped to app-private hidden folder; NEVER request full Drive scope.
  static const String googleDriveAppDataScope =
      'https://www.googleapis.com/auth/drive.appdata';

  /// Editorial motion curve used consistently across the app.
  static const double editorialCurveX1 = 0.22;
  static const double editorialCurveY1 = 1.0;
  static const double editorialCurveX2 = 0.36;
  static const double editorialCurveY2 = 1.0;
}
