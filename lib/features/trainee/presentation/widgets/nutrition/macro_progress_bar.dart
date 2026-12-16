import 'package:flutter/material.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/nutrition_plan_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/nutrition/macro_chip.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Animated circular progress ring displaying planned daily calories against
/// the plan's daily calorie target.
class CalorieProgressRing extends StatelessWidget {
  const CalorieProgressRing({
    required this.actualCalories,
    required this.targetCalories,
    super.key,
    this.size = 112,
  });

  final double actualCalories;
  final double? targetCalories;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final palette = macroColors(context, MacroChipKind.calories);

    final ratio =
        NutritionPlanCalculator.progressRatio(actualCalories, targetCalories);
    final actualText = NutritionPlanCalculator.formatMacro(actualCalories);
    final hasTarget = targetCalories != null && targetCalories! > 0;
    final targetText = hasTarget
        ? NutritionPlanCalculator.formatMacro(targetCalories!)
        : null;

    final semanticLabel = hasTarget
        ? l10n.text(
            'Calories: {actual} of {target} kcal',
            values: {'actual': actualText, 'target': targetText!},
          )
        : '${l10n.text('Calories')}: $actualText ${l10n.text('kcal')}';

    return Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: ratio),
          duration: tokens.animationMedium,
          curve: Curves.easeOutCubic,
          builder: (context, animatedValue, _) {
            return Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: animatedValue,
                    strokeWidth: 9,
                    strokeCap: StrokeCap.round,
                    backgroundColor: tokens.surfaceVariant,
                    color: palette.accent,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          actualText,
                          style: textTheme.titleLarge?.copyWith(
                            color: tokens.onSurface,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(
                          hasTarget
                              ? '/ $targetText ${l10n.text('kcal')}'
                              : l10n.text('kcal'),
                          style: textTheme.labelSmall?.copyWith(
                            color: tokens.onSurfaceMuted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Animated horizontal progress bar for a single macro (Protein, Carbs, Fat).
class MacroProgressBar extends StatelessWidget {
  const MacroProgressBar({
    required this.kind,
    required this.label,
    required this.actualGrams,
    required this.targetGrams,
    super.key,
  });

  final MacroChipKind kind;
  final String label;
  final double actualGrams;
  final double? targetGrams;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final palette = macroColors(context, kind);

    final ratio =
        NutritionPlanCalculator.progressRatio(actualGrams, targetGrams);
    final actualText = NutritionPlanCalculator.formatMacro(actualGrams);
    final hasTarget = targetGrams != null && targetGrams! > 0;
    final targetText =
        hasTarget ? NutritionPlanCalculator.formatMacro(targetGrams!) : null;
    final unit = l10n.text('g');

    final valueDisplay = hasTarget
        ? '$actualText / $targetText $unit'
        : '$actualText $unit';

    return Semantics(
      label: '$label: $valueDisplay',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: palette.accent,
                  shape: BoxShape.circle,
                ),
              ),
              SizedBox(width: tokens.spacingXs),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.labelMedium?.copyWith(
                    color: tokens.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              SizedBox(width: tokens.spacingXs),
              Text(
                valueDisplay,
                style: textTheme.labelSmall?.copyWith(
                  color: tokens.onSurfaceMuted,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          SizedBox(height: tokens.spacingXs),
          ClipRRect(
            borderRadius: BorderRadius.circular(tokens.radiusFull),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: ratio),
              duration: tokens.animationMedium,
              curve: Curves.easeOutCubic,
              builder: (context, animatedValue, _) {
                return LinearProgressIndicator(
                  value: animatedValue,
                  minHeight: 7,
                  backgroundColor: tokens.surfaceVariant,
                  color: palette.accent,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
