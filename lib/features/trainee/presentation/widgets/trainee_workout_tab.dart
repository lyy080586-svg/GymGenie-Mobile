import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/workout_plan_display_models.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/workout/workout_day_selector.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/workout/workout_day_summary.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/workout/workout_exercise_tile.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/workout/workout_plan_card.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Redesigned Trainee Workout display tab showing selectable workout plan cards
/// with thumbnail previews, a horizontal day selector (defaulting to today's
/// workout when present), a selected-day summary card, and visual exercise
/// cards with cached images / video thumbnails.
///
/// Display only: tapping an exercise or pressing "Start workout" invokes the
/// exact unchanged [onOpenExercise] and [onOpenWorkout] callbacks.
class TraineeWorkoutTab extends StatefulWidget {
  const TraineeWorkoutTab({
    required this.plans,
    required this.onRefresh,
    required this.onOpenWorkout,
    required this.onOpenExercise,
    super.key,
    this.nowOverride,
  });

  final List<Map<String, dynamic>> plans;
  final Future<void> Function() onRefresh;
  final ValueChanged<WorkoutPlanSelection> onOpenWorkout;
  final ValueChanged<WorkoutExercisePrescription> onOpenExercise;
  final DateTime? nowOverride;

  @override
  State<TraineeWorkoutTab> createState() => _TraineeWorkoutTabState();
}

class _TraineeWorkoutTabState extends State<TraineeWorkoutTab> {
  int? _selectedPlanIndex;
  final Map<String, int> _selectedDayByPlanKey = <String, int>{};

  String _planKey(WorkoutPlanDisplaySummary plan, int index) =>
      plan.id.isNotEmpty ? plan.id : 'plan-$index';

  int _resolvePlanIndex(List<WorkoutPlanDisplaySummary> plans) {
    if (plans.isEmpty) return 0;
    final current = _selectedPlanIndex;
    if (current != null && current >= 0 && current < plans.length) {
      return current;
    }
    return WorkoutPlanDisplayHelper.defaultPlanIndex(plans);
  }

  int _resolveDayIndex(WorkoutPlanDisplaySummary plan, int planIndex) {
    if (!plan.hasDays) return 0;
    final stored = _selectedDayByPlanKey[_planKey(plan, planIndex)];
    if (stored != null && stored >= 0 && stored < plan.days.length) {
      return stored;
    }
    return plan.defaultSelectedDayIndex.clamp(0, plan.days.length - 1);
  }

  void _selectPlan(int index) {
    if (_selectedPlanIndex == index) return;
    setState(() => _selectedPlanIndex = index);
  }

  void _selectDay(WorkoutPlanDisplaySummary plan, int planIndex, int dayIndex) {
    final key = _planKey(plan, planIndex);
    if (_selectedDayByPlanKey[key] == dayIndex) return;
    setState(() => _selectedDayByPlanKey[key] = dayIndex);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final bottomPadding =
        tokens.spacing3xl + MediaQuery.paddingOf(context).bottom;

    if (widget.plans.isEmpty) {
      return RefreshIndicator(
        onRefresh: widget.onRefresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsetsDirectional.all(tokens.spacingMd),
          child: GgConstrainedContent(
            maxWidth: 460,
            child: GgEmptyState(
              icon: Icons.fitness_center_outlined,
              title: l10n.text('Workout plan'),
              message: l10n.text('No workout plan is assigned.'),
            ),
          ),
        ),
      );
    }

    final parsedPlans = widget.plans
        .map(
          (row) => WorkoutPlanDisplaySummary.fromRow(
            row,
            now: widget.nowOverride,
          ),
        )
        .toList(growable: false);

    final activePlanIndex = _resolvePlanIndex(parsedPlans);
    final activePlan = parsedPlans[activePlanIndex];
    final selectedDayIndex = _resolveDayIndex(activePlan, activePlanIndex);
    final selectedDay =
        activePlan.hasDays ? activePlan.days[selectedDayIndex] : null;
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final useTwoColumnPlans = parsedPlans.length > 1 && viewportWidth >= 720;
    final useTwoColumnExercises = viewportWidth >= 840;

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          // Plan cards header / switcher
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                top: tokens.spacingSmMd,
                bottom: tokens.spacingSm,
              ),
              child: GgConstrainedContent(
                maxWidth: 960,
                child: useTwoColumnPlans
                    ? _TwoColumnPlanGrid(
                        plans: parsedPlans,
                        selectedIndex: activePlanIndex,
                        onSelect: _selectPlan,
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < parsedPlans.length; i++) ...[
                            if (i > 0) SizedBox(height: tokens.spacingSm),
                            WorkoutPlanCard(
                              plan: parsedPlans[i],
                              isSelected: i == activePlanIndex,
                              onSelect: () => _selectPlan(i),
                            ),
                          ],
                        ],
                      ),
              ),
            ),
          ),

          if (!activePlan.hasDays)
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsetsDirectional.only(bottom: bottomPadding),
                child: GgConstrainedContent(
                  maxWidth: 460,
                  child: GgEmptyState(
                    icon: Icons.event_busy_outlined,
                    title: l10n.text('No workout days in this plan yet'),
                    message: l10n.text(
                      'Your trainer has not added workout days to this plan yet.',
                    ),
                  ),
                ),
              ),
            )
          else ...[
            // Horizontal day / workout selector
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsetsDirectional.only(bottom: tokens.spacingSm),
                child: GgConstrainedContent(
                  maxWidth: 960,
                  child: WorkoutDaySelector(
                    days: activePlan.days,
                    selectedIndex: selectedDayIndex,
                    onSelectDay: (dayIdx) =>
                        _selectDay(activePlan, activePlanIndex, dayIdx),
                  ),
                ),
              ),
            ),

            // Selected day summary + Start workout CTA
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsetsDirectional.only(bottom: tokens.spacingSmMd),
                child: GgConstrainedContent(
                  maxWidth: 960,
                  child: AnimatedSwitcher(
                    duration: tokens.animationFast,
                    switchInCurve: Curves.easeOut,
                    switchOutCurve: Curves.easeIn,
                    child: WorkoutDaySummary(
                      key: ValueKey(
                        '${_planKey(activePlan, activePlanIndex)}-${selectedDay!.dayId}',
                      ),
                      day: selectedDay,
                      onOpenWorkout: widget.onOpenWorkout,
                    ),
                  ),
                ),
              ),
            ),

            // Exercises list (or friendly empty day state)
            if (!selectedDay.hasExercises)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(bottom: bottomPadding),
                  child: GgConstrainedContent(
                    maxWidth: 460,
                    child: GgEmptyState(
                      icon: Icons.fitness_center_outlined,
                      title: l10n.text('No exercises planned for this day'),
                      message: l10n.text(
                        'Select another day above to view scheduled exercises.',
                      ),
                    ),
                  ),
                ),
              )
            else if (useTwoColumnExercises)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsetsDirectional.only(bottom: bottomPadding),
                  child: GgConstrainedContent(
                    maxWidth: 960,
                    child: _TwoColumnExerciseGrid(
                      items: selectedDay.items,
                      onOpenExercise: widget.onOpenExercise,
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: EdgeInsetsDirectional.only(bottom: bottomPadding),
                sliver: SliverList.builder(
                  itemCount: selectedDay.items.length,
                  itemBuilder: (context, index) {
                    final item = selectedDay.items[index];
                    return Padding(
                      padding: EdgeInsetsDirectional.only(
                        bottom: index < selectedDay.items.length - 1
                            ? tokens.spacingSm
                            : 0,
                      ),
                      child: GgConstrainedContent(
                        maxWidth: 960,
                        child: WorkoutExerciseTile(
                          item: item,
                          onTap: () => widget.onOpenExercise(item.prescription),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _TwoColumnPlanGrid extends StatelessWidget {
  const _TwoColumnPlanGrid({
    required this.plans,
    required this.selectedIndex,
    required this.onSelect,
  });

  final List<WorkoutPlanDisplaySummary> plans;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final rows = <Widget>[];
    for (var i = 0; i < plans.length; i += 2) {
      final hasRight = i + 1 < plans.length;
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: WorkoutPlanCard(
                plan: plans[i],
                isSelected: i == selectedIndex,
                onSelect: () => onSelect(i),
              ),
            ),
            SizedBox(width: tokens.spacingSmMd),
            Expanded(
              child: hasRight
                  ? WorkoutPlanCard(
                      plan: plans[i + 1],
                      isSelected: i + 1 == selectedIndex,
                      onSelect: () => onSelect(i + 1),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
      if (i + 2 < plans.length) {
        rows.add(SizedBox(height: tokens.spacingSmMd));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}

class _TwoColumnExerciseGrid extends StatelessWidget {
  const _TwoColumnExerciseGrid({
    required this.items,
    required this.onOpenExercise,
  });

  final List<WorkoutExerciseDisplayItem> items;
  final ValueChanged<WorkoutExercisePrescription> onOpenExercise;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      final hasRight = i + 1 < items.length;
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: WorkoutExerciseTile(
                item: items[i],
                onTap: () => onOpenExercise(items[i].prescription),
              ),
            ),
            SizedBox(width: tokens.spacingSmMd),
            Expanded(
              child: hasRight
                  ? WorkoutExerciseTile(
                      item: items[i + 1],
                      onTap: () => onOpenExercise(items[i + 1].prescription),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
      if (i + 2 < items.length) {
        rows.add(SizedBox(height: tokens.spacingSm));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rows,
    );
  }
}
