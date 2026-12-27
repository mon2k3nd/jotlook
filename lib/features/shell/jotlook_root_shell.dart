import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/jotlook_tokens.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../services/audio_bite_service.dart';
import '../../state/root_nav_provider.dart';
import '../calendar/calendar_hub_screen.dart';
import '../camera/camera_home_screen.dart';

/// V5 Interactive 2-Layer Root Shell:
///
/// - Progress `0.0`: **Camera** (full screen, live viewfinder)
/// - Progress `1.0`: **Memories** (rises from bottom with 32 dp top corners while
///   Camera smoothly scales back to `0.95`!)
///
/// Finger-tracking swipe-up from Camera and swipe-down at top of Memories:
/// - Release past **25% screen height** OR velocity **>= 700 dp/s** opens
///   Memories; otherwise smoothly returns to Camera.
/// - Yields strictly when Camera is pinching/zooming or touching Android system
///   navigation edge insets.
/// - Every swipe gesture has a direct 1-tap button alternative.
class JotlookRootShell extends ConsumerStatefulWidget {
  const JotlookRootShell({
    super.key,
    this.initialPage,
    this.initialMemoriesViewMode,
  });

  final JotlookRootPage? initialPage;
  final MemoriesViewMode? initialMemoriesViewMode;

  @override
  ConsumerState<JotlookRootShell> createState() => _JotlookRootShellState();
}

class _JotlookRootShellState extends ConsumerState<JotlookRootShell>
    with SingleTickerProviderStateMixin {
  static const double _kOpenFractionThreshold = 0.25;
  static const double _kVelocityThreshold = 700.0; // dp/s

  late final AnimationController _sheetCtrl;
  final _memoriesKey = GlobalKey();
  bool _syncedInitial = false;
  bool _isDragging = false;
  bool _isAnimatingProgrammatically = false;
  bool _cameraSettledActive = true;

  @override
  void initState() {
    super.initState();
    final startMemories = widget.initialPage == JotlookRootPage.memories;
    _cameraSettledActive = !startMemories;
    _sheetCtrl = AnimationController(
      vsync: this,
      value: startMemories ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 340),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed ||
            status == AnimationStatus.dismissed) {
          _onSettled(
            _sheetCtrl.value >= 0.5
                ? JotlookRootPage.memories
                : JotlookRootPage.camera,
          );
        }
      });

    if (widget.initialPage != null || widget.initialMemoriesViewMode != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final ctrl = ref.read(rootNavControllerProvider.notifier);
        if (widget.initialPage == JotlookRootPage.memories) {
          ctrl.openMemories(viewMode: widget.initialMemoriesViewMode);
        } else {
          ctrl.openCamera();
          if (widget.initialMemoriesViewMode != null) {
            ctrl.setMemoriesViewMode(widget.initialMemoriesViewMode!);
          }
        }
        setState(() => _syncedInitial = true);
      });
    } else {
      _syncedInitial = true;
    }
  }

  @override
  void dispose() {
    _sheetCtrl.dispose();
    super.dispose();
  }

  void _onSettled(JotlookRootPage page) {
    final shouldCameraBeActive = page == JotlookRootPage.camera;
    if (_cameraSettledActive != shouldCameraBeActive && mounted) {
      setState(() => _cameraSettledActive = shouldCameraBeActive);
    }
    final navCtrl = ref.read(rootNavControllerProvider.notifier);
    if (page == JotlookRootPage.memories) {
      navCtrl.openMemories();
    } else {
      navCtrl.openCamera();
    }
  }

  Future<void> _animateTo(JotlookRootPage target,
      {MemoriesViewMode? viewMode}) async {
    final targetVal = target == JotlookRootPage.memories ? 1.0 : 0.0;
    _isAnimatingProgrammatically = true;
    try {
      if (target == JotlookRootPage.camera) {
        unawaited(AudioBiteService.instance.stopPlayback());
        if (!_cameraSettledActive && mounted) {
          setState(() => _cameraSettledActive = true);
        }
        ref.read(rootNavControllerProvider.notifier).openCamera();
      } else {
        ref
            .read(rootNavControllerProvider.notifier)
            .openMemories(viewMode: viewMode);
      }

      final dur = JotlookMotion.resolve(
        context,
        const Duration(milliseconds: 320),
      );
      if (dur == Duration.zero) {
        _sheetCtrl.value = targetVal;
        _onSettled(target);
        return;
      }
      if (targetVal == 0.0) {
        await _sheetCtrl.animateBack(
          0.0,
          duration: dur,
          curve: kEditorialCurve,
        );
      } else {
        await _sheetCtrl.animateTo(
          1.0,
          duration: dur,
          curve: kEditorialCurve,
        );
      }
    } finally {
      _isAnimatingProgrammatically = false;
    }
  }

  void _handleCameraVerticalDragUpdate(double deltaY, double viewportHeight) {
    if (viewportHeight <= 1.0) return;
    _isDragging = true;
    final next = (_sheetCtrl.value - (deltaY / viewportHeight)).clamp(0.0, 1.0);
    _sheetCtrl.value = next;
  }

  void _handleCameraVerticalDragEnd(double velocityY) {
    _isDragging = false;
    final shouldOpen = _sheetCtrl.value >= _kOpenFractionThreshold ||
        velocityY <= -_kVelocityThreshold;
    if (shouldOpen) {
      HapticFeedback.selectionClick();
      unawaited(
        _animateTo(
          JotlookRootPage.memories,
          viewMode: MemoriesViewMode.feed,
        ),
      );
    } else {
      unawaited(_animateTo(JotlookRootPage.camera));
    }
  }

  void _handleMemoriesPullUpdate(double deltaY, double viewportHeight) {
    if (viewportHeight <= 1.0) return;
    _isDragging = true;
    final next = (_sheetCtrl.value - (deltaY / viewportHeight)).clamp(0.0, 1.0);
    _sheetCtrl.value = next;
  }

  void _handleMemoriesPullEnd(double velocityY) {
    _isDragging = false;
    final shouldClose = _sheetCtrl.value <= (1.0 - _kOpenFractionThreshold) ||
        velocityY >= _kVelocityThreshold;
    if (shouldClose) {
      HapticFeedback.selectionClick();
      unawaited(_animateTo(JotlookRootPage.camera));
    } else {
      unawaited(_animateTo(JotlookRootPage.memories));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;

    ref.listen<RootNavState>(rootNavControllerProvider, (prev, next) {
      if (!_syncedInitial || _isDragging || _isAnimatingProgrammatically) {
        return;
      }
      final targetVal = next.activePage == JotlookRootPage.memories ? 1.0 : 0.0;
      if ((_sheetCtrl.value - targetVal).abs() > 0.01 &&
          !_sheetCtrl.isAnimating) {
        if (next.activePage == JotlookRootPage.camera &&
            !_cameraSettledActive) {
          setState(() => _cameraSettledActive = true);
        }
        final dur = JotlookMotion.resolve(
          context,
          const Duration(milliseconds: 320),
        );
        if (dur == Duration.zero) {
          _sheetCtrl.value = targetVal;
          _onSettled(next.activePage);
        } else if (targetVal == 0.0) {
          unawaited(
            _sheetCtrl.animateBack(
              0.0,
              duration: dur,
              curve: kEditorialCurve,
            ),
          );
        } else {
          unawaited(
            _sheetCtrl.animateTo(
              1.0,
              duration: dur,
              curve: kEditorialCurve,
            ),
          );
        }
      }
    });

    final navPage = ref.watch(
      rootNavControllerProvider.select((s) => s.activePage),
    );
    final activePage = (!_syncedInitial && widget.initialPage != null)
        ? widget.initialPage!
        : navPage;
    final screenH = MediaQuery.sizeOf(context).height;

    return PopScope(
      canPop: activePage == JotlookRootPage.camera,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (activePage != JotlookRootPage.camera) {
          HapticFeedback.selectionClick();
          unawaited(_animateTo(JotlookRootPage.camera));
        }
      },
      child: Scaffold(
        backgroundColor: tokens.background,
        resizeToAvoidBottomInset: false,
        body: AnimatedBuilder(
          animation: _sheetCtrl,
          builder: (context, _) {
            final t = _sheetCtrl.value.clamp(0.0, 1.0);
            // Camera pulls back smoothly to 95% as Memories rises from bottom
            final cameraScale = 1.0 - (0.05 * t);
            final memoriesOffsetY = (1.0 - t) * screenH;
            final topRadius = t >= 0.995 ? 0.0 : 32.0;

            return Stack(
              fit: StackFit.expand,
              children: [
                // Layer 0: Camera (stays mounted to preserve front/back lens & state!)
                Transform.scale(
                  scale: cameraScale,
                  alignment: Alignment.center,
                  child: IgnorePointer(
                    ignoring: t > 0.15,
                    child: CameraHomeScreen(
                      isRootTab: true,
                      isActiveTab: _cameraSettledActive && t < 0.98,
                      onOpenMemories: () => _animateTo(
                        JotlookRootPage.memories,
                        viewMode: MemoriesViewMode.feed,
                      ),
                      onOpenCalendar: () => _animateTo(
                        JotlookRootPage.memories,
                        viewMode: MemoriesViewMode.calendar,
                      ),
                      onVerticalDragUpdate: (dy) =>
                          _handleCameraVerticalDragUpdate(dy, screenH),
                      onVerticalDragEnd: _handleCameraVerticalDragEnd,
                    ),
                  ),
                ),

                // Subtle depth scrim over receding Camera
                if (t > 0.01)
                  IgnorePointer(
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: 0.28 * t),
                    ),
                  ),

                // Layer 1: Memories rising smoothly from bottom with 32 dp top corners
                if (t > 0.001)
                  Transform.translate(
                    offset: Offset(0, memoriesOffsetY),
                    child: ClipRRect(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(topRadius),
                      ),
                      child: CalendarHubScreen(
                        key: _memoriesKey,
                        isRootTab: true,
                        isActivePage: t >= 0.98,
                        onReturnToCamera: () =>
                            _animateTo(JotlookRootPage.camera),
                        onPullDownUpdate: (dy) =>
                            _handleMemoriesPullUpdate(dy, screenH),
                        onPullDownEnd: _handleMemoriesPullEnd,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
