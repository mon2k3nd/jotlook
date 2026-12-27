import 'package:material_ui/material_ui.dart';
import '../utils/journey_icons.dart';

/// Pure icon glyph renderer with ZERO circle/3D background bubble.
/// Renders either a crisp emoji icon (`3d:...`) or a monochrome Lucide vector icon.
class TagIconGlyph extends StatelessWidget {
  const TagIconGlyph({
    super.key,
    required this.iconName,
    this.size = 18,
    this.color,
  });

  final String iconName;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final emoji = JourneyIconCatalog.emojiFor(iconName);
    if (emoji != null) {
      return SizedBox(
        width: size * 1.15,
        height: size * 1.15,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: Text(
            emoji,
            textAlign: TextAlign.center,
            textHeightBehavior: const TextHeightBehavior(
              applyHeightToFirstAscent: false,
              applyHeightToLastDescent: false,
            ),
            style: TextStyle(
              fontSize: size,
              height: 1.0,
            ),
          ),
        ),
      );
    }
    return Icon(
      JourneyIconCatalog.iconFor(iconName),
      size: size,
      color: color,
    );
  }
}
