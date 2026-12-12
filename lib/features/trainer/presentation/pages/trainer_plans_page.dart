import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainer/data/trainer_plan_service.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class TrainerPlansPage extends ConsumerStatefulWidget {
  const TrainerPlansPage({super.key, this.service});

  final TrainerPlanService? service;

  @override
  ConsumerState<TrainerPlansPage> createState() => _TrainerPlansPageState();
}

class TrainerPlansForTraineePage extends StatelessWidget {
  const TrainerPlansForTraineePage({
    required this.trainee,
    this.service,
    super.key,
  });

  final Map<String, dynamic> trainee;
  final TrainerPlanService? service;

  @override
  Widget build(BuildContext context) =>
      _TraineePlanWorkspace(trainee: trainee, service: service);
}

class _TrainerPlansPageState extends ConsumerState<TrainerPlansPage> {
  late Future<List<Map<String, dynamic>>> _trainees;

  @override
  void initState() {
    super.initState();
    _trainees = _service.assignedTrainees();
  }

  TrainerPlanService get _service =>
      widget.service ?? TrainerPlanService(ref.read(supabaseClientProvider));

  Future<void> _reload() async {
    setState(() {
      _trainees = _service.assignedTrainees();
    });
    await _trainees;
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<List<Map<String, dynamic>>>(
        future: _trainees,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _StateMessage(
              message: context.l10n.error(snapshot.error!),
              action: context.l10n.text('Try again'),
              onPressed: _reload,
            );
          }
          final rows = snapshot.data ?? [];
          if (rows.isEmpty) {
            return Center(
              child: Text(
                context.l10n.text('No trainees are assigned to you yet.'),
              ),
            );
          }
          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              padding: const EdgeInsets.all(AppTheme.spacingMd),
              children: [
                Align(
                  alignment: AlignmentDirectional.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 840),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          context.l10n.text('Choose a trainee'),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: AppTheme.spacingSm),
                        for (final row in rows)
                          Card(
                            margin: const EdgeInsets.only(
                              bottom: AppTheme.spacingSm,
                            ),
                            child: ListTile(
                              leading: const Icon(Icons.person_outline),
                              title: Text(
                                row['full_name'] as String? ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                row['email'] as String? ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.of(
                                context,
                                rootNavigator: true,
                              ).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => _TraineePlanWorkspace(
                                    trainee: row,
                                    service: widget.service,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
}

class _TraineePlanWorkspace extends ConsumerStatefulWidget {
  const _TraineePlanWorkspace({required this.trainee, this.service});

  final Map<String, dynamic> trainee;
  final TrainerPlanService? service;

  @override
  ConsumerState<_TraineePlanWorkspace> createState() =>
      _TraineePlanWorkspaceState();
}

class _TraineePlanWorkspaceState extends ConsumerState<_TraineePlanWorkspace>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  final GlobalKey<ScaffoldMessengerState> _messengerKey =
      GlobalKey<ScaffoldMessengerState>();
  final TrainerPlanMutationRunner _mutations = TrainerPlanMutationRunner();
  late Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)> _plans;

  TrainerPlanService get _service =>
      widget.service ?? TrainerPlanService(ref.read(supabaseClientProvider));

  String get _id => widget.trainee['id'] as String;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _load() {
    _plans = Future.wait([
      _service.workoutPlans(_id),
      _service.nutritionPlans(_id),
    ]).then((x) => (x[0], x[1]));
  }

  Future<void> _refresh() async {
    setState(_load);
    await _plans;
  }

  Future<T> _mutate<T>(String key, Future<T> Function() action) =>
      _mutations.run(key, action, () async {
        if (mounted) {
          await _refresh();
        }
      });

  Future<void> _newPlan(bool workout) async {
    final result = await showDialog<({String name, String duration})>(
      context: context,
      builder: (_) => _NewPlanDialog(isWorkout: workout),
    );
    if (result == null || !mounted) return;
    try {
      if (workout) {
        await _mutate(
          'workout-plan-new',
          () => _service.saveWorkoutPlan(
            traineeId: _id,
            name: result.name,
            durationType: result.duration,
          ),
        );
      } else {
        await _mutate(
          'nutrition-plan-new',
          () => _service.saveNutritionPlan(
            traineeId: _id,
            name: result.name,
          ),
        );
      }
      if (mounted) {
        _showSuccess(context.l10n.text('Plan saved.'));
      }
    } catch (e) {
      _showError(e);
    }
  }

  Future<bool> _confirmRemove(String objectName) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            context.l10n.text('Remove {item}?', values: {'item': objectName}),
          ),
          content: Text(context.l10n.text('This change cannot be undone.')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.l10n.text('Cancel')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: context.tokens.error,
                foregroundColor: context.tokens.onError,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.l10n.text('Remove')),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _addWorkoutDay(
    Map<String, dynamic> plan, {
    Map<String, dynamic>? day,
  }) async {
    final result = await showDialog<({String name, int weekday})>(
      context: context,
      builder: (_) => _WorkoutDayDialog(day: day),
    );
    if (result == null || !mounted) return;
    try {
      await _mutate(
        'workout-day-${day?['id'] ?? 'new'}',
        () => _service.saveWorkoutDay(
          id: day?['id'] as String?,
          planId: plan['id'] as String,
          weekday: result.weekday,
          name: result.name,
          order: (day?['sort_order'] as num?)?.toInt() ??
              ((plan['workout_days'] as List?)?.length ?? 0),
        ),
      );
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _addWorkoutExercise(
    Map<String, dynamic> plan,
    Map<String, dynamic> day, {
    Map<String, dynamic>? item,
  }) async {
    final List<Map<String, dynamic>> exercises;
    try {
      exercises = await _service.searchExercises('');
    } catch (error) {
      _showError(error);
      return;
    }
    if (!mounted) return;

    final result = await showDialog<
        ({String exerciseId, int sets, int reps, String instructions})>(
      context: context,
      builder: (_) => _WorkoutExerciseDialog(
        exercises: exercises,
        item: item,
      ),
    );
    if (result == null || !mounted) return;

    try {
      await _mutate(
        'workout-exercise-${item?['id'] ?? 'new'}',
        () => _service.saveWorkoutExercise(
          id: item?['id'] as String?,
          dayId: day['id'] as String,
          exerciseId: result.exerciseId,
          sets: result.sets,
          reps: result.reps,
          order: (item?['sort_order'] as num?)?.toInt() ??
              ((day['workout_plan_exercises'] as List?)?.length ?? 0),
          instructions: result.instructions,
        ),
      );
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _addMeal(
    Map<String, dynamic> plan, {
    Map<String, dynamic>? meal,
  }) async {
    final result = await showDialog<({String name, int? weekday})>(
      context: context,
      builder: (_) => _MealDialog(meal: meal),
    );
    if (result == null || !mounted) return;
    try {
      await _mutate(
        'meal-${meal?['id'] ?? 'new'}',
        () => _service.saveMeal(
          id: meal?['id'] as String?,
          planId: plan['id'] as String,
          name: result.name,
          order: (meal?['sort_order'] as num?)?.toInt() ??
              ((plan['diet_plan_meals'] as List?)?.length ?? 0),
          weekday: result.weekday,
        ),
      );
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _shiftOrder(
    List rows,
    int index,
    int delta,
    Future<void> Function(List<String>) save,
  ) async {
    final next = index + delta;
    if (next < 0 || next >= rows.length) return;
    final ids = TrainerPlanService.reorderedIds(
      rows.map((row) => row['id'] as String).toList(),
      index,
      next,
    );
    try {
      await _mutate(
        'reorder-${rows.map((r) => r['id']).join(',')}',
        () => save(ids),
      );
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _addFood(
    Map<String, dynamic> meal, {
    Map<String, dynamic>? item,
  }) async {
    final List<Map<String, dynamic>> foods;
    try {
      foods = await _service.searchFoods('');
    } catch (error) {
      _showError(error);
      return;
    }
    if (!mounted) return;

    final result = await showDialog<({String foodId, double grams})>(
      context: context,
      builder: (_) => _MealFoodDialog(foods: foods, item: item),
    );
    if (result == null || !mounted) return;

    try {
      await _mutate(
        'food-item-${item?['id'] ?? 'new'}',
        () => _service.saveMealFood(
          id: item?['id'] as String?,
          mealId: meal['id'] as String,
          foodId: result.foodId,
          grams: result.grams,
          order: (item?['sort_order'] as num?)?.toInt() ??
              ((meal['diet_meal_items'] as List?)?.length ?? 0),
        ),
      );
    } catch (error) {
      _showError(error);
    }
  }

  void _showError(Object error) {
    if (!mounted) return;
    final tokens = context.tokens;
    final messenger =
        _messengerKey.currentState ?? ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        key: const ValueKey('trainer-plan-error-snackbar'),
        backgroundColor: tokens.errorContainer,
        behavior: SnackBarBehavior.floating,
        content: Text(
          context.l10n.error(error),
          style: TextStyle(color: tokens.onErrorContainer),
        ),
      ),
    );
  }

  void _showSuccess(String message) {
    if (!mounted) return;
    final tokens = context.tokens;
    final messenger =
        _messengerKey.currentState ?? ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: tokens.successContainer,
        behavior: SnackBarBehavior.floating,
        content: Text(
          message,
          style: TextStyle(color: tokens.onSuccessContainer),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ScaffoldMessenger(
        key: _messengerKey,
        child: Scaffold(
          appBar: AppBar(
            title: Text(
              widget.trainee['full_name'] as String? ??
                  context.l10n.text('Trainee'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          body: FutureBuilder<
              (List<Map<String, dynamic>>, List<Map<String, dynamic>>)>(
            future: _plans,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return _StateMessage(
                  message: context.l10n.error(snapshot.error!),
                  action: context.l10n.text('Try again'),
                  onPressed: _refresh,
                );
              }
              final lists = snapshot.data!;
              return Column(
                children: [
                  TabBar(
                    controller: _tabs,
                    tabs: [
                      Tab(text: context.l10n.text('Workout plans')),
                      Tab(text: context.l10n.text('Nutrition plans')),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      controller: _tabs,
                      children: [
                        _planList(context, lists.$1, true),
                        _planList(context, lists.$2, false),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          floatingActionButton: FloatingActionButton.extended(
            key: const ValueKey('trainer-create-plan-fab'),
            onPressed: () => _newPlan(_tabs.index == 0),
            icon: const Icon(Icons.add),
            label: Text(context.l10n.text('Create plan')),
          ),
        ),
      );

  Widget _reorderAndMenu({
    required BuildContext context,
    required bool canMoveUp,
    required bool canMoveDown,
    required VoidCallback onMoveUp,
    required VoidCallback onMoveDown,
    required String editLabel,
    required String removeLabel,
    required VoidCallback onEdit,
    required Future<void> Function() onRemove,
    Key? menuKey,
  }) {
    final l10n = context.l10n;
    final tokens = context.tokens;
    return TooltipTheme(
      data: const TooltipThemeData(
        preferBelow: false,
        verticalOffset: 24,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: l10n.text('Move up'),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: canMoveUp ? onMoveUp : null,
            icon: const Icon(Icons.arrow_upward),
          ),
          IconButton(
            tooltip: l10n.text('Move down'),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: canMoveDown ? onMoveDown : null,
            icon: const Icon(Icons.arrow_downward),
          ),
          PopupMenuButton<String>(
            key: menuKey,
            tooltip: l10n.text('More options'),
            icon: const Icon(Icons.more_vert),
            onSelected: (choice) {
              if (choice == 'edit') {
                onEdit();
              } else if (choice == 'remove') {
                onRemove();
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem<String>(
                value: 'edit',
                child: Row(
                  children: [
                    Icon(Icons.edit_outlined, size: 18, color: tokens.onSurface),
                    const SizedBox(width: AppTheme.spacingSm),
                    Text(editLabel),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'remove',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline, size: 18, color: tokens.error),
                    const SizedBox(width: AppTheme.spacingSm),
                    Text(
                      removeLabel,
                      style: TextStyle(color: tokens.error),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _planList(
    BuildContext context,
    List<Map<String, dynamic>> plans,
    bool workout,
  ) =>
      plans.isEmpty
          ? Center(child: Text(context.l10n.text('No plans yet')))
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  AppTheme.spacingMd,
                  AppTheme.spacingMd,
                  AppTheme.spacingMd,
                  96 + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  for (final plan in plans)
                    Align(
                      alignment: AlignmentDirectional.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 840),
                        child: Card(
                          margin: const EdgeInsets.only(
                            bottom: AppTheme.spacingSm,
                          ),
                          child: ExpansionTile(
                            key: PageStorageKey<String>(
                              'plan-${workout ? 'w' : 'n'}-${plan['id']}',
                            ),
                            title: Text(
                              (plan['name'] as String?)?.trim().isNotEmpty ==
                                      true
                                  ? (plan['name'] as String).trim()
                                  : context.l10n.text(
                                      workout
                                          ? 'Workout plan'
                                          : 'Nutrition plan',
                                    ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              context.l10n.text(
                                plan['is_active'] == true
                                    ? 'Active'
                                    : 'Inactive',
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            children: [
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: TextButton.icon(
                                  onPressed: () => workout
                                      ? _addWorkoutDay(plan)
                                      : _addMeal(plan),
                                  icon: const Icon(Icons.add),
                                  label: Text(
                                    context.l10n.text(
                                      workout ? 'Add workout day' : 'Add meal',
                                    ),
                                  ),
                                ),
                              ),
                              if (workout) ...[
                                for (var dayIndex = 0;
                                    dayIndex <
                                        ((plan['workout_days'] as List?)
                                                ?.length ??
                                            0);
                                    dayIndex++)
                                  Builder(
                                    builder: (context) {
                                      final days =
                                          plan['workout_days'] as List;
                                      final day = days[dayIndex]
                                          as Map<String, dynamic>;
                                      final exercises =
                                          (day['workout_plan_exercises']
                                                  as List?) ??
                                              const [];
                                      final dayTitle =
                                          (day['name'] as String?)
                                                      ?.trim()
                                                      .isNotEmpty ==
                                                  true
                                              ? (day['name'] as String).trim()
                                              : _weekday(
                                                  context,
                                                  (day['day_of_week'] as num)
                                                      .toInt(),
                                                );
                                      return Card(
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: AppTheme.spacingSm,
                                          vertical: AppTheme.spacingXs,
                                        ),
                                        child: ExpansionTile(
                                          key: PageStorageKey<String>(
                                            'workout-day-${day['id']}',
                                          ),
                                          title: Text(
                                            dayTitle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          subtitle: Text(
                                            context.l10n.exerciseCount(
                                              exercises.length,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          trailing: _reorderAndMenu(
                                            context: context,
                                            menuKey: ValueKey(
                                              'day-menu-${day['id']}',
                                            ),
                                            canMoveUp: dayIndex > 0,
                                            canMoveDown:
                                                dayIndex < days.length - 1,
                                            onMoveUp: () => _shiftOrder(
                                              days,
                                              dayIndex,
                                              -1,
                                              (ids) =>
                                                  _service.reorderWorkoutDays(
                                                plan['id'] as String,
                                                ids,
                                              ),
                                            ),
                                            onMoveDown: () => _shiftOrder(
                                              days,
                                              dayIndex,
                                              1,
                                              (ids) =>
                                                  _service.reorderWorkoutDays(
                                                plan['id'] as String,
                                                ids,
                                              ),
                                            ),
                                            editLabel:
                                                context.l10n.text('Edit day'),
                                            removeLabel:
                                                context.l10n.text('Remove day'),
                                            onEdit: () => _addWorkoutDay(
                                              plan,
                                              day: Map<String, dynamic>.from(
                                                day,
                                              ),
                                            ),
                                            onRemove: () async {
                                              if (await _confirmRemove(
                                                context.l10n
                                                    .text('workout day'),
                                              )) {
                                                try {
                                                  await _mutate(
                                                    'workout-day-${day['id']}',
                                                    () => _service
                                                        .removeWorkoutDay(
                                                      day['id'] as String,
                                                      plan['id'] as String,
                                                    ),
                                                  );
                                                } catch (error) {
                                                  _showError(error);
                                                }
                                              }
                                            },
                                          ),
                                          children: [
                                            for (var exIndex = 0;
                                                exIndex < exercises.length;
                                                exIndex++)
                                              Builder(
                                                builder: (context) {
                                                  final exercise =
                                                      exercises[exIndex] as Map<
                                                          String, dynamic>;
                                                  return ListTile(
                                                    title: Text(
                                                      exercise['exercise']
                                                                  ?['name']
                                                              as String? ??
                                                          '',
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                    subtitle: Text(
                                                      context.l10n.text(
                                                        '{sets} sets · {reps} reps',
                                                        values: {
                                                          'sets':
                                                              exercise['sets'],
                                                          'reps': exercise[
                                                              'repetitions'],
                                                        },
                                                      ),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                    onTap: () =>
                                                        _addWorkoutExercise(
                                                      plan,
                                                      Map<String, dynamic>.from(
                                                        day,
                                                      ),
                                                      item: Map<String,
                                                          dynamic>.from(
                                                        exercise,
                                                      ),
                                                    ),
                                                    trailing: _reorderAndMenu(
                                                      context: context,
                                                      menuKey: ValueKey(
                                                        'exercise-menu-${exercise['id']}',
                                                      ),
                                                      canMoveUp: exIndex > 0,
                                                      canMoveDown: exIndex <
                                                          exercises.length - 1,
                                                      onMoveUp: () =>
                                                          _shiftOrder(
                                                        exercises,
                                                        exIndex,
                                                        -1,
                                                        (ids) => _service
                                                            .reorderWorkoutExercises(
                                                          day['id'] as String,
                                                          ids,
                                                        ),
                                                      ),
                                                      onMoveDown: () =>
                                                          _shiftOrder(
                                                        exercises,
                                                        exIndex,
                                                        1,
                                                        (ids) => _service
                                                            .reorderWorkoutExercises(
                                                          day['id'] as String,
                                                          ids,
                                                        ),
                                                      ),
                                                      editLabel: context.l10n
                                                          .text(
                                                              'Edit exercise'),
                                                      removeLabel: context.l10n
                                                          .text(
                                                              'Remove exercise'),
                                                      onEdit: () =>
                                                          _addWorkoutExercise(
                                                        plan,
                                                        Map<String,
                                                            dynamic>.from(day),
                                                        item: Map<String,
                                                            dynamic>.from(
                                                          exercise,
                                                        ),
                                                      ),
                                                      onRemove: () async {
                                                        if (await _confirmRemove(
                                                          context.l10n
                                                              .text('exercise'),
                                                        )) {
                                                          try {
                                                            await _mutate(
                                                              'workout-exercise-${exercise['id']}',
                                                              () => _service
                                                                  .removeWorkoutExercise(
                                                                exercise['id']
                                                                    as String,
                                                                day['id']
                                                                    as String,
                                                              ),
                                                            );
                                                          } catch (error) {
                                                            _showError(error);
                                                          }
                                                        }
                                                      },
                                                    ),
                                                  );
                                                },
                                              ),
                                            ListTile(
                                              leading: const Icon(Icons.add),
                                              title: Text(
                                                context.l10n
                                                    .text('Add exercise'),
                                              ),
                                              onTap: () => _addWorkoutExercise(
                                                plan,
                                                Map<String, dynamic>.from(day),
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                              ] else ...[
                                for (var mealIndex = 0;
                                    mealIndex <
                                        ((plan['diet_plan_meals'] as List?)
                                                ?.length ??
                                            0);
                                    mealIndex++)
                                  Builder(
                                    builder: (context) {
                                      final meals =
                                          plan['diet_plan_meals'] as List;
                                      final meal = meals[mealIndex]
                                          as Map<String, dynamic>;
                                      final mealItems =
                                          (meal['diet_meal_items'] as List?) ??
                                              const [];
                                      return Card(
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: AppTheme.spacingSm,
                                          vertical: AppTheme.spacingXs,
                                        ),
                                        child: ExpansionTile(
                                          key: PageStorageKey<String>(
                                            'meal-${meal['id']}',
                                          ),
                                          title: Text(
                                            meal['name'] as String? ?? '',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          trailing: _reorderAndMenu(
                                            context: context,
                                            menuKey: ValueKey(
                                              'meal-menu-${meal['id']}',
                                            ),
                                            canMoveUp: mealIndex > 0,
                                            canMoveDown:
                                                mealIndex < meals.length - 1,
                                            onMoveUp: () => _shiftOrder(
                                              meals,
                                              mealIndex,
                                              -1,
                                              (ids) => _service.reorderMeals(
                                                plan['id'] as String,
                                                ids,
                                              ),
                                            ),
                                            onMoveDown: () => _shiftOrder(
                                              meals,
                                              mealIndex,
                                              1,
                                              (ids) => _service.reorderMeals(
                                                plan['id'] as String,
                                                ids,
                                              ),
                                            ),
                                            editLabel:
                                                context.l10n.text('Edit meal'),
                                            removeLabel: context.l10n
                                                .text('Remove meal'),
                                            onEdit: () => _addMeal(
                                              plan,
                                              meal: Map<String, dynamic>.from(
                                                meal,
                                              ),
                                            ),
                                            onRemove: () async {
                                              if (await _confirmRemove(
                                                context.l10n.text('meal'),
                                              )) {
                                                try {
                                                  await _mutate(
                                                    'meal-${meal['id']}',
                                                    () => _service.removeMeal(
                                                      meal['id'] as String,
                                                      plan['id'] as String,
                                                    ),
                                                  );
                                                } catch (error) {
                                                  _showError(error);
                                                }
                                              }
                                            },
                                          ),
                                          children: [
                                            for (final item in mealItems)
                                              ListTile(
                                                title: Text(
                                                  item['food']?['name']
                                                          as String? ??
                                                      '',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                subtitle: Text(
                                                  '${item['quantity_grams']} g · ${item['food']?['calories_per_100g'] ?? '—'} kcal/100g',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                onTap: () => _addFood(
                                                  Map<String, dynamic>.from(
                                                    meal,
                                                  ),
                                                  item:
                                                      Map<String, dynamic>.from(
                                                    item as Map,
                                                  ),
                                                ),
                                                trailing: PopupMenuButton<
                                                    String>(
                                                  tooltip: context.l10n
                                                      .text('More options'),
                                                  icon: const Icon(
                                                    Icons.more_vert,
                                                  ),
                                                  onSelected: (choice) async {
                                                    if (choice == 'edit') {
                                                      await _addFood(
                                                        Map<String,
                                                            dynamic>.from(meal),
                                                        item: Map<String,
                                                            dynamic>.from(
                                                          item as Map,
                                                        ),
                                                      );
                                                    } else if (choice ==
                                                        'remove') {
                                                      if (await _confirmRemove(
                                                        context.l10n
                                                            .text('food'),
                                                      )) {
                                                        try {
                                                          await _mutate(
                                                            'food-item-${item['id']}',
                                                            () => _service
                                                                .removeMealFood(
                                                              item['id']
                                                                  as String,
                                                              meal['id']
                                                                  as String,
                                                            ),
                                                          );
                                                        } catch (error) {
                                                          _showError(error);
                                                        }
                                                      }
                                                    }
                                                  },
                                                  itemBuilder: (context) => [
                                                    PopupMenuItem<String>(
                                                      value: 'edit',
                                                      child: Text(
                                                        context.l10n.text(
                                                          'Edit food quantity',
                                                        ),
                                                      ),
                                                    ),
                                                    PopupMenuItem<String>(
                                                      value: 'remove',
                                                      child: Text(
                                                        context.l10n.text(
                                                          'Remove food',
                                                        ),
                                                        style: TextStyle(
                                                          color: context
                                                              .tokens.error,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ListTile(
                                              leading: const Icon(Icons.add),
                                              title: Text(
                                                context.l10n.text('Add food'),
                                              ),
                                              onTap: () => _addFood(
                                                Map<String, dynamic>.from(meal),
                                              ),
                                            ),
                                            _mealTotals(
                                              context,
                                              Map<String, dynamic>.from(meal),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                _dailyTotals(context, plan),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );

  String _weekday(BuildContext context, int day) {
    const names = [
      'Sunday',
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
    ];
    if (day < 0 || day >= names.length) {
      return context.l10n.text('Day');
    }
    return context.l10n.text(names[day]);
  }

  Widget _mealTotals(BuildContext context, Map<String, dynamic> meal) {
    var total = const FoodMacros(calories: 0, protein: 0, carbs: 0);
    var incomplete = false;
    for (final item in (meal['diet_meal_items'] as List? ?? const [])) {
      try {
        total += FoodMacros.forQuantity(
          Map<String, dynamic>.from(item['food'] as Map),
          (item['quantity_grams'] as num).toDouble(),
        );
      } catch (_) {
        incomplete = true;
      }
    }
    return ListTile(
      title: Text(
        context.l10n.text(
          incomplete
              ? 'Totals incomplete: missing food data'
              : 'Meal totals',
        ),
      ),
      subtitle: Text(
        '${total.calories.toStringAsFixed(1)} kcal · ${total.protein.toStringAsFixed(1)} g ${context.l10n.text('protein')} · ${total.carbs.toStringAsFixed(1)} g ${context.l10n.text('carbohydrates')}',
      ),
    );
  }

  Widget _dailyTotals(BuildContext context, Map<String, dynamic> plan) {
    final meals = List<Map<String, dynamic>>.from(
      plan['diet_plan_meals'] as List? ?? const [],
    );
    final totalsByDay = FoodMacros.totalsByWeekday(meals);
    final days = totalsByDay.keys.toList()..sort();
    if (days.isEmpty) {
      return ListTile(
        title: Text(context.l10n.text('Daily totals unavailable')),
        subtitle: Text(
          context.l10n.text(
            'Assign meals to a weekday to calculate daily totals.',
          ),
        ),
      );
    }
    return Column(
      children: [
        for (final day in days) ...[
          Builder(
            builder: (context) {
              final daily = totalsByDay[day]!;
              final total = daily.total;
              return ListTile(
                title: Text(
                  context.l10n.text(
                    '{day} totals',
                    values: {'day': _weekday(context, day)},
                  ),
                ),
                subtitle: Text(
                  context.l10n.text(
                    daily.incomplete
                        ? 'Totals incomplete: missing food data'
                        : '{calories} kcal · {protein} g protein · {carbs} g carbohydrates',
                    values: {
                      'calories': total.calories.toStringAsFixed(1),
                      'protein': total.protein.toStringAsFixed(1),
                      'carbs': total.carbs.toStringAsFixed(1),
                    },
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

class _NewPlanDialog extends StatefulWidget {
  const _NewPlanDialog({required this.isWorkout});

  final bool isWorkout;

  @override
  State<_NewPlanDialog> createState() => _NewPlanDialogState();
}

class _NewPlanDialogState extends State<_NewPlanDialog> {
  final TextEditingController _nameController = TextEditingController();
  String _duration = 'weekly';

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        context.l10n.text(
          widget.isWorkout ? 'New workout plan' : 'New nutrition plan',
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameController,
            decoration: InputDecoration(
              labelText: context.l10n.text('Plan name'),
            ),
          ),
          if (widget.isWorkout)
            DropdownButtonFormField<String>(
              key: ValueKey<String>(_duration),
              initialValue: _duration,
              items: [
                for (final v in const ['weekly', 'monthly'])
                  DropdownMenuItem(
                    value: v,
                    child: Text(context.l10n.text(v)),
                  ),
              ],
              onChanged: (v) => setState(() => _duration = v ?? 'weekly'),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.l10n.text('Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            (name: _nameController.text, duration: _duration),
          ),
          child: Text(context.l10n.text('Save')),
        ),
      ],
    );
  }
}

const List<String> _weekdayNames = [
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
];

class _WorkoutDayDialog extends StatefulWidget {
  const _WorkoutDayDialog({this.day});

  final Map<String, dynamic>? day;

  @override
  State<_WorkoutDayDialog> createState() => _WorkoutDayDialogState();
}

class _WorkoutDayDialogState extends State<_WorkoutDayDialog> {
  late final TextEditingController _nameController =
      TextEditingController(text: widget.day?['name'] as String? ?? '');
  late int _weekday = (widget.day?['day_of_week'] as num?)?.toInt() ?? 1;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(
        l10n.text(widget.day == null ? 'Add workout day' : 'Edit day'),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              autofocus: true,
              decoration: InputDecoration(labelText: l10n.text('Name')),
            ),
            const SizedBox(height: AppTheme.spacingSm),
            DropdownButtonFormField<int>(
              key: ValueKey<int>(_weekday),
              initialValue: _weekday,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.text('Day of week')),
              items: [
                for (var i = 0; i < _weekdayNames.length; i++)
                  DropdownMenuItem<int>(
                    value: i,
                    child: Text(
                      l10n.text(_weekdayNames[i]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _weekday = value);
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.text('Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            (name: _nameController.text.trim(), weekday: _weekday),
          ),
          child: Text(l10n.text('Save')),
        ),
      ],
    );
  }
}

class _MealDialog extends StatefulWidget {
  const _MealDialog({this.meal});

  final Map<String, dynamic>? meal;

  @override
  State<_MealDialog> createState() => _MealDialogState();
}

class _MealDialogState extends State<_MealDialog> {
  late final TextEditingController _nameController =
      TextEditingController(text: widget.meal?['name'] as String? ?? '');
  late int? _weekday = (widget.meal?['day_of_week'] as num?)?.toInt();
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.text(widget.meal == null ? 'Add meal' : 'Edit meal')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.text('Meal name'),
                errorText: _error,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: AppTheme.spacingSm),
            DropdownButtonFormField<int?>(
              key: ValueKey<int?>(_weekday),
              initialValue: _weekday,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.text('Day of week')),
              items: [
                DropdownMenuItem<int?>(
                  value: null,
                  child: Text(l10n.text('No day assigned')),
                ),
                for (var i = 0; i < _weekdayNames.length; i++)
                  DropdownMenuItem<int?>(
                    value: i,
                    child: Text(
                      l10n.text(_weekdayNames[i]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) => setState(() => _weekday = value),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.text('Cancel')),
        ),
        FilledButton(
          onPressed: () {
            final name = _nameController.text.trim();
            if (name.isEmpty) {
              setState(() => _error = l10n.text('Meal name is required.'));
              return;
            }
            Navigator.pop(context, (name: name, weekday: _weekday));
          },
          child: Text(l10n.text('Save')),
        ),
      ],
    );
  }
}

class _WorkoutExerciseDialog extends StatefulWidget {
  const _WorkoutExerciseDialog({
    required this.exercises,
    this.item,
  });

  final List<Map<String, dynamic>> exercises;
  final Map<String, dynamic>? item;

  @override
  State<_WorkoutExerciseDialog> createState() => _WorkoutExerciseDialogState();
}

class _WorkoutExerciseDialogState extends State<_WorkoutExerciseDialog> {
  late final TextEditingController _noteController =
      TextEditingController(text: widget.item?['notes'] as String? ?? '');
  late final TextEditingController _setsController = TextEditingController(
    text: '${(widget.item?['sets'] as num?)?.toInt() ?? 3}',
  );
  late final TextEditingController _repsController = TextEditingController(
    text: '${(widget.item?['repetitions'] as num?)?.toInt() ?? 10}',
  );
  late final List<Map<String, dynamic>> _allExercises;
  String? _selectedId;
  String _query = '';
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _allExercises = List<Map<String, dynamic>>.from(widget.exercises);
    final initialId = widget.item?['exercise_id'] as String?;
    if (initialId != null) {
      if (!_allExercises.any((row) => row['id'] == initialId)) {
        final embedded = widget.item?['exercise'];
        if (embedded is Map) {
          _allExercises.insert(0, {
            'id': initialId,
            ...Map<String, dynamic>.from(embedded),
          });
        }
      }
      if (_allExercises.any((row) => row['id'] == initialId)) {
        _selectedId = initialId;
      }
    }
  }

  @override
  void dispose() {
    _noteController.dispose();
    _setsController.dispose();
    _repsController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _filteredExercises => _allExercises
      .where(
        (row) => (row['name'] as String? ?? '').toLowerCase().contains(_query),
      )
      .toList();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final filtered = _filteredExercises;
    final effectiveSelected =
        filtered.any((row) => row['id'] == _selectedId) ? _selectedId : null;

    return AlertDialog(
      title: Text(
        l10n.text(
          widget.item == null ? 'Add exercise' : 'Edit exercise',
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                labelText: l10n.text('Search exercises'),
              ),
              onChanged: (value) {
                setState(() {
                  _query = value.trim().toLowerCase();
                  final stillVisible = _filteredExercises
                      .any((row) => row['id'] == _selectedId);
                  if (!stillVisible) {
                    _selectedId = null;
                  }
                });
              },
            ),
            const SizedBox(height: AppTheme.spacingSm),
            DropdownButtonFormField<String>(
              key: ValueKey<String?>('exercise-picker-$effectiveSelected'),
              initialValue: effectiveSelected,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: l10n.text('Exercise'),
              ),
              items: [
                for (final exercise in filtered)
                  DropdownMenuItem(
                    value: exercise['id'] as String,
                    child: Text(
                      exercise['name'] as String? ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) => setState(() {
                _selectedId = value;
                _validationError = null;
              }),
            ),
            const SizedBox(height: AppTheme.spacingSm),
            TextFormField(
              controller: _setsController,
              decoration: InputDecoration(labelText: l10n.text('Sets')),
              keyboardType: TextInputType.number,
              onChanged: (_) {
                if (_validationError != null) {
                  setState(() => _validationError = null);
                }
              },
            ),
            const SizedBox(height: AppTheme.spacingSm),
            TextFormField(
              controller: _repsController,
              decoration: InputDecoration(
                labelText: l10n.text('Repetitions'),
              ),
              keyboardType: TextInputType.number,
              onChanged: (_) {
                if (_validationError != null) {
                  setState(() => _validationError = null);
                }
              },
            ),
            const SizedBox(height: AppTheme.spacingSm),
            TextField(
              controller: _noteController,
              decoration: InputDecoration(
                labelText: l10n.text('Instructions'),
              ),
            ),
            if (_validationError != null) ...[
              const SizedBox(height: AppTheme.spacingSm),
              Text(
                _validationError!,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: context.tokens.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.text('Cancel')),
        ),
        FilledButton(
          onPressed: effectiveSelected == null
              ? null
              : () {
                  final sets =
                      TrainerPlanService.parseNormalizedInt(_setsController.text);
                  final reps =
                      TrainerPlanService.parseNormalizedInt(_repsController.text);
                  if (sets == null || sets < 1 || reps == null || reps < 1) {
                    setState(() {
                      _validationError = l10n.text(
                        'Sets and repetitions must be at least one.',
                      );
                    });
                    return;
                  }
                  Navigator.pop(
                    context,
                    (
                      exerciseId: effectiveSelected,
                      sets: sets,
                      reps: reps,
                      instructions: _noteController.text,
                    ),
                  );
                },
          child: Text(l10n.text('Save')),
        ),
      ],
    );
  }
}

class _MealFoodDialog extends StatefulWidget {
  const _MealFoodDialog({
    required this.foods,
    this.item,
  });

  final List<Map<String, dynamic>> foods;
  final Map<String, dynamic>? item;

  @override
  State<_MealFoodDialog> createState() => _MealFoodDialogState();
}

class _MealFoodDialogState extends State<_MealFoodDialog> {
  late final TextEditingController _gramsController = TextEditingController(
    text: '${(widget.item?['quantity_grams'] as num?)?.toDouble() ?? 100}',
  );
  late final List<Map<String, dynamic>> _allFoods;
  String? _foodId;
  String _query = '';
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _allFoods = List<Map<String, dynamic>>.from(widget.foods);
    final initialId = widget.item?['food_id'] as String?;
    if (initialId != null) {
      if (!_allFoods.any((row) => row['id'] == initialId)) {
        final embedded = widget.item?['food'];
        if (embedded is Map) {
          _allFoods.insert(0, {
            'id': initialId,
            ...Map<String, dynamic>.from(embedded),
          });
        }
      }
      if (_allFoods.any((row) => row['id'] == initialId)) {
        _foodId = initialId;
      }
    }
  }

  @override
  void dispose() {
    _gramsController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _filteredFoods => _allFoods
      .where(
        (row) => (row['name'] as String? ?? '').toLowerCase().contains(_query),
      )
      .toList();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final filtered = _filteredFoods;
    final effectiveFoodId =
        filtered.any((row) => row['id'] == _foodId) ? _foodId : null;

    return AlertDialog(
      title: Text(
        l10n.text(
          widget.item == null ? 'Add food' : 'Edit food quantity',
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                labelText: l10n.text('Search foods'),
              ),
              onChanged: (value) {
                setState(() {
                  _query = value.trim().toLowerCase();
                  final stillVisible =
                      _filteredFoods.any((row) => row['id'] == _foodId);
                  if (!stillVisible) {
                    _foodId = null;
                  }
                });
              },
            ),
            const SizedBox(height: AppTheme.spacingSm),
            DropdownButtonFormField<String>(
              key: ValueKey<String?>('food-picker-$effectiveFoodId'),
              initialValue: effectiveFoodId,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.text('Food')),
              items: [
                for (final food in filtered)
                  DropdownMenuItem(
                    value: food['id'] as String,
                    child: Text(
                      '${food['name']} · ${food['calories_per_100g']} kcal',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (value) => setState(() {
                _foodId = value;
                _validationError = null;
              }),
            ),
            const SizedBox(height: AppTheme.spacingSm),
            TextFormField(
              controller: _gramsController,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: l10n.text('Quantity (g)'),
                errorText: _validationError,
              ),
              onChanged: (_) {
                if (_validationError != null) {
                  setState(() => _validationError = null);
                }
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.text('Cancel')),
        ),
        FilledButton(
          onPressed: effectiveFoodId == null
              ? null
              : () {
                  final grams = TrainerPlanService.parseNormalizedDouble(
                    _gramsController.text,
                  );
                  if (grams == null || !grams.isFinite || grams <= 0) {
                    setState(() {
                      _validationError =
                          l10n.text('Quantity must be greater than zero.');
                    });
                    return;
                  }
                  Navigator.pop(
                    context,
                    (foodId: effectiveFoodId, grams: grams),
                  );
                },
          child: Text(l10n.text('Save')),
        ),
      ],
    );
  }
}

class _StateMessage extends StatelessWidget {
  const _StateMessage({
    required this.message,
    required this.action,
    required this.onPressed,
  });

  final String message;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacingLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message, textAlign: TextAlign.center),
              TextButton(onPressed: onPressed, child: Text(action)),
            ],
          ),
        ),
      );
}
