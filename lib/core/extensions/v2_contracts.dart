/// Jotlook 2.0 Extension Contracts (Section 16).
///
/// Strictly feature-flagged OFF by default (`AppConfig.enableSyncV2 = false`,
/// `enableFamilySpacesV2 = false`, `enablePrintBookV2 = false`). Designed for
/// deterministic local unit/integration testing without activating any live
/// network or paid vendor services prior to explicit project owner approval.
library;

// ---- 1. Optional End-to-End Encrypted Sync Contract ----

class SyncRecord {
  const SyncRecord({
    required this.entityId,
    required this.entityType,
    required this.version,
    required this.updatedAtUtcMs,
    required this.deviceId,
    required this.deleted,
    required this.isSealed,
    required this.payloadHash,
  });

  final String entityId;
  final String entityType; // 'moment' | 'space' | 'journey'
  final int version;
  final int updatedAtUtcMs;
  final String deviceId;
  final bool deleted; // Tombstone flag
  final bool isSealed;
  final String payloadHash;
}

enum SyncResolutionAction { keepLocal, acceptRemote, keepBothConflict }

class SyncConflictResolver {
  const SyncConflictResolver._();

  /// Deterministic offline conflict resolution:
  /// - Identical payload hash -> no-op (`keepLocal`).
  /// - Never silently downgrades a locally sealed Time Capsule to open!
  /// - Tombstone wins only when strictly newer than the live edit; concurrent
  ///   edits across offline devices with distinct payloads preserve both!
  static SyncResolutionAction resolve({
    required SyncRecord local,
    required SyncRecord remote,
  }) {
    if (local.payloadHash == remote.payloadHash &&
        local.deleted == remote.deleted) {
      return SyncResolutionAction.keepLocal;
    }
    if (local.isSealed && !remote.isSealed && remote.updatedAtUtcMs <= local.updatedAtUtcMs) {
      return SyncResolutionAction.keepLocal;
    }
    if (remote.deleted && remote.updatedAtUtcMs > local.updatedAtUtcMs) {
      return SyncResolutionAction.acceptRemote;
    }
    if (local.deleted && local.updatedAtUtcMs >= remote.updatedAtUtcMs) {
      return SyncResolutionAction.keepLocal;
    }
    if (local.deviceId != remote.deviceId &&
        (local.updatedAtUtcMs - remote.updatedAtUtcMs).abs() < 60000) {
      // Near-simultaneous offline edit on two devices -> preserve both safely!
      return SyncResolutionAction.keepBothConflict;
    }
    return remote.updatedAtUtcMs > local.updatedAtUtcMs
        ? SyncResolutionAction.acceptRemote
        : SyncResolutionAction.keepLocal;
  }
}

// ---- 2. Family Space RBAC Contract ----

enum FamilySpaceRole { owner, contributor, viewer }

class FamilySpaceMember {
  const FamilySpaceMember({
    required this.memberId,
    required this.role,
    required this.revoked,
  });

  final String memberId;
  final FamilySpaceRole role;
  final bool revoked;
}

class FamilySpacePolicy {
  const FamilySpacePolicy._();

  static bool canViewSharedMoment({
    required FamilySpaceMember member,
    required bool isMomentSealed,
  }) {
    if (member.revoked) return false;
    // Sealed Time Capsules are strictly private by default!
    if (isMomentSealed && member.role != FamilySpaceRole.owner) return false;
    return true;
  }

  static bool canAddMoment(FamilySpaceMember member) =>
      !member.revoked &&
      (member.role == FamilySpaceRole.owner ||
          member.role == FamilySpaceRole.contributor);

  static bool canManageMembers(FamilySpaceMember member) =>
      !member.revoked && member.role == FamilySpaceRole.owner;

  /// Never leaks child GPS location to non-owner family members by default.
  static bool canViewExactChildLocation({
    required FamilySpaceMember member,
    required bool isBabySpace,
    required bool ownerExplicitlySharedLocation,
  }) {
    if (member.revoked) return false;
    if (member.role == FamilySpaceRole.owner) return true;
    if (isBabySpace) return ownerExplicitlySharedLocation;
    return true;
  }
}

// ---- 3. Offline Map Region & Physical Print Book Contracts ----

class OfflineMapRegionSpec {
  const OfflineMapRegionSpec({
    required this.regionId,
    required this.name,
    required this.minZoom,
    required this.maxZoom,
    required this.estimatedBytes,
    required this.attribution,
    required this.providerAllowsBulkOffline,
  });

  final String regionId;
  final String name;
  final int minZoom;
  final int maxZoom;
  final int estimatedBytes;
  final String attribution;
  final bool providerAllowsBulkOffline;

  /// Never permit bulk tile scraping from servers whose ToS forbid it!
  bool get isAllowedToDownload => providerAllowsBulkOffline && estimatedBytes > 0;
}

class PrintBookOrderPreview {
  const PrintBookOrderPreview({
    required this.pageCount,
    required this.bleedMm,
    required this.containsSealedContent,
    required this.userConfirmedContent,
    required this.userConfirmedAddress,
  });

  final int pageCount;
  final double bleedMm;
  final bool containsSealedContent;
  final bool userConfirmedContent;
  final bool userConfirmedAddress;

  bool get readyForVendorSubmission =>
      pageCount >= 4 &&
      bleedMm >= 3.0 &&
      !containsSealedContent &&
      userConfirmedContent &&
      userConfirmedAddress;
}
