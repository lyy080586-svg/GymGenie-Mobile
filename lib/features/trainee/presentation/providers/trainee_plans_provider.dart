import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/features/trainee/data/trainee_plan_service.dart';

class TraineePlansSnapshot {
  const TraineePlansSnapshot({
    required this.workouts,
    required this.nutrition,
  });

  final List<Map<String, dynamic>> workouts;
  final List<Map<String, dynamic>> nutrition;
}

/// Loads the authenticated trainee's active workout and nutrition plans.
class TraineePlansNotifier
    extends AutoDisposeAsyncNotifier<TraineePlansSnapshot> {
  @override
  Future<TraineePlansSnapshot> build() => _fetch();

  Future<TraineePlansSnapshot> _fetch() async {
    watchSessionUserId(ref);
    final reader = ref.watch(traineePlansReaderProvider);
    final results = await Future.wait([
      reader.workoutPlans(),
      reader.nutritionPlans(),
    ]);
    return TraineePlansSnapshot(
      workouts: results[0],
      nutrition: results[1],
    );
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(_fetch);
  }
}

final traineePlansProvider = AutoDisposeAsyncNotifierProvider<
    TraineePlansNotifier, TraineePlansSnapshot>(
  TraineePlansNotifier.new,
);
