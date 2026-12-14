import 'package:flutter/material.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_widgets.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Trainee Home tab displaying today's workout without extra taps, exercise
/// thumbnails linking to exercise details, daily nutrition targets, and
/// assigned plan counts.
class TraineeHomeTab extends StatelessWidget {
  const TraineeHomeTab({
    required this.workouts,
    required this.nutrition,
    required this.onRefresh,
    required this.onOpenWorkout,
    required this.onOpenExercise,
    super.key,
    this.nowOverride,
  });

  final List<Map<String, dynamic>> workouts;
  final List<Map<String, dynamic>> nutrition;
  final Future<void> Function() onRefresh;
  final ValueChanged<WorkoutPlanSelection> onOpenWorkout;
  final ValueChanged<WorkoutExercisePrescription> onOpenExercise;
  final DateTime? nowOverride;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final l10n = context.l10n;
    final now = nowOverride ?? DateTime.now();
    final today = now.weekday % 7;

    final todayWorkout = workouts
        .where((p) => _isPlanCurrent(p, now))
        .expand((p) => _records(p['workout_days']).map((d) => (p, d)))
        .where((pair) => (pair.$2['day_of_week'] as num?)?.toInt() == today)
        .toList();

    final todaysSelection = todayWorkout.isEmpty
        ? null
        : WorkoutPlanSelection.fromRows(
            todayWorkout.first.$1,
            todayWorkout.first.$2,
          );
    final todayExercises =
        todaysSelection?.exercises ?? const <WorkoutExercisePrescription>[];
    final primaryNutrition = nutrition.isEmpty ? null : nutrition.first;
    final todayWorkoutName = todayWorkout.isEmpty
        ? l10n.text('No workout is scheduled for today.')
        : (todayWorkout.first.$2['name'] as String?)?.isNotEmpty == true
            ? todayWorkout.first.$2['name'] as String
            : todayWorkout.first.$1['name'] as String? ??
                l10n.text('Workout plan');

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsetsDirectional.fromSTEB(
          0,
          tokens.spacingMd,
          0,
          tokens.spacing3xl + MediaQuery.paddingOf(context).bottom,
        ),
        child: GgConstrainedContent(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TodayWorkoutHeroCard(
                todayWorkoutName: todayWorkoutName,
                todaysSelection: todaysSelection,
                todayExercises: todayExercises,
                onOpenWorkout: onOpenWorkout,
                onOpenExercise: onOpenExercise,
              ),
              SizedBox(height: tokens.spacingMd),
              _DailyNutritionCard(primaryNutrition: primaryNutrition),
              SizedBox(height: tokens.spacingMd),
              GgCard(
                child: GgListRow(
                  leading: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: tokens.primaryContainer,
                      borderRadius: BorderRadius.circular(tokens.radiusSm),
                    ),
                    child: Icon(
                      Icons.assignment_outlined,
                      size: 20,
                      color: tokens.onPrimaryContainer,
                    ),
                  ),
                  title: l10n.text('Assigned plans'),
                  subtitle: l10n.traineePlanCounts(
                    workouts: workouts.length,
                    nutrition: nutrition.length,
                  ),
                ),
              ),
              SizedBox(height: tokens.spacingMd),
            ],
          ),
        ),
      ),
    );
  }

  static bool _isPlanCurrent(Map<String, dynamic> plan, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final start = DateTime.tryParse('${plan['start_date'] ?? ''}');
    final end = DateTime.tryParse('${plan['end_date'] ?? ''}');
    if (plan['start_date'] != null && start == null) return false;
    if (plan['end_date'] != null && end == null) return false;
    if (start != null &&
            today.isBefore(DateTime(start.year, start.month, start.day)) ||
        end != null && today.isAfter(DateTime(end.year, end.month, end.day))) {
      return false;
    }
    return true;
  }

  static List<Map<String, dynamic>> _records(Object? value) =>
      List<Map<String, dynamic>>.from(value as List? ?? const []);
}

class _TodayWorkoutHeroCard extends StatelessWidget {
  const _TodayWorkoutHeroCard({
    required this.todayWorkoutName,
    required this.todaysSelection,
    required this.todayExercises,
    required this.onOpenWorkout,
    required this.onOpenExercise,
  });

  final String todayWorkoutName;
  final WorkoutPlanSelection? todaysSelection;
  final List<WorkoutExercisePrescription> todayExercises;
  final ValueChanged<WorkoutPlanSelection> onOpenWorkout;
  final ValueChanged<WorkoutExercisePrescription> onOpenExercise;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    return GgCard(
      variant: GgCardVariant.highlighted,
      padding: EdgeInsetsDirectional.all(tokens.spacingLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GgStatusChip(
            label: l10n.text('Today’s workout'),
            tone: todaysSelection != null
                ? GgStatusTone.energy
                : GgStatusTone.neutral,
            icon: Icons.fitness_center_rounded,
          ),
          SizedBox(height: tokens.spacingSmMd),
          Text(
            l10n.text('Your training'),
            style: textTheme.labelMedium?.copyWith(
              color: tokens.onSurfaceMuted,
            ),
          ),
          SizedBox(height: tokens.spacingXs),
          Text(
            todayWorkoutName,
            style: textTheme.headlineSmall?.copyWith(
              color: tokens.onSurface,
            ),
          ),
          if (todayExercises.isNotEmpty) ...[
            SizedBox(height: tokens.spacingSmMd),
            Text(
              l10n.text("Today's exercises"),
              style: textTheme.labelMedium?.copyWith(
                color: tokens.onSurfaceMuted,
              ),
            ),
            SizedBox(height: tokens.spacingXs),
            for (var i = 0; i < todayExercises.length && i < 3; i++)
              GgListRow(
                padding: EdgeInsetsDirectional.symmetric(
                  vertical: tokens.spacingXs,
                ),
                leading: ExerciseThumbnail(
                  imageUrl: todayExercises[i].imageUrl,
                  size: 44,
                  semanticLabel: todayExercises[i].name,
                ),
                title: todayExercises[i].name.isEmpty
                    ? l10n.text('Exercise unavailable')
                    : todayExercises[i].name,
                trailing: GgStatusChip(
                  label:
                      '${todayExercises[i].sets} × ${todayExercises[i].repetitions}',
                  tone: GgStatusTone.info,
                ),
                onTap: () => onOpenExercise(todayExercises[i]),
                showDivider: i < todayExercises.length - 1 && i < 2,
              ),
          ],
          if (todaysSelection != null) ...[
            SizedBox(height: tokens.spacingMd),
            GgButton(
              label: l10n.text('Start workout'),
              icon: Icons.play_arrow_rounded,
              expand: true,
              onPressed: () => onOpenWorkout(todaysSelection!),
            ),
          ],
        ],
      ),
    );
  }
}

class _DailyNutritionCard extends StatelessWidget {
  const _DailyNutritionCard({required this.primaryNutrition});

  final Map<String, dynamic>? primaryNutrition;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;

    return GgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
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
              SizedBox(width: tokens.spacingSmMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.text('Nutrition plan'),
                      style: textTheme.labelMedium?.copyWith(
                        color: tokens.onSurfaceMuted,
                      ),
                    ),
                    Text(
                      primaryNutrition == null
                          ? l10n.text('No nutrition plan is assigned.')
                          : primaryNutrition!['name'] as String? ??
                              l10n.text('Nutrition plan'),
                      style: textTheme.titleMedium,
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (primaryNutrition != null) ...[
            SizedBox(height: tokens.spacingSmMd),
            Wrap(
              spacing: tokens.spacingSm,
              runSpacing: tokens.spacingXs,
              children: [
                GgStatusChip(
                  label:
                      '${primaryNutrition!['daily_calorie_target'] ?? '—'} ${l10n.text('kcal')}',
                  tone: GgStatusTone.energy,
                ),
                GgStatusChip(
                  label:
                      '${l10n.text('Protein')}: ${primaryNutrition!['daily_protein_target'] ?? '—'} ${l10n.text('g')}',
                  tone: GgStatusTone.success,
                ),
                GgStatusChip(
                  label:
                      '${l10n.text('Carbohydrates')}: ${primaryNutrition!['daily_carbs_target'] ?? '—'} ${l10n.text('g')}',
                  tone: GgStatusTone.info,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
