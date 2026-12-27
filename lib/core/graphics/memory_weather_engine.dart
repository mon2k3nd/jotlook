import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/models/moment.dart';
import '../../services/resource_governor_service.dart';
import 'jotlook_graphics_engine.dart';

/// V3.0 Section 07 — 10 Contextual Atmosphere Presets (100% offline, zero Weather API).
/// NOTE: Never claims inferred visual ambiance is actual meteorological weather!
enum MemoryWeatherPreset {
  rain,
  sunset,
  morning,
  night,
  sea,
  fog,
  celebration,
  musicReactive,
  warmLight,
  minimalAmbient,
}

@immutable
class MemoryWeatherRecommendation {
  const MemoryWeatherRecommendation({
    required this.preset,
    required this.reasonVi,
    required this.reasonEn,
    required this.accentColor,
  });

  final MemoryWeatherPreset preset;
  final String reasonVi;
  final String reasonEn;
  final Color accentColor;
}

class MemoryWeatherEngine {
  const MemoryWeatherEngine._();

  static String presetLabel(MemoryWeatherPreset p, {required bool isVi}) {
    return switch (p) {
      MemoryWeatherPreset.rain => isVi ? 'Mưa dịu' : 'Gentle Rain',
      MemoryWeatherPreset.sunset => isVi ? 'Hoàng hôn' : 'Sunset',
      MemoryWeatherPreset.morning => isVi ? 'Sớm mai' : 'Morning Mist',
      MemoryWeatherPreset.night => isVi ? 'Đêm tĩnh' : 'Quiet Night',
      MemoryWeatherPreset.sea => isVi ? 'Gió biển' : 'Sea Breeze',
      MemoryWeatherPreset.fog => isVi ? 'Sương mờ' : 'Soft Fog',
      MemoryWeatherPreset.celebration => isVi ? 'Lễ hội' : 'Celebration',
      MemoryWeatherPreset.musicReactive => isVi ? 'Nhịp âm thanh' : 'Sound Reactive',
      MemoryWeatherPreset.warmLight => isVi ? 'Nắng ấm' : 'Warm Light',
      MemoryWeatherPreset.minimalAmbient => isVi ? 'Tối giản' : 'Minimal Ambient',
    };
  }

  /// Infers a tasteful visual atmosphere preset purely from local moment signals
  /// (color, capture hour, caption/tag keywords, mood, audio presence) — zero
  /// Weather API and zero claims of factual weather reporting.
  static MemoryWeatherRecommendation inferForMoment(
    Moment moment, {
    MemoryWeatherPreset? userOverride,
  }) {
    if (userOverride != null) {
      return MemoryWeatherRecommendation(
        preset: userOverride,
        reasonVi: 'Không khí do bạn tự chọn',
        reasonEn: 'User-selected visual ambiance',
        accentColor: _accentFor(userOverride),
      );
    }

    final text = moment.caption.toLowerCase();
    final hour = moment.createdDateTime.hour;
    final color = Color(moment.dominantColor ?? 0xFF8A8882);
    final hsl = HSLColor.fromColor(color);

    if (text.contains('mưa') || text.contains('rain')) {
      return _rec(
        MemoryWeatherPreset.rain,
        'Gợi ý không khí từ ghi chú',
        'Suggested ambiance from note',
      );
    }
    if (text.contains('biển') || text.contains('sea') || text.contains('beach')) {
      return _rec(
        MemoryWeatherPreset.sea,
        'Gợi ý không khí từ sắc xanh & ghi chú',
        'Suggested coastal ambiance',
      );
    }
    if (text.contains('sinh nhật') || text.contains('birthday') || text.contains('party')) {
      return _rec(
        MemoryWeatherPreset.celebration,
        'Gợi ý không khí lễ hội',
        'Suggested celebration ambiance',
      );
    }
    if (moment.hasAudio && (moment.audioRms ?? 0.0) > 0.35) {
      return _rec(
        MemoryWeatherPreset.musicReactive,
        'Đồng điệu với âm thanh đã lưu',
        'Synced with saved ambient sound',
      );
    }
    if (hour >= 17 && hour <= 19) {
      return _rec(
        MemoryWeatherPreset.sunset,
        'Gợi ý theo khung giờ chiều muộn',
        'Suggested from late-afternoon time',
      );
    }
    if (hour >= 5 && hour <= 9) {
      return _rec(
        MemoryWeatherPreset.morning,
        'Gợi ý theo ánh sáng buổi sáng',
        'Suggested from morning capture time',
      );
    }
    if (hour >= 20 || hour < 5) {
      return _rec(
        MemoryWeatherPreset.night,
        'Gợi ý theo không gian buổi tối',
        'Suggested from evening capture time',
      );
    }
    if (hsl.saturation < 0.14 && hsl.lightness > 0.55) {
      return _rec(
        MemoryWeatherPreset.fog,
        'Gợi ý từ bảng màu dịu nhẹ',
        'Suggested from soft neutral tones',
      );
    }
    if (hsl.hue >= 20 && hsl.hue <= 58 && hsl.lightness > 0.45) {
      return _rec(
        MemoryWeatherPreset.warmLight,
        'Gợi ý từ sắc ấm chủ đạo',
        'Suggested from dominant warm palette',
      );
    }
    return _rec(
      MemoryWeatherPreset.minimalAmbient,
      'Không khí tối giản mặc định',
      'Default calm ambient layer',
    );
  }

  static MemoryWeatherRecommendation _rec(
    MemoryWeatherPreset p,
    String vi,
    String en,
  ) =>
      MemoryWeatherRecommendation(
        preset: p,
        reasonVi: vi,
        reasonEn: en,
        accentColor: _accentFor(p),
      );

  static Color _accentFor(MemoryWeatherPreset p) => switch (p) {
        MemoryWeatherPreset.rain => const Color(0xFF60A5FA),
        MemoryWeatherPreset.sunset => const Color(0xFFF97316),
        MemoryWeatherPreset.morning => const Color(0xFFFDE68A),
        MemoryWeatherPreset.night => const Color(0xFF818CF8),
        MemoryWeatherPreset.sea => const Color(0xFF2DD4BF),
        MemoryWeatherPreset.fog => const Color(0xFFCBD5E1),
        MemoryWeatherPreset.celebration => const Color(0xFF398BC8),
        MemoryWeatherPreset.musicReactive => const Color(0xFFA78BFA),
        MemoryWeatherPreset.warmLight => const Color(0xFFFBBF24),
        MemoryWeatherPreset.minimalAmbient => const Color(0xFF94A3B8),
      };
}

/// Non-obstructive bounded atmosphere overlay that NEVER blocks taps, text, or
/// photos, and automatically disables under Reduce Motion or Battery Saver!
class MemoryWeatherOverlay extends StatefulWidget {
  const MemoryWeatherOverlay({
    super.key,
    required this.preset,
    this.audioEnergy = 0.3,
    this.enabled = true,
  });

  final MemoryWeatherPreset preset;
  final double audioEnergy;
  final bool enabled;

  @override
  State<MemoryWeatherOverlay> createState() => _MemoryWeatherOverlayState();
}

class _MemoryWeatherOverlayState extends State<MemoryWeatherOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final quality = JotlookGraphicsEngine.resolveQuality(
      reduceMotion: reduceMotion,
      governorState: ResourceGovernorService.instance.state.value,
    );
    final active = widget.enabled &&
        widget.preset != MemoryWeatherPreset.minimalAmbient &&
        quality != GraphicsQualityLevel.minimal2d;

    if (active && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!active && _ctrl.isAnimating) {
      _ctrl.stop();
    }
    if (!active) return const SizedBox.shrink();

    final count = JotlookGraphicsEngine.adaptiveParticleBudget(quality);
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (_, _) => CustomPaint(
          painter: _MemoryWeatherPainter(
            preset: widget.preset,
            phase: _ctrl.value,
            particleCount: math.min(count, 36),
            audioEnergy: widget.audioEnergy,
          ),
        ),
      ),
    );
  }
}

class _MemoryWeatherPainter extends CustomPainter {
  const _MemoryWeatherPainter({
    required this.preset,
    required this.phase,
    required this.particleCount,
    required this.audioEnergy,
  });

  final MemoryWeatherPreset preset;
  final double phase;
  final int particleCount;
  final double audioEnergy;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || particleCount <= 0) return;
    final rng = math.Random(preset.index * 997 + 17);

    switch (preset) {
      case MemoryWeatherPreset.rain:
        final p = Paint()
          ..color = const Color(0xFF93C5FD).withValues(alpha: 0.24)
          ..strokeWidth = 1.1
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < particleCount; i++) {
          final x = rng.nextDouble() * size.width;
          final yBase = rng.nextDouble() * size.height;
          final y = (yBase + phase * size.height * 1.4) % size.height;
          canvas.drawLine(Offset(x, y), Offset(x - 2.5, y + 11), p);
        }
      case MemoryWeatherPreset.sunset:
      case MemoryWeatherPreset.warmLight:
      case MemoryWeatherPreset.morning:
        final col = MemoryWeatherEngine._accentFor(preset);
        final glow = Paint()
          ..shader = RadialGradient(
            center: Alignment(
              -0.5 + math.sin(phase * math.pi * 2) * 0.15,
              -0.75,
            ),
            radius: 0.9,
            colors: [
              col.withValues(alpha: 0.16),
              col.withValues(alpha: 0.0),
            ],
          ).createShader(Offset.zero & size);
        canvas.drawRect(Offset.zero & size, glow);
      case MemoryWeatherPreset.night:
      case MemoryWeatherPreset.celebration:
        final col = MemoryWeatherEngine._accentFor(preset);
        for (var i = 0; i < particleCount; i++) {
          final x = rng.nextDouble() * size.width;
          final y = rng.nextDouble() * size.height * 0.65;
          final twinkle =
              0.12 + 0.22 * (0.5 + 0.5 * math.sin((phase * 2 * math.pi) + i));
          canvas.drawCircle(
            Offset(x, y),
            preset == MemoryWeatherPreset.celebration ? 2.2 : 1.3,
            Paint()..color = col.withValues(alpha: twinkle),
          );
        }
      case MemoryWeatherPreset.sea:
      case MemoryWeatherPreset.fog:
        final col = MemoryWeatherEngine._accentFor(preset);
        final y = size.height * (0.76 + 0.03 * math.sin(phase * math.pi * 2));
        final rect = Rect.fromLTWH(0, y - 50, size.width, 100);
        canvas.drawRect(
          rect,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                col.withValues(alpha: 0.0),
                col.withValues(alpha: 0.12),
                col.withValues(alpha: 0.0),
              ],
            ).createShader(rect),
        );
      case MemoryWeatherPreset.musicReactive:
        final center = Offset(size.width * 0.5, size.height * 0.5);
        final r = math.min(size.width, size.height) *
            (0.26 + 0.08 * audioEnergy + 0.04 * math.sin(phase * math.pi * 2));
        canvas.drawCircle(
          center,
          r,
          Paint()
            ..color = const Color(0xFFA78BFA).withValues(alpha: 0.16)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
      case MemoryWeatherPreset.minimalAmbient:
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _MemoryWeatherPainter old) =>
      old.phase != phase ||
      old.preset != preset ||
      old.particleCount != particleCount;
}
