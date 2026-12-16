import 'package:flutter/material.dart';

import 'package:gym_genie/core/theme/app_theme.dart';

enum GgButtonVariant {
  primary,
  secondary,
  outlined,
  ghost,
  danger,
}

/// Shared GymGenie button with minimum 48dp touch target, loading guard,
/// and accessible contrast across all variants.
class GgButton extends StatelessWidget {
  const GgButton({
    required this.label,
    required this.onPressed,
    super.key,
    this.variant = GgButtonVariant.primary,
    this.icon,
    this.isLoading = false,
    this.expand = false,
    this.minHeight,
  });

  final String label;
  final VoidCallback? onPressed;
  final GgButtonVariant variant;
  final IconData? icon;
  final bool isLoading;
  final bool expand;
  final double? minHeight;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final effectiveOnPressed = isLoading ? null : onPressed;

    final (Color bg, Color fg, Color? border) = switch (variant) {
      GgButtonVariant.primary => (tokens.primary, tokens.onPrimary, null),
      GgButtonVariant.secondary => (
          tokens.primaryContainer,
          tokens.onPrimaryContainer,
          tokens.outline,
        ),
      GgButtonVariant.outlined => (
          Colors.transparent,
          tokens.onSurface,
          tokens.outlineStrong,
        ),
      GgButtonVariant.ghost => (
          Colors.transparent,
          Theme.of(context).brightness == Brightness.dark
              ? GymGeniePalette.primary400
              : tokens.primary,
          null,
        ),
      GgButtonVariant.danger => (tokens.error, tokens.onError, null),
    };

    final child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (isLoading) ...[
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(tokens.onSurfaceMuted),
            ),
          ),
          SizedBox(width: tokens.spacingSm),
        ] else if (icon != null) ...[
          Icon(icon, size: 18),
          SizedBox(width: tokens.spacingSm),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );

    final style = ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return variant == GgButtonVariant.ghost ||
                  variant == GgButtonVariant.outlined
              ? Colors.transparent
              : tokens.surfaceVariant;
        }
        return bg;
      }),
      foregroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return tokens.onSurfaceMuted;
        }
        return fg;
      }),
      overlayColor: WidgetStateProperty.all(fg.withValues(alpha: 0.1)),
      elevation: const WidgetStatePropertyAll<double>(0),
      shadowColor: const WidgetStatePropertyAll<Color>(Colors.transparent),
      minimumSize: WidgetStatePropertyAll<Size>(
        Size(
          expand ? double.infinity : tokens.tapTarget,
          minHeight ?? tokens.tapTarget,
        ),
      ),
      padding: WidgetStatePropertyAll<EdgeInsetsGeometry>(
        EdgeInsetsDirectional.symmetric(
          horizontal: tokens.spacingMd,
          vertical: tokens.spacingSmMd,
        ),
      ),
      side: border == null
          ? null
          : WidgetStateProperty.resolveWith((states) {
              return BorderSide(
                color: states.contains(WidgetState.disabled)
                    ? tokens.outline
                    : border,
              );
            }),
      shape: WidgetStatePropertyAll<OutlinedBorder>(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(tokens.radiusMd),
        ),
      ),
      textStyle: WidgetStatePropertyAll<TextStyle?>(textTheme.labelLarge),
    );

    final button = Semantics(
      button: true,
      enabled: effectiveOnPressed != null,
      child: switch (variant) {
        GgButtonVariant.outlined => OutlinedButton(
            onPressed: effectiveOnPressed,
            style: style,
            child: child,
          ),
        GgButtonVariant.ghost => TextButton(
            onPressed: effectiveOnPressed,
            style: style,
            child: child,
          ),
        _ => FilledButton(
            onPressed: effectiveOnPressed,
            style: style,
            child: child,
          ),
      },
    );

    return expand ? SizedBox(width: double.infinity, child: button) : button;
  }
}
