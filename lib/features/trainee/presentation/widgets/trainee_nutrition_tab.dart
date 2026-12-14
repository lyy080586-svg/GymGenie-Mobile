import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/data/trainee_plan_service.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Trainee Nutrition tab listing assigned nutrition plans, daily targets,
/// meals, and food quantities.
class TraineeNutritionTab extends StatelessWidget {
  const TraineeNutritionTab({
    required this.plans,
    required this.onRefresh,
    super.key,
  });

  final List<Map<String, dynamic>> plans;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;

    if (plans.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsetsDirectional.all(tokens.spacingMd),
          child: GgConstrainedContent(
            maxWidth: 460,
            child: GgEmptyState(
              icon: Icons.restaurant_outlined,
              title: l10n.text('Nutrition plan'),
              message: l10n.text('No nutrition plan is assigned.'),
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsetsDirectional.fromSTEB(
          0,
          tokens.spacingMd,
          0,
          tokens.spacing3xl + MediaQuery.paddingOf(context).bottom,
        ),
        itemCount: plans.length,
        separatorBuilder: (_, __) => SizedBox(height: tokens.spacingSmMd),
        itemBuilder: (context, index) => GgConstrainedContent(
          child: _NutritionPlanCard(plan: plans[index]),
        ),
      ),
    );
  }
}

class _NutritionPlanCard extends StatelessWidget {
  const _NutritionPlanCard({required this.plan});

  final Map<String, dynamic> plan;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final meals = List<Map<String, dynamic>>.from(
      plan['diet_plan_meals'] as List? ?? const [],
    );

    return GgCard(
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsetsDirectional.symmetric(
            horizontal: tokens.spacingMd,
            vertical: tokens.spacingXs,
          ),
          childrenPadding: EdgeInsetsDirectional.only(
            bottom: tokens.spacingSm,
          ),
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: tokens.successContainer,
              borderRadius: BorderRadius.circular(tokens.radiusSm),
            ),
            child: Icon(
              Icons.restaurant_outlined,
              size: 20,
              color: tokens.onSuccessContainer,
            ),
          ),
          title: Text(
            plan['name'] as String? ?? l10n.text('Nutrition plan'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textTheme.titleMedium?.copyWith(color: tokens.onSurface),
          ),
          subtitle: Padding(
            padding: EdgeInsetsDirectional.only(top: tokens.spacingXs),
            child: Wrap(
              spacing: tokens.spacingXs,
              runSpacing: tokens.spacingXs,
              children: [
                GgStatusChip(
                  label:
                      '${plan['daily_calorie_target'] ?? '—'} ${l10n.text('kcal')}',
                  tone: GgStatusTone.energy,
                ),
                GgStatusChip(
                  label:
                      '${l10n.text('Protein')}: ${plan['daily_protein_target'] ?? '—'} ${l10n.text('g')}',
                  tone: GgStatusTone.success,
                ),
                GgStatusChip(
                  label:
                      '${l10n.text('Carbohydrates')}: ${plan['daily_carbs_target'] ?? '—'} ${l10n.text('g')}',
                  tone: GgStatusTone.info,
                ),
              ],
            ),
          ),
          children: [
            for (final meal in meals) _NutritionMealCard(meal: meal),
          ],
        ),
      ),
    );
  }
}

class _NutritionMealCard extends StatelessWidget {
  const _NutritionMealCard({required this.meal});

  final Map<String, dynamic> meal;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final items = List<Map<String, dynamic>>.from(
      meal['diet_meal_items'] as List? ?? const [],
    );

    final totals = <String, num>{'calories': 0, 'protein': 0, 'carbs': 0};
    var complete = items.isNotEmpty;
    for (final item in items) {
      final food = item['food'];
      final macros = food is Map
          ? TraineePlanService.macros(
              Map<String, dynamic>.from(food),
              item['quantity_grams'] as num?,
            )
          : null;
      if (macros == null) {
        complete = false;
        continue;
      }
      for (final key in totals.keys) {
        totals[key] = totals[key]! + macros[key]!;
      }
    }

    return Padding(
      padding: EdgeInsetsDirectional.symmetric(
        horizontal: tokens.spacingSmMd,
        vertical: tokens.spacingXs,
      ),
      child: GgCard(
        variant: GgCardVariant.muted,
        padding: EdgeInsets.zero,
        child: ExpansionTile(
          tilePadding: EdgeInsetsDirectional.symmetric(
            horizontal: tokens.spacingMd,
            vertical: tokens.spacingXs,
          ),
          childrenPadding: EdgeInsetsDirectional.fromSTEB(
            tokens.spacingMd,
            0,
            tokens.spacingMd,
            tokens.spacingSm,
          ),
          title: Text(
            meal['name'] as String? ?? l10n.text('Meal'),
            style: textTheme.titleSmall?.copyWith(color: tokens.onSurface),
          ),
          subtitle: Padding(
            padding: EdgeInsetsDirectional.only(top: tokens.spacingXs),
            child: complete
                ? Text(
                    '${totals['calories']!.round()} ${l10n.text('kcal')} · '
                    '${l10n.text('Protein')}: ${totals['protein']!.round()} ${l10n.text('g')} · '
                    '${l10n.text('Carbohydrates')}: ${totals['carbs']!.round()} ${l10n.text('g')}',
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.onSurfaceMuted,
                    ),
                  )
                : Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: GgStatusChip(
                      label: l10n.text('Nutrition totals incomplete'),
                      tone: GgStatusTone.warning,
                    ),
                  ),
          ),
          children: [
            for (var i = 0; i < items.length; i++)
              GgListRow(
                padding: EdgeInsetsDirectional.symmetric(
                  vertical: tokens.spacingXs,
                ),
                title: items[i]['food']?['name'] as String? ??
                    l10n.text('Food unavailable'),
                trailing: GgStatusChip(
                  label:
                      '${items[i]['quantity_grams'] ?? '—'} ${l10n.text('g')}',
                  tone: GgStatusTone.neutral,
                ),
                showDivider: i < items.length - 1,
              ),
          ],
        ),
      ),
    );
  }
}
