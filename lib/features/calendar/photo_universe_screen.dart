import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/jotlook_tokens.dart';
import '../../core/graphics/living_bubble_painter.dart';
import '../../core/l10n/app_l10n.dart';
import '../../core/security/memory_access_policy.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/utils/organic_blob.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../data/models/moment.dart';
import '../../state/app_providers.dart';

class _UniverseNode {
  _UniverseNode({
    required this.moment,
    required this.pos,
    required this.radius,
  });

  final Moment moment;
  Offset pos;
  Offset vel = Offset.zero;
  final double radius;
}

/// V5 Vũ trụ ảnh (Photo Universe):
/// - Real photos from the active space (respecting MemoryAccessPolicy)
/// - Balanced cluster of varying-size circular/organic photos around a focal
///   hero photo — ZERO glowing borders, ZERO empty decorative bubbles
/// - Pan empty space to move camera, pinch to zoom, drag individual photo with
///   light inertia & soft collision repulsion (no edge sticking / overlap / jitter)
/// - Tap a photo to open it cleanly while restoring viewport position on return
/// - Right-sized thumbnail decoding, paginated for large libraries, pauses
///   simulation when backgrounded/leaving, includes Static mode & Grid switch
class PhotoUniverseScreen extends ConsumerStatefulWidget {
  const PhotoUniverseScreen({
    super.key,
    required this.onSelectMoment,
    required this.onSwitchToGrid,
  });

  final void Function(Moment moment, List<Moment> scope) onSelectMoment;
  final VoidCallback onSwitchToGrid;

  @override
  ConsumerState<PhotoUniverseScreen> createState() =>
      _PhotoUniverseScreenState();
}

class _PhotoUniverseScreenState extends ConsumerState<PhotoUniverseScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const int _pageSize = 36;
  static const double _worldHalf = 520.0;

  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;
  double _breathTime = 0.0;
  final List<_UniverseNode> _nodes = [];
  String _layoutSignature = '';

  int _pageIndex = 0;
  bool _staticMode = false;
  bool _appBackgrounded = false;

  // Viewport transform (pan + zoom), preserved across opening a photo & returning
  Offset _camOffset = Offset.zero;
  double _camScale = 1.0;
  double _baseScale = 1.0;
  Offset _lastFocal = Offset.zero;
  bool _isPinching = false;

  // Individual dragged node
  String? _draggingId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_onTick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (JotlookMotion.reduceMotion(context)) {
      _staticMode = true;
    }
    _syncTicker();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bg = state != AppLifecycleState.resumed;
    if (_appBackgrounded != bg) {
      _appBackgrounded = bg;
      _syncTicker();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    super.dispose();
  }

  void _syncTicker() {
    final shouldRun = !_staticMode && !_appBackgrounded && _nodes.isNotEmpty;
    if (shouldRun && !_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    } else if (!shouldRun && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _ensureLayout(List<Moment> pageMoments) {
    final sig = '${pageMoments.length}:${pageMoments.map((e) => e.id).join(',')}';
    if (sig == _layoutSignature) return;
    _layoutSignature = sig;
    _nodes.clear();
    if (pageMoments.isEmpty) {
      _syncTicker();
      return;
    }

    // Golden-angle sunflower spiral around focal hero photo (index 0)
    // Dramatic focal hierarchy: central hero 86 dp radius, inner ring 46..56, outer 30..40
    const goldenAngle = 2.399963229728653;
    for (var i = 0; i < pageMoments.length; i++) {
      final m = pageMoments[i];
      final double radius;
      Offset pos;
      if (i == 0) {
        radius = 86.0;
        pos = Offset.zero;
      } else {
        final hash = m.id.hashCode.abs();
        radius = i <= 6
            ? (46.0 + (hash % 10).toDouble())
            : (30.0 + (hash % 12).toDouble());
        final rDist = 96.0 + 46.0 * math.sqrt(i.toDouble());
        final angle = i * goldenAngle + ((hash % 360) * 0.0012);
        pos = Offset(rDist * math.cos(angle), rDist * math.sin(angle));
      }
      _nodes.add(_UniverseNode(moment: m, pos: pos, radius: radius));
    }

    // Run 34 settling steps immediately so initial cluster has balanced negative space
    for (var step = 0; step < 34; step++) {
      _relaxCollisions(dt: 0.016, settleOnly: true);
    }
    _syncTicker();
  }

  void _onTick(Duration elapsed) {
    if (_staticMode || _appBackgrounded || _nodes.isEmpty) return;
    if (_lastTick == Duration.zero) {
      _lastTick = elapsed;
      return;
    }
    final dt = ((elapsed - _lastTick).inMicroseconds / 1e6).clamp(0.004, 0.032);
    _lastTick = elapsed;
    _breathTime += dt;

    _relaxCollisions(dt: dt, settleOnly: false);
    if (mounted) {
      setState(() {});
    }
  }

  bool _relaxCollisions({required double dt, required bool settleOnly}) {
    var anyMotion = false;
    const minGap = 12.0;

    // Pairwise soft repulsion
    for (var i = 0; i < _nodes.length; i++) {
      final a = _nodes[i];
      for (var j = i + 1; j < _nodes.length; j++) {
        final b = _nodes[j];
        final delta = b.pos - a.pos;
        final dist = delta.distance;
        final minDist = a.radius + b.radius + minGap;
        if (dist < minDist) {
          final dir = dist > 0.001 ? delta / dist : const Offset(1, 0);
          final overlap = minDist - dist;
          final push = dir * (overlap * 0.42);
          if (a.moment.id != _draggingId) {
            a.pos -= push;
            if (!settleOnly) a.vel -= push * 2.2;
          }
          if (b.moment.id != _draggingId) {
            b.pos += push;
            if (!settleOnly) b.vel += push * 2.2;
          }
          anyMotion = true;
        }
      }
    }

    // Gentle centering gravity & exponential damping (prevents edge sticking or infinite jitter)
    for (var i = 0; i < _nodes.length; i++) {
      final n = _nodes[i];
      if (n.moment.id == _draggingId) continue;

      if (!settleOnly) {
        // Mild spring toward cluster cohesion when far out
        final distFromCenter = n.pos.distance;
        if (distFromCenter > _worldHalf * 0.85) {
          final pull = -n.pos / distFromCenter * (distFromCenter - _worldHalf * 0.85) * 0.9;
          n.vel += pull * dt;
        }
        n.pos += n.vel * dt;
        n.vel *= math.pow(0.08, dt).toDouble();
        if (n.vel.distance < 1.2) {
          n.vel = Offset.zero;
        } else {
          anyMotion = true;
        }
      }

      // Soft world clamp
      if (n.pos.dx.abs() > _worldHalf || n.pos.dy.abs() > _worldHalf) {
        n.pos = Offset(
          n.pos.dx.clamp(-_worldHalf, _worldHalf),
          n.pos.dy.clamp(-_worldHalf, _worldHalf),
        );
      }
    }
    return anyMotion;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final settings = ref.watch(settingsControllerProvider);
    final isVi = AppL10n.of(context, settings.language).isVi;
    final all = ref.watch(momentsControllerProvider).value ?? const [];
    final visible = MemoryAccessPolicy.filterVisible(
      all,
      MemoryAccessContext(isAppLocked: false),
    );

    final totalPages = math.max(1, (visible.length / _pageSize).ceil());
    final safePage = _pageIndex.clamp(0, totalPages - 1);
    final start = safePage * _pageSize;
    final pageMoments = visible.skip(start).take(_pageSize).toList();
    _ensureLayout(pageMoments);
    final focalMoment = pageMoments.isNotEmpty ? pageMoments.first : null;
    final focalAmbient = PhotoAmbientAura.resolveAmbientColor(
      focalMoment?.dominantColor,
      isDark: tokens.isDark,
    );
    final isPannedOrZoomed =
        _camOffset.distance > 24.0 || (_camScale - 1.0).abs() > 0.08;

    return Scaffold(
      backgroundColor: tokens.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Soft darkroom aura radiating from focal photo's real dominant color
          PhotoAmbientAura(
            dominantColorArgb: focalMoment?.dominantColor,
            alignment: Alignment.center,
            radius: 0.90,
            intensity: 0.95,
          ),
          SafeArea(
            child: Column(
              children: [
                JotlookTopBar(
                  left: StrokeIconButton(
                    icon: LucideIcons.arrowLeft,
                    tooltip: isVi ? 'Quay lại' : 'Back',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  center: Text(
                    isVi ? 'Vũ trụ ảnh' : 'Photo Universe',
                    style: JotlookTypography.title(tokens.textPrimary),
                  ),
                  right: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StrokeIconButton(
                        icon:
                            _staticMode ? LucideIcons.play : LucideIcons.pause,
                        size: 20,
                        tooltip: _staticMode
                            ? (isVi ? 'Bật chuyển động' : 'Enable motion')
                            : (isVi ? 'Chế độ tĩnh' : 'Static mode'),
                        onTap: () {
                          setState(() => _staticMode = !_staticMode);
                          _syncTicker();
                        },
                      ),
                      StrokeIconButton(
                        icon: LucideIcons.layoutGrid,
                        size: 21,
                        tooltip: isVi ? 'Chuyển sang lưới' : 'Switch to grid',
                        onTap: () {
                          Navigator.of(context).pop();
                          widget.onSwitchToGrid();
                        },
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: visible.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              isVi
                                  ? 'Chưa có ảnh trong sổ này.'
                                  : 'No photos yet.',
                              style:
                                  JotlookTypography.body(tokens.textSecondary),
                            ),
                          ),
                        )
                      : LayoutBuilder(
                          builder: (context, box) {
                            final center =
                                Offset(box.maxWidth / 2, box.maxHeight / 2);
                            return GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onScaleStart: (d) {
                                _isPinching = d.pointerCount >= 2;
                                _baseScale = _camScale;
                                _lastFocal = d.focalPoint;
                              },
                              onScaleUpdate: (d) {
                                if (_draggingId != null) return;
                                setState(() {
                                  if (d.pointerCount >= 2 || _isPinching) {
                                    _camScale =
                                        (_baseScale * d.scale).clamp(0.55, 2.4);
                                  }
                                  final delta = d.focalPoint - _lastFocal;
                                  _lastFocal = d.focalPoint;
                                  _camOffset += delta;
                                  _camOffset = Offset(
                                    _camOffset.dx.clamp(-650.0, 650.0),
                                    _camOffset.dy.clamp(-650.0, 650.0),
                                  );
                                });
                              },
                              onScaleEnd: (_) => _isPinching = false,
                              child: ClipRect(
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    for (var i = _nodes.length - 1; i >= 0; i--)
                                      _buildNodeWidget(
                                        index: i,
                                        node: _nodes[i],
                                        viewportCenter: center,
                                        scope: visible,
                                        tokens: tokens,
                                        focalAmbient: focalAmbient,
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
                // Quiet floating context bar (focal count + recenter / pagination)
                if (visible.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (totalPages > 1)
                          StrokeIconButton(
                            icon: LucideIcons.chevronLeft,
                            size: 19,
                            tooltip: isVi ? 'Trang trước' : 'Previous',
                            onTap: safePage > 0
                                ? () => setState(() {
                                      _pageIndex = safePage - 1;
                                      _camOffset = Offset.zero;
                                    })
                                : null,
                          ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.surface,
                            borderRadius: JotlookRadius.brFull,
                            border: Border.all(
                              color: tokens.hairline,
                              width: 0.75,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                isVi
                                    ? '${visible.length} kỷ niệm'
                                    : '${visible.length} memories',
                                style: JotlookTypography.caption(
                                  tokens.textSecondary,
                                ).copyWith(fontWeight: FontWeight.w500),
                              ),
                              if (totalPages > 1) ...[
                                Text(
                                  ' · ${safePage + 1}/$totalPages',
                                  style: JotlookTypography.numeric(
                                    tokens.textMuted,
                                    size: 12.5,
                                  ),
                                ),
                              ],
                              if (isPannedOrZoomed) ...[
                                const SizedBox(width: 10),
                                GestureDetector(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      _camOffset = Offset.zero;
                                      _camScale = 1.0;
                                    });
                                  },
                                  child: Text(
                                    isVi ? 'Về tâm' : 'Center',
                                    style: JotlookTypography.caption(
                                      tokens.textPrimary,
                                    ).copyWith(fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (totalPages > 1)
                          StrokeIconButton(
                            icon: LucideIcons.chevronRight,
                            size: 19,
                            tooltip: isVi ? 'Trang sau' : 'Next',
                            onTap: safePage < totalPages - 1
                                ? () => setState(() {
                                      _pageIndex = safePage + 1;
                                      _camOffset = Offset.zero;
                                    })
                                : null,
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNodeWidget({
    required int index,
    required _UniverseNode node,
    required Offset viewportCenter,
    required List<Moment> scope,
    required JotlookThemeTokens tokens,
    required Color? focalAmbient,
  }) {
    final isHero = index == 0;
    final phase = (node.moment.id.hashCode.abs() % 628) / 100.0;
    final drift = (_staticMode || _draggingId == node.moment.id)
        ? Offset.zero
        : Offset(
            math.sin(_breathTime * 0.55 + phase) * (isHero ? 1.4 : 2.2),
            math.cos(_breathTime * 0.45 + phase * 1.3) * (isHero ? 1.4 : 2.2),
          );
    final screenPos =
        viewportCenter + _camOffset + ((node.pos + drift) * _camScale);
    final d = node.radius * 2.0 * _camScale;
    final decodeW = (d * 2.0).clamp(120.0, 380.0).round();
    final spec = node.moment.effectiveBlobSpec;

    return Positioned(
      left: screenPos.dx - d / 2,
      top: screenPos.dy - d / 2,
      width: d,
      height: d,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.lightImpact();
          widget.onSelectMoment(node.moment, scope);
        },
        onPanStart: (_) {
          _draggingId = node.moment.id;
          node.vel = Offset.zero;
        },
        onPanUpdate: (details) {
          setState(() {
            node.pos += details.delta / _camScale;
            node.vel = (details.delta / _camScale) * 26.0;
          });
          if (_staticMode) {
            _relaxCollisions(dt: 0.016, settleOnly: true);
          }
        },
        onPanEnd: (details) {
          if (_draggingId == node.moment.id) {
            _draggingId = null;
            if (!_staticMode) {
              node.vel = (details.velocity.pixelsPerSecond / _camScale) * 0.25;
            }
          }
        },
        onPanCancel: () {
          if (_draggingId == node.moment.id) _draggingId = null;
        },
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            if (isHero)
              IgnorePointer(
                child: CustomPaint(
                  painter: OrganicBlobShadowPainter(
                    spec: spec,
                    isDark: tokens.isDark,
                    ambientTint: focalAmbient,
                    elevation: 1.1,
                  ),
                ),
              ),
            ClipPath(
              clipper: OrganicBlobClipper(spec),
              child: RelativeImage(
                relativePath: node.moment.thumbPath,
                cacheWidth: decodeW,
              ),
            ),
            IgnorePointer(
              child: CustomPaint(
                painter: LivingBubbleOverlayPainter(
                  path: OrganicBlobPathGenerator.buildPath(
                    Size.square(d),
                    spec,
                  ),
                  tokens: tokens,
                  intensity: isHero ? 0.9 : 0.45,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
