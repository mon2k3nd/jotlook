import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Complete Simplification 2-Screen Root Navigation:
/// 0: Camera (default launch screen)
/// 1: Memories (continuous vertical swipe-up / thumbnail tap from Camera)
enum JotlookRootPage { camera, memories }

/// View mode inside Memories:
/// - `feed`: swipe-up single-photo viewer (default)
/// - `grid`: 3-column date-grouped photo grid
/// - `jar`: legacy physics jar alias
/// - `calendar`: month & 12-month year calendar view
enum MemoriesViewMode { feed, grid, jar, calendar }

@immutable
class RootNavState {
  const RootNavState({
    this.activePage = JotlookRootPage.camera,
    this.memoriesViewMode = MemoriesViewMode.feed,
    this.triggerImportOnMemories = false,
    this.openRecapSignal = 0,
    this.recapSelectedMomentIds,
    this.recapScopeLabel,
  });

  final JotlookRootPage activePage;
  final MemoriesViewMode memoriesViewMode;
  final bool triggerImportOnMemories;
  final int openRecapSignal;
  final List<String>? recapSelectedMomentIds;
  final String? recapScopeLabel;

  RootNavState copyWith({
    JotlookRootPage? activePage,
    MemoriesViewMode? memoriesViewMode,
    bool? triggerImportOnMemories,
    int? openRecapSignal,
    List<String>? recapSelectedMomentIds,
    bool clearRecapSelection = false,
    String? recapScopeLabel,
    bool clearRecapScopeLabel = false,
  }) {
    return RootNavState(
      activePage: activePage ?? this.activePage,
      memoriesViewMode: memoriesViewMode ?? this.memoriesViewMode,
      triggerImportOnMemories:
          triggerImportOnMemories ?? this.triggerImportOnMemories,
      openRecapSignal: openRecapSignal ?? this.openRecapSignal,
      recapSelectedMomentIds: clearRecapSelection
          ? null
          : (recapSelectedMomentIds ?? this.recapSelectedMomentIds),
      recapScopeLabel: clearRecapScopeLabel
          ? null
          : (recapScopeLabel ?? this.recapScopeLabel),
    );
  }
}

class RootNavController extends Notifier<RootNavState> {
  @override
  RootNavState build() => const RootNavState();

  void openCamera() {
    if (state.activePage == JotlookRootPage.camera) return;
    state = state.copyWith(activePage: JotlookRootPage.camera);
  }

  void openMemories({
    MemoriesViewMode? viewMode,
    bool triggerImport = false,
  }) {
    state = state.copyWith(
      activePage: JotlookRootPage.memories,
      memoriesViewMode: viewMode ?? state.memoriesViewMode,
      triggerImportOnMemories: triggerImport,
    );
  }

  void toggleCalendarView() {
    final next = state.memoriesViewMode == MemoriesViewMode.calendar
        ? MemoriesViewMode.feed
        : MemoriesViewMode.calendar;
    state = state.copyWith(memoriesViewMode: next);
  }

  void toggleGridView() {
    final next = state.memoriesViewMode == MemoriesViewMode.grid
        ? MemoriesViewMode.feed
        : MemoriesViewMode.grid;
    state = state.copyWith(memoriesViewMode: next);
  }

  void toggleJarView() {
    final next = state.memoriesViewMode == MemoriesViewMode.jar
        ? MemoriesViewMode.feed
        : MemoriesViewMode.jar;
    state = state.copyWith(memoriesViewMode: next);
  }

  void setMemoriesViewMode(MemoriesViewMode mode) {
    if (state.memoriesViewMode == mode) return;
    state = state.copyWith(memoriesViewMode: mode);
  }

  void clearImportTrigger() {
    if (!state.triggerImportOnMemories) return;
    state = state.copyWith(triggerImportOnMemories: false);
  }

  void requestOpenRecap({
    List<String>? selectedMomentIds,
    String? scopeLabel,
  }) {
    state = state.copyWith(
      activePage: JotlookRootPage.memories,
      openRecapSignal: state.openRecapSignal + 1,
      recapSelectedMomentIds: selectedMomentIds,
      clearRecapSelection: selectedMomentIds == null,
      recapScopeLabel: scopeLabel,
      clearRecapScopeLabel: scopeLabel == null,
    );
  }

  void clearCreateSelection() {
    state = state.copyWith(
      clearRecapSelection: true,
      clearRecapScopeLabel: true,
    );
  }
}

final rootNavControllerProvider =
    NotifierProvider<RootNavController, RootNavState>(
  RootNavController.new,
);
