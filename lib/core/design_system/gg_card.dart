import 'package:flutter/material.dart';

import 'package:gym_genie/core/theme/app_theme.dart';

enum GgCardVariant {
  standard,
  muted,
  highlighted,
}

/// Clean, low-overhead surface container built on GymGenie color and radius tokens.
class GgCard extends StatelessWidget {
  const GgCard({
    required this.child,
    super.key,
    this.variant = GgCardVariant.standard,
    this.padding,
    this.onTap,
    this.borderRadius,
  });

  final Widget child;
  final GgCardVariant variant;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final radius = borderRadius ?? BorderRadius.circular(tokens.radiusLg);

    final (Color fill, Color border) = switch (variant) {
      GgCardVariant.standard => (tokens.surface, tokens.outline),
      GgCardVariant.muted => (tokens.surfaceVariant, tokens.outline),
      GgCardVariant.highlighted => (
          tokens.primaryContainer,
          tokens.primary.withValues(alpha: 0.28),
        ),
    };

    final inner = Padding(
      padding: padding ?? EdgeInsetsDirectional.all(tokens.spacingMd),
      child: child,
    );

    return Material(
      color: fill,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? inner
          : InkWell(
              onTap: onTap,
              borderRadius: radius,
              child: inner,
            ),
    );
  }
}
