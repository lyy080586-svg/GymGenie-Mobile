library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/ai_module/domain/entities/meal_nutrition.dart';
import 'package:gym_genie/features/ai_module/domain/entities/workout_plan.dart';
import 'package:gym_genie/features/ai_module/presentation/providers/ai_providers.dart';
import 'package:gym_genie/features/ai_module/presentation/widgets/glass_ui_components.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class AiTrainerScreen extends ConsumerStatefulWidget {
  const AiTrainerScreen({super.key});

  @override
  ConsumerState<AiTrainerScreen> createState() => _AiTrainerScreenState();
}

class _AiTrainerScreenState extends ConsumerState<AiTrainerScreen> {
  final TextEditingController _mealController = TextEditingController();

  @override
  void dispose() {
    _mealController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: context.tokens.background,
        appBar: AppBar(
          backgroundColor: context.tokens.background,
          elevation: 0,
          title: Text(
            'AI Trainer',
            style: AiTrainerTextStyles.title,
          ),
          bottom: TabBar(
            indicatorColor: context.tokens.primary,
            labelColor: context.tokens.primary,
            unselectedLabelColor: context.tokens.onSurfaceMuted,
            tabs: [
              Tab(text: 'Smart Workout'),
              Tab(text: 'Nutrition Tracker'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            const _SmartWorkoutTab(),
            _NutritionTrackerTab(controller: _mealController),
          ],
        ),
      ),
    );
  }
}

class _SmartWorkoutTab extends ConsumerStatefulWidget {
  const _SmartWorkoutTab();

  @override
  ConsumerState<_SmartWorkoutTab> createState() => _SmartWorkoutTabState();
}

class _SmartWorkoutTabState extends ConsumerState<_SmartWorkoutTab>
    with AutomaticKeepAliveClientMixin<_SmartWorkoutTab> {
  WorkoutGoal _selectedGoal = WorkoutGoal.muscleGain;
  WorkoutLevel _selectedLevel = WorkoutLevel.beginner;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final workoutState = ref.watch(workoutGeneratorNotifierProvider);
    final isLoading = workoutState.isLoading;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          GlassCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _EnumDropdown<WorkoutGoal>(
                        label: 'Goal',
                        value: _selectedGoal,
                        values: WorkoutGoal.values,
                        labelBuilder: (goal) => goal.displayLabel,
                        onChanged: isLoading
                            ? null
                            : (goal) => setState(() => _selectedGoal = goal),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _EnumDropdown<WorkoutLevel>(
                        label: 'Level',
                        value: _selectedLevel,
                        values: WorkoutLevel.values,
                        labelBuilder: (level) => level.displayLabel,
                        onChanged: isLoading
                            ? null
                            : (level) => setState(() => _selectedLevel = level),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                NeonButton(
                  label: 'Generate Plan',
                  icon: Icons.auto_awesome_rounded,
                  isLoading: isLoading,
                  onPressed: () {
                    ref
                        .read(workoutGeneratorNotifierProvider.notifier)
                        .generateWorkout(_selectedGoal, _selectedLevel);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: workoutState.when(
              data: (plan) {
                if (plan.routine.isEmpty) {
                  return const _EmptyStateCard(
                    icon: Icons.fitness_center_rounded,
                    title: 'Generate your first plan',
                  );
                }

                return ListView.builder(
                  itemCount: plan.routine.length,
                  itemBuilder: (context, index) {
                    return _WorkoutDayCard(day: plan.routine[index]);
                  },
                );
              },
              loading: () => const _LoadingPanel(),
              error: (error, stackTrace) => _ErrorPanel(
                error: error,
                onRetry: () {
                  ref
                      .read(workoutGeneratorNotifierProvider.notifier)
                      .retryLast();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NutritionTrackerTab extends ConsumerStatefulWidget {
  const _NutritionTrackerTab({required this.controller});

  final TextEditingController controller;

  @override
  ConsumerState<_NutritionTrackerTab> createState() =>
      _NutritionTrackerTabState();
}

class _NutritionTrackerTabState extends ConsumerState<_NutritionTrackerTab>
    with AutomaticKeepAliveClientMixin<_NutritionTrackerTab> {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final mealState = ref.watch(mealAnalyzerNotifierProvider);
    final mealSummary = ref.watch(mealSummaryProvider);
    final isLoading = mealState.isLoading;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          GlassCard(
            child: Column(
              children: [
                TextField(
                  controller: widget.controller,
                  enabled: !isLoading,
                  minLines: 2,
                  maxLines: 4,
                  style: AiTrainerTextStyles.body.copyWith(
                    color: context.tokens.onSurface,
                  ),
                  decoration: InputDecoration(
                    hintText: context.l10n
                        .text('I ate 200g chicken and 1 cup of rice'),
                    hintStyle: AiTrainerTextStyles.body,
                    filled: true,
                    fillColor: context.tokens.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                        color: context.tokens.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                NeonButton(
                  label: 'Analyze Meal',
                  icon: Icons.restaurant_rounded,
                  isLoading: isLoading,
                  onPressed: _submitMeal,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: mealState.when(
              data: (result) {
                if (result.meals.isEmpty) {
                  return const _EmptyStateCard(
                    icon: Icons.monitor_heart_rounded,
                    title: 'Track your first meal',
                  );
                }

                return Column(
                  children: [
                    // Show a subtle warning banner when AI was unavailable.
                    if (result.usedFallback)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: context.tokens.error.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                color: context.tokens.error,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'AI unavailable — using local estimation',
                                  style: AiTrainerTextStyles.body.copyWith(
                                    color: context.tokens.error,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: result.meals.length + 1,
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            return _MealSummaryCard(summary: mealSummary);
                          }
                          return _MealNutritionCard(
                            meal: result.meals[index - 1],
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
              loading: () => const _LoadingPanel(),
              error: (error, stackTrace) => _ErrorPanel(
                error: error,
                onRetry: () {
                  ref.read(mealAnalyzerNotifierProvider.notifier).retryLast();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _submitMeal() async {
    final mealText = widget.controller.text;
    if (mealText.trim().isNotEmpty) {
      widget.controller.clear();
    }

    await ref.read(mealAnalyzerNotifierProvider.notifier).analyzeMeal(mealText);
  }
}

class _WorkoutDayCard extends StatelessWidget {
  const _WorkoutDayCard({required this.day});

  final WorkoutDay day;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(day.name, style: AiTrainerTextStyles.subtitle),
          const SizedBox(height: 12),
          for (final exercise in day.exercises) ...[
            _ExerciseRow(exercise: exercise),
            if (exercise != day.exercises.last) Divider(height: 20),
          ],
        ],
      ),
    );
  }
}

class _ExerciseRow extends StatelessWidget {
  const _ExerciseRow({required this.exercise});

  final WorkoutExercise exercise;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.bolt_rounded,
          color: context.tokens.primary,
          size: 18,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(exercise.name, style: AiTrainerTextStyles.subtitle),
              const SizedBox(height: 4),
              Text(
                '${exercise.sets} sets  |  ${exercise.reps.min}-${exercise.reps.max} reps  |  ${exercise.restTimeSeconds}s rest',
                style: AiTrainerTextStyles.body,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MealSummaryCard extends StatelessWidget {
  const _MealSummaryCard({required this.summary});

  final MealSummary summary;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: _SummaryMetric(
              label: 'Calories',
              value: summary.totalCalories.toStringAsFixed(0),
            ),
          ),
          Expanded(
            child: _SummaryMetric(
              label: 'Protein',
              value: '${summary.totalProtein.toStringAsFixed(1)}g',
            ),
          ),
          Expanded(
            child: _SummaryMetric(
              label: 'Carbs',
              value: '${summary.totalCarbs.toStringAsFixed(1)}g',
            ),
          ),
          Expanded(
            child: _SummaryMetric(
              label: 'Fats',
              value: '${summary.totalFats.toStringAsFixed(1)}g',
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AiTrainerTextStyles.subtitle.copyWith(
            color: context.tokens.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AiTrainerTextStyles.body,
        ),
      ],
    );
  }
}

class _MealNutritionCard extends StatelessWidget {
  const _MealNutritionCard({required this.meal});

  final MealNutrition meal;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            meal.isUnknown ? Icons.help_outline_rounded : Icons.check_rounded,
            color:
                meal.isUnknown ? context.tokens.error : context.tokens.primary,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(meal.name, style: AiTrainerTextStyles.subtitle),
                const SizedBox(height: 4),
                Text(
                  '${meal.quantity.toStringAsFixed(1)} ${meal.unit}',
                  style: AiTrainerTextStyles.body,
                ),
                const SizedBox(height: 10),
                Text(
                  '${meal.totalCalories.toStringAsFixed(0)} cal  |  P ${meal.totalProtein.toStringAsFixed(1)}g  |  C ${meal.totalCarbs.toStringAsFixed(1)}g  |  F ${meal.totalFats.toStringAsFixed(1)}g',
                  style: AiTrainerTextStyles.body,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EnumDropdown<T> extends StatelessWidget {
  const _EnumDropdown({
    required this.label,
    required this.value,
    required this.values,
    required this.labelBuilder,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<T> values;
  final String Function(T value) labelBuilder;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T>(
      value: value,
      dropdownColor: context.tokens.surface,
      iconEnabledColor: context.tokens.primary,
      style: AiTrainerTextStyles.body.copyWith(
        color: context.tokens.onSurface,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: AiTrainerTextStyles.body,
        filled: true,
        fillColor: context.tokens.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
      ),
      items: values
          .map(
            (item) => DropdownMenuItem<T>(
              value: item,
              child: Text(labelBuilder(item)),
            ),
          )
          .toList(growable: false),
      onChanged: onChanged == null
          ? null
          : (value) {
              if (value != null) {
                onChanged!(value);
              }
            },
    );
  }
}

class _EmptyStateCard extends StatelessWidget {
  const _EmptyStateCard({
    required this.icon,
    required this.title,
  });

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: GlassCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: context.tokens.primary, size: 36),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: AiTrainerTextStyles.subtitle,
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadingPanel extends StatelessWidget {
  const _LoadingPanel();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: CircularProgressIndicator(
        valueColor: AlwaysStoppedAnimation<Color>(context.tokens.primary),
      ),
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({
    required this.error,
    required this.onRetry,
  });

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: GlassCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _errorTitle(error),
              style: AiTrainerTextStyles.subtitle.copyWith(
                color: context.tokens.error,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              error.toString(),
              style: AiTrainerTextStyles.body,
            ),
            const SizedBox(height: 16),
            NeonButton(
              label: 'Retry',
              icon: Icons.refresh_rounded,
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }

  String _errorTitle(Object error) {
    final message = error.toString().toLowerCase();
    if (message.contains('timeout') ||
        message.contains('socket') ||
        message.contains('network') ||
        message.contains('429') ||
        message.contains('500')) {
      return 'Network Error';
    }

    if (message.contains('argument') ||
        message.contains('validation') ||
        message.contains('cannot be empty')) {
      return 'Validation Error';
    }

    return 'Processing Error';
  }
}

extension on WorkoutGoal {
  String get displayLabel => switch (this) {
        WorkoutGoal.muscleGain => 'Muscle Gain',
        WorkoutGoal.fatLoss => 'Fat Loss',
        WorkoutGoal.strength => 'Strength',
      };
}

extension on WorkoutLevel {
  String get displayLabel => switch (this) {
        WorkoutLevel.beginner => 'Beginner',
        WorkoutLevel.intermediate => 'Intermediate',
        WorkoutLevel.advanced => 'Advanced',
      };
}
