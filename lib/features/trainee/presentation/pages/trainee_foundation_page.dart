import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/data/trainee_plan_service.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/pages/workout_execution_page.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class TraineeFoundationPage extends ConsumerStatefulWidget {
  const TraineeFoundationPage({required this.section, super.key});
  final int section; // 0 dashboard, 1 workout, 2 nutrition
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
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(context.l10n.text('Plans could not be loaded.')),
              TextButton.icon(
                  onPressed: _retry,
                  icon: const Icon(Icons.refresh),
                  label: Text(context.l10n.text('Retry'))),
            ]));
          }
          final workouts = snapshot.data!.$1;
          final nutrition = snapshot.data!.$2;
          if (widget.section == 1) return _workouts(context, workouts);
          if (widget.section == 2) return _nutrition(context, nutrition);
          return _dashboard(context, workouts, nutrition);
        },
      );

  Widget _dashboard(BuildContext context, List<Map<String, dynamic>> workouts,
      List<Map<String, dynamic>> nutrition) {
    final today = DateTime.now().weekday % 7;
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
    return ListView(
        padding: const EdgeInsets.all(AppTheme.spacingMd),
        children: [
          Text(context.l10n.text('Your training'),
              style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 12),
          _sectionCard(
              context,
              'Today’s workout',
              todayWorkout.isEmpty
                  ? 'No workout is scheduled for today.'
                  : (todayWorkout.first.$2['name'] as String?)?.isNotEmpty ==
                          true
                      ? todayWorkout.first.$2['name'] as String
                      : todayWorkout.first.$1['name'] as String? ??
                          context.l10n.text('Workout plan'),
              Icons.fitness_center,
              onTap: todaysSelection == null
                  ? null
                  : () => _openWorkout(context, todaysSelection)),
          if (todaysSelection != null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppTheme.spacingSm),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton.icon(
                  onPressed: () => _openWorkout(context, todaysSelection),
                  icon: const Icon(Icons.play_arrow),
                  label: Text(context.l10n.text('Start workout')),
                ),
              ),
            ),
          _sectionCard(
              context,
              'Nutrition plan',
              nutrition.isEmpty
                  ? 'No nutrition plan is assigned.'
                  : nutrition.first['name'] as String? ??
                      context.l10n.text('Nutrition plan'),
              Icons.restaurant),
          _sectionCard(
              context,
              'Assigned plans',
              context.l10n.traineePlanCounts(
                  workouts: workouts.length, nutrition: nutrition.length),
              Icons.assignment_outlined),
        ]);
  }

  bool _isPlanCurrent(Map<String, dynamic> plan) {
    final now = DateTime.now();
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
        padding: const EdgeInsets.all(AppTheme.spacingMd),
        children: [
          for (final plan in plans)
            Card(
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
        ]);
  }

  Widget _nutrition(BuildContext context, List<Map<String, dynamic>> plans) {
    if (plans.isEmpty) return _empty(context, 'No nutrition plan is assigned.');
    return ListView(
        padding: const EdgeInsets.all(AppTheme.spacingMd),
        children: [
          for (final plan in plans)
            Card(
                child: ExpansionTile(
                    title: Text(plan['name'] as String? ??
                        context.l10n.text('Nutrition plan')),
                    subtitle: Text(
                        '${context.l10n.text('Daily targets')}: ${plan['daily_calorie_target'] ?? '—'} ${context.l10n.text('kcal')} · ${plan['daily_protein_target'] ?? '—'} ${context.l10n.text('g')} · ${plan['daily_carbs_target'] ?? '—'} ${context.l10n.text('g')}'),
                    children: [
                  for (final meal in _records(plan['diet_plan_meals']))
                    _meal(context, meal),
                ])),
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

  Widget _sectionCard(
          BuildContext context, String title, String content, IconData icon,
          {VoidCallback? onTap}) =>
      Card(
          child: ListTile(
              leading: Icon(icon, color: context.tokens.primary),
              title: Text(context.l10n.text(title)),
              subtitle: Text(context.l10n.text(content)),
              onTap: onTap));

  void _openWorkout(BuildContext context, WorkoutPlanSelection selection) {
    Navigator.of(context).push(MaterialPageRoute<void>(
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
