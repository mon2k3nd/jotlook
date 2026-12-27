import 'dart:async';

import 'package:flutter/foundation.dart';

/// V3.0 Section 17 — Shared Priority Levels for the Performance & Resource Governor.
/// Lower enum index = higher execution priority!
enum ResourcePriority {
  /// P0: Saving active captures & preserving user data integrity.
  p0DataSafety,

  /// P1: Live user interaction & Camera pipeline (NEVER starved!).
  p1CameraInteraction,

  /// P2: Active visible viewport rendering & playback.
  p2ActiveViewport,

  /// P3: User-requested exports (PDF, Video, Wallpaper, Capsule).
  p3UserExport,

  /// P4: Resumable backup & offline LAN device transfer.
  p4ResumableBackupTransfer,

  /// P5: Background analysis, embeddings & local indexing.
  p5BackgroundIndexing,

  /// P6: Decorative ambient effects (Weather particles, ambient shaders).
  p6DecorativeEffects,
}

@immutable
class ResourceGovernorState {
  const ResourceGovernorState({
    this.cameraActive = false,
    this.thermalThrottled = false,
    this.batterySaver = false,
    this.lowMemory = false,
    this.lowStorage = false,
    this.reduceMotion = false,
    this.advancedFeaturesDisabled = false,
    this.activeTasksByPriority = const {},
  });

  final bool cameraActive;
  final bool thermalThrottled;
  final bool batterySaver;
  final bool lowMemory;
  final bool lowStorage;
  final bool reduceMotion;
  final bool advancedFeaturesDisabled;
  final Map<ResourcePriority, int> activeTasksByPriority;

  bool get shouldPauseBackgroundIndexing =>
      cameraActive ||
      thermalThrottled ||
      batterySaver ||
      lowMemory ||
      lowStorage ||
      advancedFeaturesDisabled;

  bool get allowDecorativeEffects =>
      !cameraActive &&
      !thermalThrottled &&
      !batterySaver &&
      !lowMemory &&
      !reduceMotion &&
      !advancedFeaturesDisabled;

  bool get allowHeavyGpuEffects =>
      !thermalThrottled &&
      !batterySaver &&
      !lowMemory &&
      !advancedFeaturesDisabled;

  ResourceGovernorState copyWith({
    bool? cameraActive,
    bool? thermalThrottled,
    bool? batterySaver,
    bool? lowMemory,
    bool? lowStorage,
    bool? reduceMotion,
    bool? advancedFeaturesDisabled,
    Map<ResourcePriority, int>? activeTasksByPriority,
  }) {
    return ResourceGovernorState(
      cameraActive: cameraActive ?? this.cameraActive,
      thermalThrottled: thermalThrottled ?? this.thermalThrottled,
      batterySaver: batterySaver ?? this.batterySaver,
      lowMemory: lowMemory ?? this.lowMemory,
      lowStorage: lowStorage ?? this.lowStorage,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      advancedFeaturesDisabled:
          advancedFeaturesDisabled ?? this.advancedFeaturesDisabled,
      activeTasksByPriority:
          activeTasksByPriority ?? this.activeTasksByPriority,
    );
  }
}

/// Cancellable handle returned to background/rendering workers so they stop
/// cleanly when higher-priority work (Camera/Capture) or thermal limits trigger.
class GovernorTaskToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

/// V3.0 Section 17 — Central Performance & Resource Governor.
///
/// Coordinates Camera, Video, Analysis, Local Embeddings/Indexing, Backup,
/// LAN Transfer, GPU Rendering, and Thumbnail generation under strict priority
/// rules (`P0` Data Safety -> `P6` Decorative Effects).
class ResourceGovernorService {
  ResourceGovernorService._();
  static final ResourceGovernorService instance = ResourceGovernorService._();

  final ValueNotifier<ResourceGovernorState> state =
      ValueNotifier<ResourceGovernorState>(const ResourceGovernorState());

  final Set<GovernorTaskToken> _p5Tokens = {};
  final Set<GovernorTaskToken> _p6Tokens = {};

  void updateSignals({
    bool? cameraActive,
    bool? thermalThrottled,
    bool? batterySaver,
    bool? lowMemory,
    bool? lowStorage,
    bool? reduceMotion,
    bool? advancedFeaturesDisabled,
  }) {
    final next = state.value.copyWith(
      cameraActive: cameraActive,
      thermalThrottled: thermalThrottled,
      batterySaver: batterySaver,
      lowMemory: lowMemory,
      lowStorage: lowStorage,
      reduceMotion: reduceMotion,
      advancedFeaturesDisabled: advancedFeaturesDisabled,
    );
    state.value = next;

    // Immediately cancel lower-priority P5/P6 work when camera or pressure fires!
    if (next.shouldPauseBackgroundIndexing) {
      for (final token in List<GovernorTaskToken>.from(_p5Tokens)) {
        token.cancel();
      }
      _p5Tokens.clear();
    }
    if (!next.allowDecorativeEffects) {
      for (final token in List<GovernorTaskToken>.from(_p6Tokens)) {
        token.cancel();
      }
      _p6Tokens.clear();
    }
  }

  /// Checks whether a task at [priority] is permitted to start right now.
  bool canRun(ResourcePriority priority) {
    final s = state.value;
    switch (priority) {
      case ResourcePriority.p0DataSafety:
      case ResourcePriority.p1CameraInteraction:
      case ResourcePriority.p2ActiveViewport:
        return true; // Core capture, safety, and active view NEVER disabled!
      case ResourcePriority.p3UserExport:
        return !s.lowStorage;
      case ResourcePriority.p4ResumableBackupTransfer:
        return !s.lowStorage;
      case ResourcePriority.p5BackgroundIndexing:
        return !s.shouldPauseBackgroundIndexing;
      case ResourcePriority.p6DecorativeEffects:
        return s.allowDecorativeEffects;
    }
  }

  /// Acquires a cancellable task token if [priority] is permitted; returns `null`
  /// when throttled so callers skip or defer gracefully without crashing.
  GovernorTaskToken? tryAcquire(ResourcePriority priority) {
    if (!canRun(priority)) return null;
    final token = GovernorTaskToken();
    if (priority == ResourcePriority.p5BackgroundIndexing) {
      _p5Tokens.add(token);
    } else if (priority == ResourcePriority.p6DecorativeEffects) {
      _p6Tokens.add(token);
    }
    final counts = Map<ResourcePriority, int>.from(
      state.value.activeTasksByPriority,
    );
    counts[priority] = (counts[priority] ?? 0) + 1;
    state.value = state.value.copyWith(activeTasksByPriority: counts);
    return token;
  }

  void release(ResourcePriority priority, GovernorTaskToken token) {
    _p5Tokens.remove(token);
    _p6Tokens.remove(token);
    final counts = Map<ResourcePriority, int>.from(
      state.value.activeTasksByPriority,
    );
    final cur = (counts[priority] ?? 1) - 1;
    if (cur <= 0) {
      counts.remove(priority);
    } else {
      counts[priority] = cur;
    }
    state.value = state.value.copyWith(activeTasksByPriority: counts);
  }

  /// Runs [action] under governor tracking; returns `null` if throttled.
  Future<T?> runGoverned<T>({
    required ResourcePriority priority,
    required Future<T> Function(GovernorTaskToken token) action,
  }) async {
    final token = tryAcquire(priority);
    if (token == null) return null;
    try {
      return await action(token);
    } finally {
      release(priority, token);
    }
  }

  /// Resets all governor signals cleanly (for deterministic unit tests).
  @visibleForTesting
  void resetForTesting() {
    for (final t in _p5Tokens) {
      t.cancel();
    }
    for (final t in _p6Tokens) {
      t.cancel();
    }
    _p5Tokens.clear();
    _p6Tokens.clear();
    state.value = const ResourceGovernorState();
  }
}
