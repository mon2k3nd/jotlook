import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

/// Instant optical film looks for Jotlook 1:1 photography & 1-tap Live Photos.
/// Every look provides:
/// - A real-time 120fps GPU [colorFilter] for the live camera viewfinder
/// - An exact matching 4x5 color matrix applied off-thread to `images/` &
///   `thumbs/` while keeping `originals/<id>.jpg` 100% raw and untouched
/// - Identical coefficients mirrored in Android `RollingLivePhotoBuffer.kt`.
enum JotlookFilmLook {
  original,
  clear,
  warm,
  fade,
}

extension JotlookFilmLookX on JotlookFilmLook {
  String get key => name;

  String label({required bool isVi}) {
    return switch (this) {
      JotlookFilmLook.original => isVi ? 'Gốc' : 'Original',
      JotlookFilmLook.clear => isVi ? 'Sáng trong' : 'Clear Sky',
      JotlookFilmLook.warm => isVi ? 'Nắng chiều' : 'Golden Hour',
      JotlookFilmLook.fade => isVi ? 'Phim mờ' : 'Soft Film',
    };
  }

  /// Subtle swatch tint representing this film look on the quiet Camera dot strip.
  Color get swatchColor => switch (this) {
        JotlookFilmLook.original => const Color(0xFF94A7B8),
        JotlookFilmLook.clear => const Color(0xFF7CC6FA),
        JotlookFilmLook.warm => const Color(0xFFE7B87E),
        JotlookFilmLook.fade => const Color(0xFFB7B6DC),
      };

  JotlookFilmLook get next {
    const all = JotlookFilmLook.values;
    return all[(index + 1) % all.length];
  }

  JotlookFilmLook get previous {
    const all = JotlookFilmLook.values;
    return all[(index - 1 + all.length) % all.length];
  }

  static JotlookFilmLook fromKey(String? raw) {
    if (raw == 'mono') return JotlookFilmLook.fade;
    if (raw == 'skyClear') return JotlookFilmLook.clear;
    for (final look in JotlookFilmLook.values) {
      if (look.name == raw) return look;
    }
    return JotlookFilmLook.original;
  }

  /// Standard 4x5 RGBA color matrix matching Flutter's [ColorFilter.matrix].
  /// Returns `null` for [JotlookFilmLook.original] (zero GPU/CPU overhead).
  List<double>? get colorMatrix => switch (this) {
        JotlookFilmLook.original => null,
        // Airy Japanese/Korean morning clarity: crisp lifted highlights & soft sky cool
        JotlookFilmLook.clear => const <double>[
            1.03, 0.01, 0.00, 0,  8,
            0.00, 1.05, 0.01, 0,  9,
            0.00, 0.02, 1.09, 0, 11,
            0,    0,    0,    1,  0,
          ],
        // Golden afternoon sunlight: warm luminous highlights, calm soft shadows
        JotlookFilmLook.warm => const <double>[
            1.09, 0.04, 0.00, 0,  8,
            0.01, 1.03, 0.00, 0,  3,
            0.00, 0.02, 0.90, 0, -5,
            0,    0,    0,    1,  0,
          ],
        // Soft matte vintage film: gentle lifted blacks & calm editorial pastel tone
        JotlookFilmLook.fade => const <double>[
            0.86, 0.10, 0.04, 0, 18,
            0.05, 0.87, 0.06, 0, 16,
            0.04, 0.09, 0.83, 0, 20,
            0,    0,    0,    1,  0,
          ],
      };

  ColorFilter? get colorFilter {
    final m = colorMatrix;
    return m == null ? null : ColorFilter.matrix(m);
  }

  static const List<double> identityMatrix = <double>[
    1, 0, 0, 0, 0,
    0, 1, 0, 0, 0,
    0, 0, 1, 0, 0,
    0, 0, 0, 1, 0,
  ];

  static const ColorFilter identityColorFilter =
      ColorFilter.matrix(identityMatrix);

  /// Smoothly interpolates the 4x5 GPU color matrix between two film looks for
  /// a 120fps optical cross-dissolve directly on the live camera viewfinder.
  static ColorFilter? lerpColorFilter(
    JotlookFilmLook from,
    JotlookFilmLook to,
    double t,
  ) {
    final clamped = t.clamp(0.0, 1.0);
    if (clamped >= 0.999) return to.colorFilter;
    if (clamped <= 0.001) return from.colorFilter;
    if (from == to) return to.colorFilter;

    final a = from.colorMatrix ?? identityMatrix;
    final b = to.colorMatrix ?? identityMatrix;
    final blended = List<double>.generate(
      20,
      (i) => a[i] + (b[i] - a[i]) * clamped,
      growable: false,
    );
    return ColorFilter.matrix(blended);
  }

  /// Applies the exact same 4x5 color matrix pixel-for-pixel to a decoded
  /// `package:image` frame off the UI thread.
  void applyToImage(img.Image image) {
    final m = colorMatrix;
    if (m == null) return;

    final m0 = m[0], m1 = m[1], m2 = m[2], m4 = m[4];
    final m5 = m[5], m6 = m[6], m7 = m[7], m9 = m[9];
    final m10 = m[10], m11 = m[11], m12 = m[12], m14 = m[14];

    for (final pixel in image) {
      final r = pixel.r.toDouble();
      final g = pixel.g.toDouble();
      final b = pixel.b.toDouble();

      final nr = (m0 * r + m1 * g + m2 * b + m4).round().clamp(0, 255);
      final ng = (m5 * r + m6 * g + m7 * b + m9).round().clamp(0, 255);
      final nb = (m10 * r + m11 * g + m12 * b + m14).round().clamp(0, 255);

      pixel
        ..r = nr
        ..g = ng
        ..b = nb;
    }
  }
}
