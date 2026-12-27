import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/jotlook_theme.dart';
import 'jotlook_tokens.dart';

/// Official Jotlook Brand Mark widget using pristine assets from
/// `assets/branding/` (never redrawn or distorted, safe on both Dark & Light).
class JotlookBrandMark extends StatelessWidget {
  const JotlookBrandMark({
    super.key,
    this.size = 36,
    this.showBadgeFrame = true,
  });

  final double size;

  /// When true, renders the official opaque icon inside a precision geometric
  /// container so white strokes always maintain maximal contrast on Light Mode.
  final bool showBadgeFrame;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    if (!showBadgeFrame && tokens.isDark) {
      return Semantics(
        image: true,
        label: 'Jotlook',
        child: Image.asset(
          JotlookBrandTokens.masterLogoAsset,
          width: size,
          height: size,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
        ),
      );
    }

    final radius = (size * 0.26).clamp(JotlookRadius.sm, JotlookRadius.lg);
    return Semantics(
      image: true,
      label: 'Jotlook',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(
            color: tokens.hairline.withValues(alpha: 0.75),
            width: 0.65,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Image.asset(
          tokens.isDark
              ? JotlookBrandTokens.darkIconAsset
              : JotlookBrandTokens.lightIconAsset,
          width: size,
          height: size,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
        ),
      ),
    );
  }
}

enum JotlookButtonVariant {
  primary,
  secondary,
  outline,
  ghost,
  destructive,
}

enum JotlookButtonSize { sm, md, lg }

/// Standardized accessible button obeying WCAG 2.2 AA contrast & >= 48dp hit target.
class JotlookButton extends StatefulWidget {
  const JotlookButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = JotlookButtonVariant.primary,
    this.size = JotlookButtonSize.md,
    this.icon,
    this.trailingIcon,
    this.loading = false,
    this.fullWidth = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final JotlookButtonVariant variant;
  final JotlookButtonSize size;
  final IconData? icon;
  final IconData? trailingIcon;
  final bool loading;
  final bool fullWidth;

  @override
  State<JotlookButton> createState() => _JotlookButtonState();
}

class _JotlookButtonState extends State<JotlookButton> {
  bool _pressed = false;

  bool get _enabled => widget.onPressed != null && !widget.loading;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final height = switch (widget.size) {
      JotlookButtonSize.sm => 40.0,
      JotlookButtonSize.md => 48.0,
      JotlookButtonSize.lg => 52.0,
    };
    final hPad = switch (widget.size) {
      JotlookButtonSize.sm => JotlookSpacing.s12,
      JotlookButtonSize.md => JotlookSpacing.s20,
      JotlookButtonSize.lg => JotlookSpacing.s24,
    };
    final fontSize = switch (widget.size) {
      JotlookButtonSize.sm => 13.0,
      JotlookButtonSize.md => 14.0,
      JotlookButtonSize.lg => 15.0,
    };

    Color bg;
    Color fg;
    Color borderColor = Colors.transparent;

    switch (widget.variant) {
      case JotlookButtonVariant.primary:
        // Soft Sky Deep (#256FA8 + white in Light) / Luminous Moonlight (#A4D8FF + deep ink in Dark)
        bg = tokens.isDark ? tokens.brandAccent : tokens.brandAccentAccessible;
        fg = tokens.accentForeground;
      case JotlookButtonVariant.secondary:
        bg = tokens.selectedSurface;
        fg = tokens.textPrimary;
      case JotlookButtonVariant.outline:
        bg = Colors.transparent;
        fg = tokens.textPrimary;
        borderColor = tokens.hairline;
      case JotlookButtonVariant.ghost:
        bg = Colors.transparent;
        fg = tokens.textSecondary;
      case JotlookButtonVariant.destructive:
        bg = tokens.error;
        fg = Colors.white;
    }

    final dur = JotlookMotion.resolve(context, JotlookMotion.instant);

    Widget inner = AnimatedScale(
      scale: (_pressed && _enabled) ? 0.97 : 1.0,
      duration: dur,
      curve: JotlookMotion.standardCurve,
      child: Opacity(
        opacity: _enabled ? 1.0 : 0.45,
        child: Container(
          constraints: BoxConstraints(minHeight: height),
          width: widget.fullWidth ? double.infinity : null,
          padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: JotlookRadius.brLg,
            border: borderColor == Colors.transparent
                ? null
                : Border.all(color: borderColor, width: 0.9),
          ),
          child: Row(
            mainAxisSize:
                widget.fullWidth ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.loading)
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.0,
                    color: fg,
                  ),
                )
              else ...[
                if (widget.icon != null) ...[
                  Icon(widget.icon, size: JotlookIconSizes.sm, color: fg),
                  const SizedBox(width: JotlookSpacing.s8),
                ],
                Flexible(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg,
                      fontSize: fontSize,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.0,
                    ),
                  ),
                ),
                if (widget.trailingIcon != null) ...[
                  const SizedBox(width: JotlookSpacing.s8),
                  Icon(
                    widget.trailingIcon,
                    size: JotlookIconSizes.sm,
                    color: fg,
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: Align(
          alignment: Alignment.center,
          widthFactor: widget.fullWidth ? null : 1.0,
          heightFactor: 1.0,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: _enabled ? (_) => setState(() => _pressed = true) : null,
            onTapUp: _enabled ? (_) => setState(() => _pressed = false) : null,
            onTapCancel: _enabled ? () => setState(() => _pressed = false) : null,
            onTap: _enabled
                ? () {
                    HapticFeedback.lightImpact();
                    widget.onPressed!();
                  }
                : null,
            child: inner,
          ),
        ),
      ),
    );
  }
}

/// Calm borderless airy surface container (no decorative outline soup).
class JotlookSurfaceCard extends StatelessWidget {
  const JotlookSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(JotlookSpacing.s16),
    this.margin,
    this.elevated = false,
    this.highlighted = false,
    this.borderRadius = JotlookRadius.lg,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final bool elevated;
  final bool highlighted;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: highlighted
            ? tokens.selectedSurface
            : (elevated ? tokens.surfaceElevated : tokens.surface),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: child,
    );
  }
}

/// Unified high-contrast input field with brand focus ring & accessible clear action.
class JotlookTextField extends StatelessWidget {
  const JotlookTextField({
    super.key,
    required this.controller,
    required this.hintText,
    this.labelText,
    this.errorText,
    this.prefixIcon,
    this.maxLength,
    this.maxLines = 1,
    this.autofocus = false,
    this.onChanged,
    this.onClear,
  });

  final TextEditingController controller;
  final String hintText;
  final String? labelText;
  final String? errorText;
  final IconData? prefixIcon;
  final int? maxLength;
  final int maxLines;
  final bool autofocus;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final hasText = controller.text.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (labelText != null) ...[
          Text(
            labelText!,
            style: JotlookTypography.label(tokens.textSecondary),
          ),
          const SizedBox(height: JotlookSpacing.s8),
        ],
        TextField(
          controller: controller,
          autofocus: autofocus,
          maxLength: maxLength,
          maxLines: maxLines,
          onChanged: onChanged,
          style: JotlookTypography.body(tokens.textPrimary),
          decoration: InputDecoration(
            counterText: '',
            isDense: true,
            filled: true,
            fillColor: tokens.surfaceSecondary,
            hintText: hintText,
            hintStyle: JotlookTypography.body(tokens.textMuted),
            errorText: errorText,
            errorStyle: JotlookTypography.caption(tokens.error),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: JotlookSpacing.s12,
              vertical: JotlookSpacing.s12,
            ),
            prefixIcon: prefixIcon == null
                ? null
                : Icon(
                    prefixIcon,
                    size: JotlookIconSizes.sm,
                    color: tokens.textMuted,
                  ),
            suffixIcon: (onClear != null && hasText)
                ? Semantics(
                    button: true,
                    label: 'Clear',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onClear!();
                      },
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Icon(
                          LucideIcons.x,
                          size: JotlookIconSizes.sm,
                          color: tokens.textMuted,
                        ),
                      ),
                    ),
                  )
                : null,
            border: OutlineInputBorder(
              borderRadius: JotlookRadius.brLg,
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: JotlookRadius.brLg,
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: JotlookRadius.brLg,
              borderSide: BorderSide(
                color: tokens.brandAccent.withValues(alpha: 0.65),
                width: 1.1,
              ),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: JotlookRadius.brLg,
              borderSide: BorderSide(color: tokens.error, width: 1.1),
            ),
          ),
        ),
      ],
    );
  }
}

enum JotlookBadgeTone { neutral, brand, success, warning, error, info }

/// Semantic badge pairing icon + crisp text (never relies on color alone).
class JotlookBadge extends StatelessWidget {
  const JotlookBadge({
    super.key,
    required this.label,
    this.icon,
    this.tone = JotlookBadgeTone.neutral,
  });

  final String label;
  final IconData? icon;
  final JotlookBadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final (Color fg, Color bg) = switch (tone) {
      JotlookBadgeTone.neutral => (
          tokens.textSecondary,
          tokens.surfaceSecondary,
        ),
      JotlookBadgeTone.brand => (
          tokens.brandAccent,
          tokens.selectedSurface,
        ),
      JotlookBadgeTone.success => (
          tokens.success,
          tokens.success.withValues(alpha: tokens.isDark ? 0.15 : 0.11),
        ),
      JotlookBadgeTone.warning => (
          tokens.warning,
          tokens.warning.withValues(alpha: tokens.isDark ? 0.15 : 0.11),
        ),
      JotlookBadgeTone.error => (
          tokens.error,
          tokens.error.withValues(alpha: tokens.isDark ? 0.15 : 0.11),
        ),
      JotlookBadgeTone.info => (
          tokens.info,
          tokens.selectedSurface,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: JotlookSpacing.s8,
        vertical: JotlookSpacing.s4,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: JotlookRadius.brSm,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: JotlookTypography.numeric(
                fg,
                size: 11.5,
                weight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Clean architectural empty/error/offline state component.
class JotlookEmptyState extends StatelessWidget {
  const JotlookEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: JotlookSpacing.s24,
          vertical: JotlookSpacing.s24,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 34,
                color: tokens.brandAccent.withValues(alpha: 0.78),
              ),
              const SizedBox(height: JotlookSpacing.s16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: JotlookTypography.title(tokens.textPrimary),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: JotlookSpacing.s8),
                Text(
                  subtitle!,
                  textAlign: TextAlign.center,
                  style: JotlookTypography.body(tokens.textSecondary),
                ),
              ],
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: JotlookSpacing.s24),
                JotlookButton(
                  label: actionLabel!,
                  icon: actionIcon,
                  onPressed: onAction,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Centers content cleanly on tablets, foldables, and wide screens without
/// stretching single-column mobile feeds across 1000dp viewports.
class JotlookResponsiveBody extends StatelessWidget {
  const JotlookResponsiveBody({
    super.key,
    required this.child,
    this.wide = false,
  });

  final Widget child;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final layout = JotlookLayoutInfo.of(context);
    final maxW = wide ? layout.maxWorkspaceWidth : layout.maxReadingWidth;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW),
        child: child,
      ),
    );
  }
}
