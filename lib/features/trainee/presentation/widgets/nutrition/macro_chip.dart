import 'package:flutter/material.dart';

import 'package:gym_genie/core/theme/app_theme.dart';

enum MacroChipKind {
  calories,
  protein,
  carbs,
  fat,
}

/// Resolves accessible container, foreground, and accent colors for each macro
/// in both light and dark themes using existing GymGenie tokens.
({Color background, Color foreground, Color accent}) macroColors(
  BuildContext context,
  MacroChipKind kind,
) {
  final tokens = context.tokens;
  final isDark = Theme.of(context).brightness == Brightness.dark;

  return switch (kind) {
    MacroChipKind.calories => (
        background: tokens.energyContainer,
        foreground: tokens.onEnergyContainer,
        accent: tokens.energy,
      ),
    MacroChipKind.protein => (
        background: tokens.primaryContainer,
        foreground: tokens.onPrimaryContainer,
        accent: tokens.primary,
      ),
    MacroChipKind.carbs => (
        background: isDark ? const Color(0xFF341E54) : const Color(0xFFF3E8FF),
        foreground: isDark ? const Color(0xFFE9D5FF) : const Color(0xFF6B21A8),
        accent: isDark ? const Color(0xFFC084FC) : const Color(0xFF7E22CE),
      ),
    MacroChipKind.fat => (
        background: tokens.warningContainer,
        foreground: tokens.onWarningContainer,
        accent: tokens.warning,
      ),
  };
}

/// Compact color-coded nutrition chip (calories orange, protein blue, carbs
/// purple, fat yellow) with accessible contrast in light and dark mode.
class MacroChip extends StatelessWidget {
  const MacroChip({
    required this.kind,
    required this.label,
    super.key,
    this.icon,
    this.compact = false,
  });

  final MacroChipKind kind;
  final String label;
  final IconData? icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final palette = macroColors(context, kind);

    return Container(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: compact ? tokens.spacingSm : tokens.spacingSmMd,
        vertical: compact ? 3 : tokens.spacingXs,
      ),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(tokens.radiusFull),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: compact ? 12 : 14,
              color: palette.foreground,
            ),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: (compact ? textTheme.labelSmall : textTheme.labelMedium)
                  ?.copyWith(
                color: palette.foreground,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
