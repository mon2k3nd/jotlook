import 'package:flutter/foundation.dart';

import '../../data/models/moment.dart';
import '../../data/repositories/moment_repository.dart';
import 'memory_access_policy.dart';

@immutable
class RecapExportValidationResult {
  const RecapExportValidationResult({
    required this.allowedMoments,
    required this.blockedMomentIds,
  });

  final List<Moment> allowedMoments;
  final List<String> blockedMomentIds;

  bool get hasBlocked => blockedMomentIds.isNotEmpty;
  bool get isEmpty => allowedMoments.isEmpty;
}

/// Authoritative scope & policy gate for Recap / Studio / PDF / Share (V4.0 A4).
///
/// Guarantees:
/// - Explicit `selectedMomentIds` are NEVER silently replaced by all moments in
///   `momentsControllerProvider`.
/// - Both pre-render AND pre-share phases re-check live SQLite state through
///   [MemoryAccessPolicy.canShowInRecap], catching any moment locked, sealed,
///   or deleted mid-render!
class RecapScopeGuard {
  const RecapScopeGuard._();

  /// Resolves the exact visible moments for a Create/Recap session.
  /// If [selectedMomentIds] is provided (non-null), strictly restricts output
  /// to those IDs while filtering through [MemoryAccessPolicy].
  static List<Moment> resolveScopedMoments({
    required List<Moment> sourceMoments,
    List<String>? selectedMomentIds,
    required MemoryAccessContext accessContext,
    bool sortChronological = true,
  }) {
    Iterable<Moment> candidates = sourceMoments;
    if (selectedMomentIds != null) {
      final allowedSet = selectedMomentIds.toSet();
      candidates = candidates.where((m) => allowedSet.contains(m.id));
    }
    final filtered = candidates
        .where((m) => MemoryAccessPolicy.canShowInRecap(m, accessContext))
        .toList();
    if (sortChronological) {
      filtered.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    } else {
      filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
    return filtered;
  }

  /// Re-validates every moment ID against fresh SQLite state right before
  /// rendering OR right before handing an exported artifact to Share/Gallery!
  static Future<RecapExportValidationResult> revalidateFreshFromRepo({
    required List<String> momentIds,
    required MomentRepository repo,
    required MemoryAccessContext accessContext,
  }) async {
    final allowed = <Moment>[];
    final blocked = <String>[];
    final seen = <String>{};
    for (final id in momentIds) {
      if (!seen.add(id)) continue;
      final fresh = await repo.getById(id);
      if (fresh != null &&
          MemoryAccessPolicy.canShowInRecap(fresh, accessContext)) {
        allowed.add(fresh);
      } else {
        blocked.add(id);
      }
    }
    return RecapExportValidationResult(
      allowedMoments: allowed,
      blockedMomentIds: blocked,
    );
  }
}
