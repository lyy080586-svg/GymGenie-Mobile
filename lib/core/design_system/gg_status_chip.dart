import 'package:flutter/material.dart';

import 'package:gym_genie/core/theme/app_theme.dart';

enum GgStatusTone {
  neutral,
  info,
  success,
  warning,
  danger,
  energy,
}

/// Returns `(containerBackground, foreground)` with >= 4.5:1 contrast.
(Color, Color) ggStatusColors(GymGenieTokens tokens, GgStatusTone tone) {
  return switch (tone) {
    GgStatusTone.neutral => (tokens.surfaceVariant, tokens.onSurface),
    GgStatusTone.info => (tokens.primaryContainer, tokens.onPrimaryContainer),
    GgStatusTone.success => (tokens.successContainer, tokens.onSuccessContainer),
    GgStatusTone.warning => (tokens.warningContainer, tokens.onWarningContainer),
    GgStatusTone.danger => (tokens.errorContainer, tokens.onErrorContainer),
    GgStatusTone.energy => (tokens.energyContainer, tokens.onEnergyContainer),
  };
}

/// Compact semantic status badge using GymGenie container/foreground pairs.
class GgStatusChip extends StatelessWidget {
  const GgStatusChip({
    required this.label,
    super.key,
    this.tone = GgStatusTone.neutral,
    this.icon,
    this.showDot = false,
  });

  final String label;
  final GgStatusTone tone;
  final IconData? icon;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final (Color bg, Color fg) = ggStatusColors(tokens, tone);

    return Container(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: tokens.spacingSmMd,
        vertical: tokens.spacingXs,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(tokens.radiusFull),
        border: Border.all(color: fg.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: fg),
            SizedBox(width: tokens.spacingXs),
          ] else if (showDot) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            SizedBox(width: tokens.spacingXs),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.labelMedium?.copyWith(color: fg),
            ),
          ),
        ],
      ),
    );
  }
}
