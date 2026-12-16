import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/design_system/design_system.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/pages/guided_workout_page.dart';
import 'package:gym_genie/features/trainee/presentation/providers/guided_workout_controller.dart';
import 'package:gym_genie/features/trainee/presentation/providers/trainee_plans_provider.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/exercise_media_widgets.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/trainee_home_tab.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/trainee_nutrition_tab.dart';
import 'package:gym_genie/features/trainee/presentation/widgets/trainee_workout_tab.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

/// Trainee tab entry point coordinating Home (0), Workout (1), and Nutrition (2)
/// via [traineePlansProvider] with full loading, empty, error, offline, and
/// success states.
class TraineeFoundationPage extends ConsumerWidget {
  const TraineeFoundationPage({
    required this.section,
    super.key,
    this.nowOverride,
  });

  final int section; // 0 home, 1 workout, 2 nutrition
  final DateTime? nowOverride;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Trigger one-shot background recovery & offline outbox flush for any
    // workout session interrupted by an app kill.
    ref.watch(workoutStartupRecoveryProvider);
    final plansAsync = ref.watch(traineePlansProvider);
    final tokens = context.tokens;
    final l10n = context.l10n;

    Future<void> refresh() => ref.read(traineePlansProvider.notifier).refresh();

    void openWorkout(WorkoutPlanSelection selection) {
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (_) => GuidedWorkoutPage(selection: selection),
        ),
      );
    }

    void openExercise(WorkoutExercisePrescription prescription) {
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (_) => TraineeExerciseDetailPage(prescription: prescription),
        ),
      );
    }

    return plansAsync.when(
      loading: () => const GgSkeletonList(showSpinner: true, itemCount: 3),
      error: (error, _) => Center(
        child: SingleChildScrollView(
          padding: EdgeInsetsDirectional.all(tokens.spacingMd),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: isLikelyOfflineError(error)
                ? GgOfflineState(
                    title: l10n.text('Plans could not be loaded.'),
                    actionLabel: l10n.text('Retry'),
                    onRetry: refresh,
                  )
                : GgErrorState(
                    title: l10n.text('Plans could not be loaded.'),
                    message: l10n.text('Please try again in a moment.'),
                    actionLabel: l10n.text('Retry'),
                    onRetry: refresh,
                  ),
          ),
        ),
      ),
      data: (snapshot) => switch (section) {
        1 => TraineeWorkoutTab(
            plans: snapshot.workouts,
            nowOverride: nowOverride,
            onRefresh: refresh,
            onOpenWorkout: openWorkout,
            onOpenExercise: openExercise,
          ),
        2 => TraineeNutritionTab(
            plans: snapshot.nutrition,
            nowOverride: nowOverride,
            onRefresh: refresh,
          ),
        _ => TraineeHomeTab(
            workouts: snapshot.workouts,
            nutrition: snapshot.nutrition,
            nowOverride: nowOverride,
            onRefresh: refresh,
            onOpenWorkout: openWorkout,
            onOpenExercise: openExercise,
          ),
      },
    );
  }
}
