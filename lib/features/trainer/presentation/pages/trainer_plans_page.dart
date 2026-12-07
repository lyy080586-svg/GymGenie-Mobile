import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainer/data/trainer_plan_service.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class TrainerPlansPage extends ConsumerStatefulWidget {
  const TrainerPlansPage({super.key});
  @override
  ConsumerState<TrainerPlansPage> createState() => _TrainerPlansPageState();
}

class TrainerPlansForTraineePage extends StatelessWidget {
  const TrainerPlansForTraineePage({required this.trainee, super.key});
  final Map<String, dynamic> trainee;
  @override
  Widget build(BuildContext context) => _TraineePlanWorkspace(trainee: trainee);
}

class _TrainerPlansPageState extends ConsumerState<TrainerPlansPage> {
  late Future<List<Map<String, dynamic>>> _trainees;
  @override
  void initState() {
    super.initState();
    _trainees = _service.assignedTrainees();
  }

  TrainerPlanService get _service =>
      TrainerPlanService(ref.read(supabaseClientProvider));
  Future<void> _reload() async {
    setState(() => _trainees = _service.assignedTrainees());
    await _trainees;
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<List<Map<String, dynamic>>>(
          future: _trainees,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting)
              return const Center(child: CircularProgressIndicator());
            if (snapshot.hasError)
              return _StateMessage(
                  message: context.l10n.error(snapshot.error!),
                  action: context.l10n.text('Try again'),
                  onPressed: _reload);
            final rows = snapshot.data ?? [];
            if (rows.isEmpty)
              return Center(
                  child: Text(context.l10n
                      .text('No trainees are assigned to you yet.')));
            return RefreshIndicator(
                onRefresh: _reload,
                child: ListView(
                    padding: const EdgeInsets.all(AppTheme.spacingMd),
                    children: [
                      Text(context.l10n.text('Choose a trainee'),
                          style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: AppTheme.spacingSm),
                      for (final row in rows)
                        Card(
                            child: ListTile(
                                leading: const Icon(Icons.person_outline),
                                title: Text(row['full_name'] as String? ?? ''),
                                subtitle: Text(row['email'] as String? ?? ''),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                        builder: (_) => _TraineePlanWorkspace(
                                            trainee: row))))),
                    ]));
          });
}

class _TraineePlanWorkspace extends ConsumerStatefulWidget {
  const _TraineePlanWorkspace({required this.trainee});
  final Map<String, dynamic> trainee;
  @override
  ConsumerState<_TraineePlanWorkspace> createState() =>
      _TraineePlanWorkspaceState();
}

class _TraineePlanWorkspaceState extends ConsumerState<_TraineePlanWorkspace>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  final TrainerPlanMutationRunner _mutations = TrainerPlanMutationRunner();
  late Future<(List<Map<String, dynamic>>, List<Map<String, dynamic>>)> _plans;
  TrainerPlanService get _service =>
      TrainerPlanService(ref.read(supabaseClientProvider));
  String get _id => widget.trainee['id'] as String;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() => _plans =
      Future.wait([_service.workoutPlans(_id), _service.nutritionPlans(_id)])
          .then((x) => (x[0], x[1]));
  Future<void> _refresh() async {
    setState(_load);
    await _plans;
  }

  Future<T> _mutate<T>(String key, Future<T> Function() action) =>
      _mutations.run(key, action, () async {
        if (mounted) await _refresh();
      });

  Future<void> _newPlan(bool workout) async {
    final name = TextEditingController();
    String duration = 'weekly';
    final save = await showDialog<bool>(
        context: context,
        builder: (dialog) => StatefulBuilder(
            builder: (context, setState) => AlertDialog(
                    title: Text(context.l10n.text(
                        workout ? 'New workout plan' : 'New nutrition plan')),
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      TextField(
                          controller: name,
                          decoration: InputDecoration(
                              labelText: context.l10n.text('Plan name'))),
                      if (workout)
                        DropdownButtonFormField<String>(
                            value: duration,
                            items: [
                              for (final v in ['weekly', 'monthly'])
                                DropdownMenuItem(
                                    value: v, child: Text(context.l10n.text(v)))
                            ],
                            onChanged: (v) =>
                                setState(() => duration = v ?? 'weekly'))
                    ]),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(dialog, false),
                          child: Text(context.l10n.text('Cancel'))),
                      FilledButton(
                          onPressed: () => Navigator.pop(dialog, true),
                          child: Text(context.l10n.text('Save')))
                    ])));
    if (save != true) return;
    try {
      if (workout) {
        await _mutate(
            'workout-plan-new',
            () => _service.saveWorkoutPlan(
                traineeId: _id, name: name.text, durationType: duration));
      } else {
        await _mutate('nutrition-plan-new',
            () => _service.saveNutritionPlan(traineeId: _id, name: name.text));
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.l10n.text('Plan saved.'))));
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.l10n.error(e))));
    }
  }

  Future<bool> _confirmRemove(String objectName) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(context.l10n
              .text('Remove {item}?', values: {'item': objectName})),
          content: Text(context.l10n.text('This change cannot be undone.')),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(context.l10n.text('Cancel'))),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(context.l10n.text('Remove'))),
          ],
        ),
      ) ??
      false;

  Future<String?> _askText(String title, {String initial = ''}) async {
    final controller = TextEditingController(text: initial);
    final result = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
              title: Text(context.l10n.text(title)),
              content: TextField(
                  controller: controller,
                  autofocus: true,
                  decoration:
                      InputDecoration(labelText: context.l10n.text('Name'))),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(context.l10n.text('Cancel'))),
                FilledButton(
                    onPressed: () =>
                        Navigator.pop(context, controller.text.trim()),
                    child: Text(context.l10n.text('Save')))
              ],
            ));
    controller.dispose();
    return result;
  }

  Future<void> _addWorkoutDay(Map<String, dynamic> plan,
      {Map<String, dynamic>? day}) async {
    final name = await _askText('Workout day name',
        initial: day?['name'] as String? ?? '');
    if (name == null) return;
    var weekday = (day?['day_of_week'] as num?)?.toInt() ?? 1;
    try {
      await _mutate(
          'workout-day-${day?['id'] ?? 'new'}',
          () => _service.saveWorkoutDay(
              id: day?['id'] as String?,
              planId: plan['id'] as String,
              weekday: weekday,
              name: name,
              order: (day?['sort_order'] as num?)?.toInt() ??
                  ((plan['workout_days'] as List?)?.length ?? 0)));
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _addWorkoutExercise(
      Map<String, dynamic> plan, Map<String, dynamic> day,
      {Map<String, dynamic>? item}) async {
    final exercises = await _service.searchExercises('');
    if (!mounted) return;
    var selected = item?['exercise_id'] as String?;
    var sets = (item?['sets'] as num?)?.toInt() ?? 3;
    var reps = (item?['repetitions'] as num?)?.toInt() ?? 10;
    var exerciseQuery = '';
    final note = TextEditingController(text: item?['notes'] as String? ?? '');
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(context.l10n
              .text(item == null ? 'Add exercise' : 'Edit exercise')),
          content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    labelText: context.l10n.text('Search exercises')),
                onChanged: (value) =>
                    update(() => exerciseQuery = value.toLowerCase())),
            DropdownButtonFormField<String>(
                initialValue: selected,
                decoration:
                    InputDecoration(labelText: context.l10n.text('Exercise')),
                items: [
                  for (final exercise in exercises.where((row) =>
                      (row['name'] as String)
                          .toLowerCase()
                          .contains(exerciseQuery)))
                    DropdownMenuItem(
                        value: exercise['id'] as String,
                        child: Text(
                            '${exercise['name']} · ${exercise['muscle_group']}'))
                ],
                onChanged: (value) => update(() => selected = value)),
            TextFormField(
                initialValue: '$sets',
                decoration:
                    InputDecoration(labelText: context.l10n.text('Sets')),
                keyboardType: TextInputType.number,
                onChanged: (value) => sets = int.tryParse(value) ?? 0),
            TextFormField(
                initialValue: '$reps',
                decoration: InputDecoration(
                    labelText: context.l10n.text('Repetitions')),
                keyboardType: TextInputType.number,
                onChanged: (value) => reps = int.tryParse(value) ?? 0),
            TextField(
                controller: note,
                decoration: InputDecoration(
                    labelText: context.l10n.text('Instructions'))),
          ])),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(context.l10n.text('Cancel'))),
            FilledButton(
                onPressed: selected == null
                    ? null
                    : () => Navigator.pop(dialogContext, true),
                child: Text(context.l10n.text('Save'))),
          ],
        ),
      ),
    );
    final instructions = note.text;
    note.dispose();
    if (result != true || selected == null) return;
    try {
      await _mutate(
          'workout-exercise-${item?['id'] ?? 'new'}',
          () => _service.saveWorkoutExercise(
              id: item?['id'] as String?,
              dayId: day['id'] as String,
              exerciseId: selected!,
              sets: sets,
              reps: reps,
              order: (item?['sort_order'] as num?)?.toInt() ??
                  ((day['workout_plan_exercises'] as List?)?.length ?? 0),
              instructions: instructions));
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _addMeal(Map<String, dynamic> plan,
      {Map<String, dynamic>? meal}) async {
    final name =
        await _askText('Meal name', initial: meal?['name'] as String? ?? '');
    if (name == null) return;
    try {
      await _mutate(
          'meal-${meal?['id'] ?? 'new'}',
          () => _service.saveMeal(
              id: meal?['id'] as String?,
              planId: plan['id'] as String,
              name: name,
              order: (meal?['sort_order'] as num?)?.toInt() ??
                  ((plan['diet_plan_meals'] as List?)?.length ?? 0),
              weekday: (meal?['day_of_week'] as num?)?.toInt()));
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _shiftOrder(List rows, int index, int delta,
      Future<void> Function(List<String>) save) async {
    final next = index + delta;
    if (next < 0 || next >= rows.length) return;
    final ids = TrainerPlanService.reorderedIds(
      rows.map((row) => row['id'] as String).toList(),
      index,
      next,
    );
    try {
      await _mutate(
          'reorder-${rows.map((r) => r['id']).join(',')}', () => save(ids));
    } catch (error) {
      _showError(error);
    }
  }

  Future<void> _addFood(Map<String, dynamic> meal,
      {Map<String, dynamic>? item}) async {
    final foods = await _service.searchFoods('');
    if (!mounted) return;
    var foodId = item?['food_id'] as String?;
    var grams = (item?['quantity_grams'] as num?)?.toDouble() ?? 100;
    var foodQuery = '';
    final result = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
            builder: (context, update) => AlertDialog(
                    title: Text(context.l10n.text(
                        item == null ? 'Add food' : 'Edit food quantity')),
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      TextField(
                          decoration: InputDecoration(
                              prefixIcon: const Icon(Icons.search),
                              labelText: context.l10n.text('Search foods')),
                          onChanged: (value) =>
                              update(() => foodQuery = value.toLowerCase())),
                      DropdownButtonFormField<String>(
                          initialValue: foodId,
                          decoration: InputDecoration(
                              labelText: context.l10n.text('Food')),
                          items: [
                            for (final food in foods.where((row) =>
                                (row['name'] as String)
                                    .toLowerCase()
                                    .contains(foodQuery)))
                              DropdownMenuItem(
                                  value: food['id'] as String,
                                  child: Text(
                                      '${food['name']} · ${food['calories_per_100g']} kcal'))
                          ],
                          onChanged: (v) => update(() => foodId = v)),
                      TextFormField(
                          initialValue: '$grams',
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: InputDecoration(
                              labelText: context.l10n.text('Quantity (g)')),
                          onChanged: (v) => grams = double.tryParse(v) ?? 0)
                    ]),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: Text(context.l10n.text('Cancel'))),
                      FilledButton(
                          onPressed: foodId == null
                              ? null
                              : () => Navigator.pop(context, true),
                          child: Text(context.l10n.text('Save')))
                    ])));
    if (result != true || foodId == null) return;
    try {
      await _mutate(
          'food-item-${item?['id'] ?? 'new'}',
          () => _service.saveMealFood(
              id: item?['id'] as String?,
              mealId: meal['id'] as String,
              foodId: foodId!,
              grams: grams,
              order: (item?['sort_order'] as num?)?.toInt() ??
                  ((meal['diet_meal_items'] as List?)?.length ?? 0)));
    } catch (error) {
      _showError(error);
    }
  }

  void _showError(Object error) {
    if (mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.error(error))));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(
          title: Text(widget.trainee['full_name'] as String? ??
              context.l10n.text('Trainee'))),
      body: FutureBuilder<
              (List<Map<String, dynamic>>, List<Map<String, dynamic>>)>(
          future: _plans,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting)
              return const Center(child: CircularProgressIndicator());
            if (snapshot.hasError)
              return _StateMessage(
                  message: context.l10n.error(snapshot.error!),
                  action: context.l10n.text('Try again'),
                  onPressed: _refresh);
            final lists = snapshot.data!;
            return Column(children: [
              TabBar(controller: _tabs, tabs: [
                Tab(text: context.l10n.text('Workout plans')),
                Tab(text: context.l10n.text('Nutrition plans'))
              ]),
              Expanded(
                  child: TabBarView(controller: _tabs, children: [
                _planList(context, lists.$1, true),
                _planList(context, lists.$2, false)
              ]))
            ]);
          }),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _newPlan(_tabs.index == 0),
          icon: const Icon(Icons.add),
          label: Text(context.l10n.text('Create plan'))));
  Widget _planList(BuildContext context, List<Map<String, dynamic>> plans,
          bool workout) =>
      plans.isEmpty
          ? Center(child: Text(context.l10n.text('No plans yet')))
          : RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                  padding: const EdgeInsets.all(AppTheme.spacingMd),
                  children: [
                    for (final plan in plans)
                      Card(
                          child: ExpansionTile(
                              title: Text(plan['name'] as String? ?? ''),
                              subtitle: Text(context.l10n.text(
                                  plan['is_active'] == true
                                      ? 'Active'
                                      : 'Inactive')),
                              children: [
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: TextButton.icon(
                                onPressed: () => workout
                                    ? _addWorkoutDay(plan)
                                    : _addMeal(plan),
                                icon: const Icon(Icons.add),
                                label: Text(context.l10n.text(
                                    workout ? 'Add workout day' : 'Add meal')),
                              ),
                            ),
                            if (workout) ...[
                              for (final day
                                  in (plan['workout_days'] as List? ??
                                      const []))
                                Card(
                                    child: ExpansionTile(
                                  key: ValueKey('workout-day-${day['id']}'),
                                  title: Text(day['name'] as String? ??
                                      _weekday(context,
                                          (day['day_of_week'] as num).toInt())),
                                  subtitle: Text(
                                      '${(day['workout_plan_exercises'] as List? ?? const []).length} ${context.l10n.text('exercises')}'),
                                  trailing: Wrap(children: [
                                    IconButton(
                                        tooltip: context.l10n.text('Move up'),
                                        onPressed: () => _shiftOrder(
                                            plan['workout_days'] as List,
                                            (plan['workout_days'] as List)
                                                .indexOf(day),
                                            -1,
                                            (ids) =>
                                                _service.reorderWorkoutDays(
                                                    plan['id'] as String, ids)),
                                        icon: const Icon(Icons.arrow_upward)),
                                    IconButton(
                                        tooltip: context.l10n.text('Move down'),
                                        onPressed: () => _shiftOrder(
                                            plan['workout_days'] as List,
                                            (plan['workout_days'] as List)
                                                .indexOf(day),
                                            1,
                                            (ids) =>
                                                _service.reorderWorkoutDays(
                                                    plan['id'] as String, ids)),
                                        icon: const Icon(Icons.arrow_downward)),
                                    IconButton(
                                        tooltip: context.l10n.text('Edit day'),
                                        onPressed: () => _addWorkoutDay(plan,
                                            day:
                                                Map<String, dynamic>.from(day)),
                                        icon: const Icon(Icons.edit_outlined)),
                                    IconButton(
                                        tooltip:
                                            context.l10n.text('Remove day'),
                                        onPressed: () async {
                                          if (await _confirmRemove(context.l10n
                                              .text('workout day'))) {
                                            try {
                                              await _mutate(
                                                  'workout-day-${day['id']}',
                                                  () =>
                                                      _service.removeWorkoutDay(
                                                          day['id'] as String,
                                                          plan['id']
                                                              as String));
                                            } catch (error) {
                                              _showError(error);
                                            }
                                          }
                                        },
                                        icon: const Icon(Icons.delete_outline)),
                                  ]),
                                  children: [
                                    for (final exercise
                                        in (day['workout_plan_exercises'] as List? ??
                                            const []))
                                      ListTile(
                                          title: Text(exercise['exercise']
                                                  ?['name'] as String? ??
                                              ''),
                                          subtitle: Text(context.l10n.text(
                                              '{sets} sets · {reps} reps',
                                              values: {
                                                'sets': exercise['sets'],
                                                'reps': exercise['repetitions']
                                              })),
                                          onTap: () => _addWorkoutExercise(
                                              plan, Map<String, dynamic>.from(day),
                                              item: Map<String, dynamic>.from(exercise)),
                                          trailing: Wrap(children: [
                                            IconButton(
                                                tooltip: context.l10n
                                                    .text('Move up'),
                                                onPressed: () => _shiftOrder(
                                                    day['workout_plan_exercises']
                                                        as List,
                                                    (day['workout_plan_exercises']
                                                            as List)
                                                        .indexOf(exercise),
                                                    -1,
                                                    (ids) => _service
                                                        .reorderWorkoutExercises(
                                                            day['id'] as String,
                                                            ids)),
                                                icon: const Icon(
                                                    Icons.arrow_upward)),
                                            IconButton(
                                                tooltip: context.l10n
                                                    .text('Move down'),
                                                onPressed: () => _shiftOrder(
                                                    day['workout_plan_exercises']
                                                        as List,
                                                    (day['workout_plan_exercises']
                                                            as List)
                                                        .indexOf(exercise),
                                                    1,
                                                    (ids) => _service
                                                        .reorderWorkoutExercises(
                                                            day['id'] as String,
                                                            ids)),
                                                icon: const Icon(
                                                    Icons.arrow_downward)),
                                            IconButton(
                                                tooltip: context.l10n
                                                    .text('Remove exercise'),
                                                onPressed: () async {
                                                  if (await _confirmRemove(
                                                      context.l10n
                                                          .text('exercise'))) {
                                                    try {
                                                      await _mutate(
                                                          'workout-exercise-${exercise['id']}',
                                                          () => _service
                                                              .removeWorkoutExercise(
                                                                  exercise['id']
                                                                      as String,
                                                                  day['id']
                                                                      as String));
                                                    } catch (error) {
                                                      _showError(error);
                                                    }
                                                  }
                                                },
                                                icon: const Icon(
                                                    Icons.delete_outline)),
                                          ])),
                                    ListTile(
                                        leading: const Icon(Icons.add),
                                        title: Text(
                                            context.l10n.text('Add exercise')),
                                        onTap: () => _addWorkoutExercise(plan,
                                            Map<String, dynamic>.from(day))),
                                  ],
                                )),
                            ] else ...[
                              for (final meal
                                  in (plan['diet_plan_meals'] as List? ??
                                      const []))
                                Card(
                                    child: ExpansionTile(
                                  key: ValueKey('meal-${meal['id']}'),
                                  title: Text(meal['name'] as String),
                                  trailing: Wrap(children: [
                                    IconButton(
                                        tooltip: context.l10n.text('Move up'),
                                        onPressed: () => _shiftOrder(
                                            plan['diet_plan_meals'] as List,
                                            (plan['diet_plan_meals'] as List)
                                                .indexOf(meal),
                                            -1,
                                            (ids) => _service.reorderMeals(
                                                plan['id'] as String, ids)),
                                        icon: const Icon(Icons.arrow_upward)),
                                    IconButton(
                                        tooltip: context.l10n.text('Move down'),
                                        onPressed: () => _shiftOrder(
                                            plan['diet_plan_meals'] as List,
                                            (plan['diet_plan_meals'] as List)
                                                .indexOf(meal),
                                            1,
                                            (ids) => _service.reorderMeals(
                                                plan['id'] as String, ids)),
                                        icon: const Icon(Icons.arrow_downward)),
                                    IconButton(
                                        tooltip: context.l10n.text('Edit meal'),
                                        onPressed: () => _addMeal(plan,
                                            meal: Map<String, dynamic>.from(
                                                meal)),
                                        icon: const Icon(Icons.edit_outlined)),
                                    IconButton(
                                        tooltip:
                                            context.l10n.text('Remove meal'),
                                        onPressed: () async {
                                          if (await _confirmRemove(
                                              context.l10n.text('meal'))) {
                                            try {
                                              await _mutate(
                                                  'meal-${meal['id']}',
                                                  () => _service.removeMeal(
                                                      meal['id'] as String,
                                                      plan['id'] as String));
                                            } catch (error) {
                                              _showError(error);
                                            }
                                          }
                                        },
                                        icon: const Icon(Icons.delete_outline)),
                                  ]),
                                  children: [
                                    for (final item
                                        in (meal['diet_meal_items'] as List? ??
                                            const []))
                                      ListTile(
                                          title: Text(item['food']?['name']
                                                  as String? ??
                                              ''),
                                          subtitle: Text(
                                              '${item['quantity_grams']} g · ${item['food']?['calories_per_100g'] ?? '—'} kcal/100g'),
                                          onTap: () => _addFood(
                                              Map<String, dynamic>.from(meal),
                                              item: Map<String, dynamic>.from(
                                                  item)),
                                          trailing: IconButton(
                                              tooltip: context.l10n
                                                  .text('Remove food'),
                                              onPressed: () async {
                                                if (await _confirmRemove(context
                                                    .l10n
                                                    .text('food'))) {
                                                  try {
                                                    await _mutate(
                                                        'food-item-${item['id']}',
                                                        () => _service
                                                            .removeMealFood(
                                                                item['id']
                                                                    as String,
                                                                meal['id']
                                                                    as String));
                                                  } catch (error) {
                                                    _showError(error);
                                                  }
                                                }
                                              },
                                              icon: const Icon(
                                                  Icons.delete_outline))),
                                    ListTile(
                                        leading: const Icon(Icons.add),
                                        title:
                                            Text(context.l10n.text('Add food')),
                                        onTap: () => _addFood(
                                            Map<String, dynamic>.from(meal))),
                                    _mealTotals(context,
                                        Map<String, dynamic>.from(meal)),
                                  ],
                                )),
                              _dailyTotals(context, plan),
                            ],
                          ]))
                  ]));
  String _weekday(BuildContext context, int day) => context.l10n.text([
        'Sunday',
        'Monday',
        'Tuesday',
        'Wednesday',
        'Thursday',
        'Friday',
        'Saturday'
      ][day]);

  Widget _mealTotals(BuildContext context, Map<String, dynamic> meal) {
    var total = const FoodMacros(calories: 0, protein: 0, carbs: 0);
    var incomplete = false;
    for (final item in (meal['diet_meal_items'] as List? ?? const [])) {
      try {
        total += FoodMacros.forQuantity(
            Map<String, dynamic>.from(item['food'] as Map),
            (item['quantity_grams'] as num).toDouble());
      } catch (_) {
        incomplete = true;
      }
    }
    return ListTile(
        title: Text(context.l10n.text(incomplete
            ? 'Totals incomplete: missing food data'
            : 'Meal totals')),
        subtitle: Text(
            '${total.calories.toStringAsFixed(1)} kcal · ${total.protein.toStringAsFixed(1)} g ${context.l10n.text('protein')} · ${total.carbs.toStringAsFixed(1)} g ${context.l10n.text('carbohydrates')}'));
  }

  Widget _dailyTotals(BuildContext context, Map<String, dynamic> plan) {
    final meals = List<Map<String, dynamic>>.from(
        plan['diet_plan_meals'] as List? ?? const []);
    final totalsByDay = FoodMacros.totalsByWeekday(meals);
    final days = totalsByDay.keys.toList()..sort();
    if (days.isEmpty)
      return ListTile(
          title: Text(context.l10n.text('Daily totals unavailable')),
          subtitle: Text(context.l10n
              .text('Assign meals to a weekday to calculate daily totals.')));
    return Column(children: [
      for (final day in days) ...[
        Builder(builder: (context) {
          final daily = totalsByDay[day]!;
          final total = daily.total;
          return ListTile(
              title: Text(context.l10n.text('{day} totals',
                  values: {'day': _weekday(context, day)})),
              subtitle: Text(context.l10n.text(
                  daily.incomplete
                      ? 'Totals incomplete: missing food data'
                      : '{calories} kcal · {protein} g protein · {carbs} g carbohydrates',
                  values: {
                    'calories': total.calories.toStringAsFixed(1),
                    'protein': total.protein.toStringAsFixed(1),
                    'carbs': total.carbs.toStringAsFixed(1)
                  })));
        })
      ]
    ]);
  }
}

class _StateMessage extends StatelessWidget {
  const _StateMessage(
      {required this.message, required this.action, required this.onPressed});
  final String message, action;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Center(
      child: Padding(
          padding: const EdgeInsets.all(AppTheme.spacingLg),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(message, textAlign: TextAlign.center),
            TextButton(onPressed: onPressed, child: Text(action))
          ])));
}
