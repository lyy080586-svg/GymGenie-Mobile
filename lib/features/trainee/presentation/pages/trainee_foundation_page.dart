import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/data/trainee_plan_service.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/pages/workout_execution_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class TraineeFoundationPage extends ConsumerStatefulWidget {
  const TraineeFoundationPage({
    required this.section,
    super.key,
    this.nowOverride,
  });

  final int section; // 0 dashboard (Phase 2 sample), 1 workout, 2 nutrition
  final DateTime? nowOverride;

  @override
  ConsumerState<TraineeFoundationPage> createState() => _State();
}

class _State extends ConsumerState<TraineeFoundationPage> {
  late Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)> _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final service = ref.read(traineePlansReaderProvider);
    _data = Future.wait([service.workoutPlans(), service.nutritionPlans()])
        .then((rows) => (rows[0], rows[1]));
  }

  Future<void> _retry() async {
    setState(_load);
    await _data;
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)>(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const GgSkeletonList(showSpinner: true, itemCount: 3);
          }
          if (snapshot.hasError) {
            final error = snapshot.error!;
            final tokens = context.tokens;
            final l10n = context.l10n;
            return Center(
              child: SingleChildScrollView(
                padding: EdgeInsetsDirectional.all(tokens.spacingMd),
                child: isLikelyOfflineError(error)
                    ? GgOfflineState(
                        title: l10n.text('Plans could not be loaded.'),
                        actionLabel: l10n.text('Retry'),
                        onRetry: _retry,
                      )
                    : GgErrorState(
                        title: l10n.text('Plans could not be loaded.'),
                        message: l10n.text('Please try again in a moment.'),
                        actionLabel: l10n.text('Retry'),
                        onRetry: _retry,
                      ),
              ),
            );
          }
          final workouts = snapshot.data!.$1;
          final nutrition = snapshot.data!.$2;
          if (widget.section == 1) return _workouts(context, workouts);
          if (widget.section == 2) return _nutrition(context, nutrition);
          return _dashboard(context, workouts, nutrition);
        },
      );

  Widget _dashboard(
    BuildContext context,
    List<Map<String, dynamic>> workouts,
    List<Map<String, dynamic>> nutrition,
  ) {
    final tokens = context.tokens;
    final textTheme = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final now = widget.nowOverride ?? DateTime.now();
    final today = now.weekday % 7;

    final todayWorkout = workouts
        .where(_isPlanCurrent)
        .expand((p) => _records(p['workout_days']).map((d) => (p, d)))
        .where((pair) => (pair.$2['day_of_week'] as num?)?.toInt() == today)
        .toList();
    final todaysSelection = todayWorkout.isEmpty
        ? null
        : WorkoutPlanSelection.fromRows(
            todayWorkout.first.$1,
            todayWorkout.first.$2,
          );
    final todayExercises = todayWorkout.isEmpty
        ? const <Map<String, dynamic>>[]
        : _records(todayWorkout.first.$2['workout_plan_exercises']);
    final primaryNutrition = nutrition.isEmpty ? null : nutrition.first;
    final todayWorkoutName = todayWorkout.isEmpty
        ? l10n.text('No workout is scheduled for today.')
        : (todayWorkout.first.$2['name'] as String?)?.isNotEmpty == true
            ? todayWorkout.first.$2['name'] as String
            : todayWorkout.first.$1['name'] as String? ??
                l10n.text('Workout plan');

    return RefreshIndicator(
      onRefresh: _retry,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsetsDirectional.all(tokens.spacingMd),
        child: Align(
          alignment: AlignmentDirectional.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 840),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              // Today's workout hero card (visible without extra taps)
              GgCard(
                variant: GgCardVariant.highlighted,
                padding: EdgeInsetsDirectional.all(tokens.spacingLg),
                onTap: todaysSelection == null
                    ? null
                    : () => _openWorkout(context, todaysSelection),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        GgStatusChip(
                          label: l10n.text('Today’s workout'),
                          tone: todaysSelection != null
                              ? GgStatusTone.energy
                              : GgStatusTone.neutral,
                          icon: Icons.fitness_center_rounded,
                        ),
                      ],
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
                      for (var i = 0;
                          i < todayExercises.length && i < 3;
                          i++)
                        GgListRow(
                          padding: EdgeInsetsDirectional.symmetric(
                            vertical: tokens.spacingXs,
                          ),
                          leading: Icon(
                            Icons.check_circle_outline_rounded,
                            size: 18,
                            color: tokens.primary,
                          ),
                          title: todayExercises[i]['exercise']?['name']
                                  as String? ??
                              l10n.text('Exercise unavailable'),
                          trailing: GgStatusChip(
                            label:
                                '${todayExercises[i]['sets'] ?? '—'} × ${todayExercises[i]['repetitions'] ?? '—'}',
                            tone: GgStatusTone.info,
                          ),
                          showDivider:
                              i < todayExercises.length - 1 && i < 2,
                        ),
                    ],
                    if (todaysSelection != null) ...[
                      SizedBox(height: tokens.spacingMd),
                      GgButton(
                        label: l10n.text('Start workout'),
                        icon: Icons.play_arrow_rounded,
                        expand: true,
                        onPressed: () =>
                            _openWorkout(context, todaysSelection),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(height: tokens.spacingMd),

              // Nutrition card with inline daily targets
              GgCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: tokens.successContainer,
                            borderRadius:
                                BorderRadius.circular(tokens.radiusSm),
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
                                    ? l10n.text(
                                        'No nutrition plan is assigned.',
                                      )
                                    : primaryNutrition['name'] as String? ??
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
                                '${primaryNutrition['daily_calorie_target'] ?? '—'} ${l10n.text('kcal')}',
                            tone: GgStatusTone.energy,
                          ),
                          GgStatusChip(
                            label:
                                '${l10n.text('Protein')}: ${primaryNutrition['daily_protein_target'] ?? '—'} ${l10n.text('g')}',
                            tone: GgStatusTone.success,
                          ),
                          GgStatusChip(
                            label:
                                '${l10n.text('Carbohydrates')}: ${primaryNutrition['daily_carbs_target'] ?? '—'} ${l10n.text('g')}',
                            tone: GgStatusTone.info,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(height: tokens.spacingMd),

              // Assigned plans summary
              GgCard(
                child: GgListRow(
                  leading: Container(
                    width: 36,
                    height: 36,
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
              SizedBox(height: tokens.spacingLg),
            ],
            ),
          ),
        ),
      ),
    );
  }

  bool _isPlanCurrent(Map<String, dynamic> plan) {
    final now = widget.nowOverride ?? DateTime.now();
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

  Widget _workouts(BuildContext context, List<Map<String, dynamic>> plans) {
    if (plans.isEmpty) return _empty(context, 'No workout plan is assigned.');
    return ListView(
        padding: EdgeInsets.fromLTRB(
          AppTheme.spacingMd,
          AppTheme.spacingMd,
          AppTheme.spacingMd,
          AppTheme.spacing3xl + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          for (final plan in plans)
            Align(
              alignment: AlignmentDirectional.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 840),
                child: Card(
                  margin: const EdgeInsets.only(bottom: AppTheme.spacingSm),
                  child: ExpansionTile(
                    title: Text(plan['name'] as String? ??
                        context.l10n.text('Workout plan')),
                    subtitle: Text(context.l10n
                        .text((plan['duration_type'] as String?) ?? '')),
                    children: [
                  for (final day in _records(plan['workout_days']))
                    ExpansionTile(
                        title: Text(day['name'] as String? ??
                            _weekday(context, day['day_of_week'] as int?)),
                        children: [
                          for (final exercise
                              in _records(day['workout_plan_exercises']))
                            ListTile(
                                title: Text(exercise['exercise']?['name']
                                        as String? ??
                                    context.l10n.text('Exercise unavailable')),
                                subtitle:
                                    Text(_exerciseDetails(context, exercise))),
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: AppTheme.spacingMd,
                              end: AppTheme.spacingMd,
                              bottom: AppTheme.spacingSm,
                            ),
                            child: Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: OutlinedButton.icon(
                                onPressed: () => _openWorkout(
                                  context,
                                  WorkoutPlanSelection.fromRows(plan, day),
                                ),
                                icon: const Icon(Icons.play_arrow),
                                label: Text(context.l10n.text('Start workout')),
                              ),
                            ),
                          ),
                        ]),
                ])),
              ),
            ),
        ]);
  }

  Widget _nutrition(BuildContext context, List<Map<String, dynamic>> plans) {
    if (plans.isEmpty) return _empty(context, 'No nutrition plan is assigned.');
    return ListView(
        padding: EdgeInsets.fromLTRB(
          AppTheme.spacingMd,
          AppTheme.spacingMd,
          AppTheme.spacingMd,
          AppTheme.spacing3xl + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          for (final plan in plans)
            Align(
              alignment: AlignmentDirectional.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 840),
                child: Card(
                  margin: const EdgeInsets.only(bottom: AppTheme.spacingSm),
                  child: ExpansionTile(
                    title: Text(plan['name'] as String? ??
                        context.l10n.text('Nutrition plan')),
                    subtitle: Text(
                        '${context.l10n.text('Daily targets')}: ${plan['daily_calorie_target'] ?? '—'} ${context.l10n.text('kcal')} · ${plan['daily_protein_target'] ?? '—'} ${context.l10n.text('g')} · ${plan['daily_carbs_target'] ?? '—'} ${context.l10n.text('g')}'),
                    children: [
                  for (final meal in _records(plan['diet_plan_meals']))
                    _meal(context, meal),
                ])),
              ),
            ),
        ]);
  }

  Widget _meal(BuildContext context, Map<String, dynamic> meal) {
    final items = _records(meal['diet_meal_items']);
    var totals = <String, num>{'calories': 0, 'protein': 0, 'carbs': 0};
    var complete = items.isNotEmpty;
    for (final item in items) {
      final food = item['food'];
      final macros = food is Map
          ? TraineePlanService.macros(
              Map<String, dynamic>.from(food), item['quantity_grams'] as num?)
          : null;
      if (macros == null) {
        complete = false;
        continue;
      }
      for (final key in totals.keys) {
        totals[key] = totals[key]! + macros[key]!;
      }
    }
    return ExpansionTile(
        title: Text(meal['name'] as String? ?? context.l10n.text('Meal')),
        subtitle: Text(complete
            ? '${totals['calories']!.round()} ${context.l10n.text('kcal')} · ${context.l10n.text('Protein')}: ${totals['protein']!.round()} ${context.l10n.text('g')} · ${context.l10n.text('Carbohydrates')}: ${totals['carbs']!.round()} ${context.l10n.text('g')}'
            : context.l10n.text('Nutrition totals incomplete')),
        children: [
          for (final item in items)
            ListTile(
                title: Text(item['food']?['name'] as String? ??
                    context.l10n.text('Food unavailable')),
                subtitle: Text(
                    '${item['quantity_grams'] ?? '—'} ${context.l10n.text('g')}')),
        ]);
  }

  Widget _empty(BuildContext context, String message) => Center(
      child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacingLg),
          child:
              Text(context.l10n.text(message), textAlign: TextAlign.center)));

  List<Map<String, dynamic>> _records(Object? value) =>
      List<Map<String, dynamic>>.from(value as List? ?? const []);

  String _exerciseDetails(BuildContext context, Map<String, dynamic> exercise) {
    final details = <String>[
      '${exercise['sets'] ?? '—'} × ${exercise['repetitions'] ?? '—'}',
    ];
    final prescribedNotes = exercise['notes'] as String?;
    if (prescribedNotes?.isNotEmpty == true) details.add(prescribedNotes!);
    final info = exercise['exercise'];
    if (info is Map) {
      final description = info['description'] as String?;
      if (description?.isNotEmpty == true) details.add(description!);
    }
    return details.join('\n');
  }

  void _openWorkout(BuildContext context, WorkoutPlanSelection selection) {
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
      builder: (_) => WorkoutExecutionPage(selection: selection),
    ));
  }

  String _weekday(BuildContext context, int? day) => context.l10n.text(const [
        'Sunday',
        'Monday',
        'Tuesday',
        'Wednesday',
        'Thursday',
        'Friday',
        'Saturday'
      ][day != null && day >= 0 && day < 7 ? day : 0]);
}
