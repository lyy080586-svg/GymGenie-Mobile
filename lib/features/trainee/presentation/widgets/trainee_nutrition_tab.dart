import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/nutrition_plan_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/nutrition/day_selector.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/nutrition/day_summary_card.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/nutrition/meal_card.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Redesigned Trainee Nutrition tab with a plan header & calorie/macro ring
/// summary, horizontal 7-day selector, swipeable day navigation, expanded-by-default
/// localized meal cards, and cached food thumbnails with detail bottom sheets.
class TraineeNutritionTab extends StatefulWidget {
  const TraineeNutritionTab({
    required this.plans,
    required this.onRefresh,
    super.key,
    this.nowOverride,
  });

  final List<Map<String, dynamic>> plans;
  final Future<void> Function() onRefresh;
  final DateTime? nowOverride;

  @override
  State<TraineeNutritionTab> createState() => _TraineeNutritionTabState();
}

class _TraineeNutritionTabState extends State<TraineeNutritionTab> {
  int _selectedPlanIndex = 0;
  late int _selectedDay;
  final Map<String, bool> _mealExpanded = <String, bool>{};

  int get _todayWeekday => (widget.nowOverride ?? DateTime.now()).weekday % 7;

  @override
  void initState() {
    super.initState();
    _selectedDay = _todayWeekday;
  }

  @override
  void didUpdateWidget(covariant TraineeNutritionTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedPlanIndex >= widget.plans.length) {
      _selectedPlanIndex = 0;
    }
  }

  bool _isMealExpanded(String mealId) => _mealExpanded[mealId] ?? true;

  void _toggleMeal(String mealId) {
    setState(() {
      _mealExpanded[mealId] = !_isMealExpanded(mealId);
    });
  }

  void _stepDay(int delta) {
    setState(() {
      _selectedDay = (_selectedDay + delta + 7) % 7;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    if (widget.plans.isEmpty) {
      return RefreshIndicator(
        onRefresh: widget.onRefresh,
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

    final parsedPlans = widget.plans
        .map(NutritionPlanSummary.fromRow)
        .toList(growable: false);
    final activeIndex = _selectedPlanIndex.clamp(0, parsedPlans.length - 1);
    final activePlan = parsedPlans[activeIndex];
    final daySummary = activePlan.daySummary(_selectedDay);
    final bottomPadding =
        tokens.spacing3xl + MediaQuery.paddingOf(context).bottom;

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity.abs() < 260) return;
          // Respect RTL swipe direction naturally
          final swipedForward = isRtl ? velocity > 0 : velocity < 0;
          _stepDay(swipedForward ? 1 : -1);
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Optional plan switcher when a trainee has >1 active plan
            if (parsedPlans.length > 1)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(top: tokens.spacingMd),
                  child: SizedBox(
                    height: 44,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsetsDirectional.symmetric(
                        horizontal: tokens.spacingMd,
                      ),
                      itemCount: parsedPlans.length,
                      separatorBuilder: (_, __) =>
                          SizedBox(width: tokens.spacingSm),
                      itemBuilder: (context, idx) {
                        final isSelected = idx == activeIndex;
                        final label = parsedPlans[idx].name.isNotEmpty
                            ? parsedPlans[idx].name
                            : l10n.text('Nutrition plan');
                        return ChoiceChip(
                          label: Text(label),
                          selected: isSelected,
                          onSelected: (_) =>
                              setState(() => _selectedPlanIndex = idx),
                        );
                      },
                    ),
                  ),
                ),
              ),

            // Horizontal 7-day selector
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsetsDirectional.only(
                  top: tokens.spacingMd,
                  bottom: tokens.spacingSmMd,
                ),
                child: DaySelector(
                  selectedDay: _selectedDay,
                  todayDay: _todayWeekday,
                  mealCountForDay: activePlan.mealCountForDay,
                  onSelectDay: (day) => setState(() => _selectedDay = day),
                ),
              ),
            ),

            // Plan header + day summary card
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsetsDirectional.only(bottom: tokens.spacingMd),
                child: GgConstrainedContent(
                  child: DaySummaryCard(
                    plan: activePlan,
                    daySummary: daySummary,
                    isToday: _selectedDay == _todayWeekday,
                  ),
                ),
              ),
            ),

            // Meals list or friendly empty day state
            if (!daySummary.hasMeals)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(bottom: bottomPadding),
                  child: GgConstrainedContent(
                    maxWidth: 460,
                    child: GgEmptyState(
                      icon: Icons.no_meals_outlined,
                      title: l10n.text('No meals planned for this day'),
                      message: l10n.text(
                        'Select another day above to view scheduled meals.',
                      ),
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsetsDirectional.only(bottom: bottomPadding),
                sliver: SliverList.builder(
                  itemCount: daySummary.meals.length,
                  itemBuilder: (context, index) {
                    final meal = daySummary.meals[index];
                    final mealKey =
                        meal.id.isNotEmpty ? meal.id : '${activePlan.id}-$index';
                    return Padding(
                      padding: EdgeInsetsDirectional.only(
                        bottom: index < daySummary.meals.length - 1
                            ? tokens.spacingSmMd
                            : 0,
                      ),
                      child: GgConstrainedContent(
                        child: MealCard(
                          meal: meal,
                          isExpanded: _isMealExpanded(mealKey),
                          onToggleExpanded: () => _toggleMeal(mealKey),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
