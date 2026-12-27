import 'package:material_ui/material_ui.dart';

import '../design_system/jotlook_components.dart';
import '../design_system/jotlook_tokens.dart';
import '../theme/jotlook_theme.dart';

enum JotlookSlideDirection {
  fromLeft,
  fromRight,
  fromBottom,
  fromTop,
}

/// Precision spatial transition using Jotlook's signature geometric sweep curve.
/// Automatically degrades to an instant/gentle cross-fade when OS Reduce Motion
/// is enabled.
class JotlookPageRoute<T> extends PageRouteBuilder<T> {
  JotlookPageRoute({
    required WidgetBuilder builder,
    this.direction = JotlookSlideDirection.fromRight,
    this.originAlignment,
    Duration duration = JotlookMotion.page,
    Duration reverseDuration = const Duration(milliseconds: 240),
  }) : super(
          transitionDuration: duration,
          reverseTransitionDuration: reverseDuration,
          pageBuilder: (context, animation, secondaryAnimation) =>
              builder(context),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            if (JotlookMotion.reduceMotion(context)) {
              return FadeTransition(opacity: animation, child: child);
            }

            final curved = CurvedAnimation(
              parent: animation,
              curve: kEditorialCurve,
              reverseCurve: JotlookMotion.exitCurve,
            );
            final secCurved = CurvedAnimation(
              parent: secondaryAnimation,
              curve: kEditorialCurve,
              reverseCurve: Curves.easeOutCubic,
            );

            final recessedChild = AnimatedBuilder(
              animation: secCurved,
              child: child,
              builder: (_, c) {
                final s = secCurved.value;
                if (s <= 0.001) return c!;
                final scale = 1.0 - 0.028 * s;
                return Transform.scale(
                  scale: scale,
                  alignment: Alignment.center,
                  child: Opacity(
                    opacity: (1.0 - 0.12 * s).clamp(0.0, 1.0),
                    child: c,
                  ),
                );
              },
            );

            if (originAlignment != null) {
              final slideBegin = switch (direction) {
                JotlookSlideDirection.fromLeft => const Offset(-0.10, -0.03),
                JotlookSlideDirection.fromRight => const Offset(0.10, -0.03),
                JotlookSlideDirection.fromBottom => const Offset(0.0, 0.10),
                JotlookSlideDirection.fromTop => const Offset(0.0, -0.10),
              };
              return SlideTransition(
                position: Tween<Offset>(
                  begin: slideBegin,
                  end: Offset.zero,
                ).animate(curved),
                child: FadeTransition(
                  opacity: Tween<double>(begin: 0.0, end: 1.0).animate(curved),
                  child: ScaleTransition(
                    alignment: originAlignment,
                    scale: Tween<double>(begin: 0.95, end: 1.0).animate(curved),
                    child: recessedChild,
                  ),
                ),
              );
            }

            final beginOffset = switch (direction) {
              JotlookSlideDirection.fromLeft => const Offset(-1.0, 0.0),
              JotlookSlideDirection.fromRight => const Offset(1.0, 0.0),
              JotlookSlideDirection.fromBottom => const Offset(0.0, 1.0),
              JotlookSlideDirection.fromTop => const Offset(0.0, -1.0),
            };

            return SlideTransition(
              position: Tween<Offset>(
                begin: beginOffset,
                end: Offset.zero,
              ).animate(curved),
              child: FadeTransition(
                opacity: Tween<double>(begin: 0.35, end: 1.0).animate(curved),
                child: recessedChild,
              ),
            );
          },
        );

  final JotlookSlideDirection direction;
  final Alignment? originAlignment;
}

/// Clean architectural elevated modal bottom sheet (single-surface, responsive
/// max-width on tablets, zero heavy BackdropFilter GPU lag).
Future<T?> showJotlookFrostedSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
}) {
  final tokens = context.tokens;
  final layout = JotlookLayoutInfo.of(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    backgroundColor: Colors.transparent,
    elevation: 0,
    constraints: BoxConstraints(
      maxWidth: layout.isCompact ? double.infinity : 560,
    ),
    barrierColor: Colors.black.withValues(alpha: tokens.isDark ? 0.60 : 0.34),
    builder: (ctx) {
      final sheetTokens = ctx.tokens;
      return ClipRRect(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(JotlookRadius.xl),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: sheetTokens.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(JotlookRadius.xl),
            ),
            border: Border(
              top: BorderSide(
                color: sheetTokens.hairline,
                width: 1.0,
              ),
            ),
          ),
          child: builder(ctx),
        ),
      );
    },
  );
}

/// Clean accessible confirmation bottom sheet using standardized `JotlookButton`s.
Future<bool> showJotlookConfirmSheet({
  required BuildContext context,
  required String title,
  required String message,
  required String cancelLabel,
  required String confirmLabel,
  bool isDestructive = false,
}) async {
  final res = await showJotlookFrostedSheet<bool>(
    context: context,
    builder: (ctx) {
      final tokens = ctx.tokens;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            JotlookSpacing.s24,
            JotlookSpacing.s12,
            JotlookSpacing.s24,
            JotlookSpacing.s24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 3.5,
                  margin: const EdgeInsets.only(bottom: JotlookSpacing.s20),
                  decoration: BoxDecoration(
                    color: tokens.hairline,
                    borderRadius: JotlookRadius.brFull,
                  ),
                ),
              ),
              Text(
                title,
                style: JotlookTypography.title(tokens.textPrimary),
              ),
              const SizedBox(height: JotlookSpacing.s8),
              Text(
                message,
                style: JotlookTypography.body(tokens.textSecondary),
              ),
              const SizedBox(height: JotlookSpacing.s24),
              Row(
                children: [
                  Expanded(
                    child: JotlookButton(
                      label: cancelLabel,
                      variant: JotlookButtonVariant.secondary,
                      fullWidth: true,
                      onPressed: () => Navigator.pop(ctx, false),
                    ),
                  ),
                  const SizedBox(width: JotlookSpacing.s12),
                  Expanded(
                    child: JotlookButton(
                      label: confirmLabel,
                      variant: isDestructive
                          ? JotlookButtonVariant.destructive
                          : JotlookButtonVariant.primary,
                      fullWidth: true,
                      onPressed: () => Navigator.pop(ctx, true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
  return res == true;
}

/// Smooth staggered fade+slide entrance respecting OS Reduce Motion.
class EditorialEntrance extends StatefulWidget {
  const EditorialEntrance({
    super.key,
    required this.child,
    this.delayMs = 0,
    this.offsetY = 12,
  });

  final Widget child;
  final int delayMs;
  final double offsetY;

  @override
  State<EditorialEntrance> createState() => _EditorialEntranceState();
}

class _EditorialEntranceState extends State<EditorialEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _anim;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: JotlookMotion.page,
    );
    _anim = CurvedAnimation(parent: _controller, curve: kEditorialCurve);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (JotlookMotion.reduceMotion(context)) {
      _controller.value = 1.0;
    } else if (widget.delayMs == 0) {
      _controller.forward();
    } else {
      Future.delayed(Duration(milliseconds: widget.delayMs), () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (JotlookMotion.reduceMotion(context)) return widget.child;
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, child) {
        final v = _anim.value;
        return Opacity(
          opacity: v.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, widget.offsetY * (1.0 - v)),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}
