import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/nutrition_plan_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/nutrition/food_item_tile.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/nutrition/macro_chip.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Meal card displaying a contextual meal icon, localized meal title, macro
/// summary chips, and smoothly animated expandable food list.
class MealCard extends StatelessWidget {
  const MealCard({
    required this.meal,
    required this.isExpanded,
    required this.onToggleExpanded,
    super.key,
  });

  final NutritionMeal meal;
  final bool isExpanded;
  final VoidCallback onToggleExpanded;

  IconData _mealIcon(NutritionMealKind kind) => switch (kind) {
        NutritionMealKind.breakfast => Icons.wb_sunny_outlined,
        NutritionMealKind.lunch => Icons.lunch_dining_rounded,
        NutritionMealKind.dinner => Icons.dinner_dining_rounded,
        NutritionMealKind.preWorkout => Icons.bolt_rounded,
        NutritionMealKind.postWorkout => Icons.fitness_center_rounded,
        NutritionMealKind.snack => Icons.local_cafe_outlined,
        NutritionMealKind.custom => Icons.restaurant_menu_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final mealTitle = meal.localizedName(l10n);
    final totals = meal.totals;
    final hasAnyCalculatedMacros = meal.items.any((i) => i.isComplete);

    return GgCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header tap target (>= 48 dp)
          Semantics(
            button: true,
            expanded: isExpanded,
            label: mealTitle,
            child: InkWell(
              key: ValueKey('nutrition-meal-header-${meal.id}'),
              onTap: onToggleExpanded,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(tokens.radiusLg),
                bottom: isExpanded
                    ? Radius.zero
                    : Radius.circular(tokens.radiusLg),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    tokens.spacingMd,
                    tokens.spacingSmMd,
                    tokens.spacingSmMd,
                    tokens.spacingSmMd,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: tokens.primaryContainer,
                              borderRadius:
                                  BorderRadius.circular(tokens.radiusSm),
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              _mealIcon(meal.kind),
                              size: 20,
                              color: tokens.onPrimaryContainer,
                            ),
                          ),
                          SizedBox(width: tokens.spacingSmMd),
                          Expanded(
                            child: Text(
                              mealTitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleMedium?.copyWith(
                                color: tokens.onSurface,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          SizedBox(width: tokens.spacingXs),
                          AnimatedRotation(
                            turns: isExpanded ? 0.5 : 0.0,
                            duration: tokens.animationFast,
                            child: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: tokens.onSurfaceMuted,
                            ),
                          ),
                        ],
                      ),
                      if (hasAnyCalculatedMacros) ...[
                        SizedBox(height: tokens.spacingSm),
                        Wrap(
                          spacing: tokens.spacingXs,
                          runSpacing: tokens.spacingXs,
                          children: [
                            MacroChip(
                              kind: MacroChipKind.calories,
                              compact: true,
                              icon: Icons.local_fire_department_rounded,
                              label:
                                  '${NutritionPlanCalculator.formatMacro(totals.calories)} ${l10n.text('kcal')}',
                            ),
                            MacroChip(
                              kind: MacroChipKind.protein,
                              compact: true,
                              label:
                                  '${l10n.text('Protein')}: ${NutritionPlanCalculator.formatMacro(totals.protein)}${l10n.text('g')}',
                            ),
                            MacroChip(
                              kind: MacroChipKind.carbs,
                              compact: true,
                              label:
                                  '${l10n.text('Carbs')}: ${NutritionPlanCalculator.formatMacro(totals.carbs)}${l10n.text('g')}',
                            ),
                            if (totals.hasFat)
                              MacroChip(
                                kind: MacroChipKind.fat,
                                compact: true,
                                label:
                                    '${l10n.text('Fat')}: ${NutritionPlanCalculator.formatMacro(totals.fat!)}${l10n.text('g')}',
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Smooth expand/collapse body
          AnimatedCrossFade(
            duration: tokens.animationFast,
            firstCurve: Curves.easeOut,
            secondCurve: Curves.easeIn,
            sizeCurve: Curves.easeInOut,
            crossFadeState: isExpanded
                ? CrossFadeState.showFirst
                : CrossFadeState.showSecond,
            firstChild: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Divider(height: 1, color: tokens.outline),
                if (meal.isEmpty)
                  Padding(
                    padding: EdgeInsetsDirectional.all(tokens.spacingMd),
                    child: Text(
                      l10n.text('No foods added to this meal yet'),
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.onSurfaceMuted,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(
                      tokens.spacingSmMd,
                      tokens.spacingXs,
                      tokens.spacingSmMd,
                      tokens.spacingSm,
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < meal.items.length; i++)
                          FoodItemTile(
                            item: meal.items[i],
                            showDivider: i < meal.items.length - 1,
                          ),
                      ],
                    ),
                  ),
              ],
            ),
            secondChild: const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
