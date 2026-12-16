import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/features/trainee/data/guided_workout_local_store.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_engine.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_models.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/providers/guided_workout_controller.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:mocktail/mocktail.dart';

class _InMemoryGuidedStore implements GuidedWorkoutLocalStore {
  final Map<String, GuidedWorkoutState> data = {};
  int saveCalls = 0;
  int clearCalls = 0;

  @override
  Future<GuidedWorkoutState?> load(String traineeId) async => data[traineeId];

  @override
  Future<void> save(String traineeId, GuidedWorkoutState state) async {
    saveCalls++;
    data[traineeId] = state;
  }

  @override
  Future<void> clear(String traineeId) async {
    clearCalls++;
    data.remove(traineeId);
  }
}

class _MockBox extends Mock implements Box<String> {}

WorkoutPlanSelection _selection({
  String planId = 'plan-1',
  String dayId = 'day-1',
  int sets = 2,
}) =>
    WorkoutPlanSelection(
      planId: planId,
      planName: 'Strength',
      dayId: dayId,
      dayName: 'Upper Day',
      dayOfWeek: 1,
      exercises: [
        WorkoutExercisePrescription(
          planExerciseId: 'pe-1',
          exerciseId: 'ex-1',
          name: 'Bench Press',
          order: 0,
          sets: sets,
          repetitions: 10,
        ),
      ],
    );

void main() {
  group('HiveGuidedWorkoutLocalStore corrupt JSON handling', () {
    test('deletes corrupt entry and returns null', () async {
      final box = _MockBox();
      when(() => box.get('guided_workout_v1_u1')).thenReturn('{broken-json');
      when(() => box.delete('guided_workout_v1_u1')).thenAnswer((_) async {});

      final store = HiveGuidedWorkoutLocalStore(box);
      final loaded = await store.load('u1');

      expect(loaded, isNull);
      verify(() => box.delete('guided_workout_v1_u1')).called(1);
    });
  });

  group('GuidedWorkoutController lifecycle, resume, discard, and haptics', () {
    test('same-day resume restores exact position and deadline', () async {
      var now = DateTime(2026, 12, 15, 10, 0);
      final store = _InMemoryGuidedStore();
      var haptics = 0;

      final first = GuidedWorkoutController(
        store: store,
        sink: const LocalOnlyGuidedWorkoutResultSink(),
        clock: () => now,
        onRestEnded: () async => haptics++,
        traineeId: 'trainee-1',
        selection: _selection(),
      );
      await first.initialized;
      await first.completeSet();
      expect(first.state.workout!.phase, GuidedPhase.resting);
      first.dispose();

      // Reopen 30 seconds later on the same day -> resumes resting with 90s left
      now = now.add(const Duration(seconds: 30));
      final second = GuidedWorkoutController(
        store: store,
        sink: const LocalOnlyGuidedWorkoutResultSink(),
        clock: () => now,
        onRestEnded: () async => haptics++,
        traineeId: 'trainee-1',
        selection: _selection(),
      );
      await second.initialized;

      expect(second.state.status, GuidedWorkoutViewStatus.ready);
      expect(second.state.workout!.phase, GuidedPhase.resting);
      expect(
        GuidedWorkoutEngine.restRemaining(second.state.workout!, now.toUtc()),
        const Duration(seconds: 90),
      );
      expect(haptics, 0);
      second.dispose();
    });

    test('next-day stored snapshot is discarded and starts fresh', () async {
      var now = DateTime(2026, 12, 15, 22, 0);
      final store = _InMemoryGuidedStore();

      final dayOne = GuidedWorkoutController(
        store: store,
        sink: const LocalOnlyGuidedWorkoutResultSink(),
        clock: () => now,
        onRestEnded: () async {},
        traineeId: 'trainee-1',
        selection: _selection(),
      );
      await dayOne.initialized;
      await dayOne.completeSet();
      expect(dayOne.state.workout!.completedSetCount, 1);
      dayOne.dispose();

      // Next local day -> discarded and starts fresh at set 1
      now = DateTime(2026, 12, 16, 8, 0);
      final dayTwo = GuidedWorkoutController(
        store: store,
        sink: const LocalOnlyGuidedWorkoutResultSink(),
        clock: () => now,
        onRestEnded: () async {},
        traineeId: 'trainee-1',
        selection: _selection(),
      );
      await dayTwo.initialized;

      expect(store.clearCalls, 1);
      expect(dayTwo.state.status, GuidedWorkoutViewStatus.ready);
      expect(dayTwo.state.workout!.completedSetCount, 0);
      expect(dayTwo.state.workout!.localDate, '2026-12-16');
      dayTwo.dispose();
    });

    test('different same-day plan enters resumePrompt with resume/discard',
        () async {
      final now = DateTime(2026, 12, 15, 10, 0);
      final store = _InMemoryGuidedStore();

      final first = GuidedWorkoutController(
        store: store,
        sink: const LocalOnlyGuidedWorkoutResultSink(),
        clock: () => now,
        onRestEnded: () async {},
        traineeId: 'trainee-1',
        selection: _selection(planId: 'plan-A', dayId: 'day-A'),
      );
      await first.initialized;
      await first.completeSet();
      first.dispose();

      final second = GuidedWorkoutController(
        store: store,
        sink: const LocalOnlyGuidedWorkoutResultSink(),
        clock: () => now,
        onRestEnded: () async {},
        traineeId: 'trainee-1',
        selection: _selection(planId: 'plan-B', dayId: 'day-B'),
      );
      await second.initialized;

      expect(second.state.status, GuidedWorkoutViewStatus.resumePrompt);
      expect(second.state.pendingResume?.planId, 'plan-A');

      await second.discardPendingAndStartNew();
      expect(second.state.status, GuidedWorkoutViewStatus.ready);
      expect(second.state.workout!.planId, 'plan-B');
      expect(second.state.workout!.completedSetCount, 0);
      second.dispose();
    });

    test('haptic fires ONLY on natural tick expiry, never on skip or resume',
        () async {
      var now = DateTime(2026, 12, 15, 10, 0);
      final store = _InMemoryGuidedStore();
      var haptics = 0;

      final controller = GuidedWorkoutController(
        store: store,
        sink: const LocalOnlyGuidedWorkoutResultSink(),
        clock: () => now,
        onRestEnded: () async => haptics++,
        traineeId: 'trainee-1',
        selection: _selection(sets: 4),
      );
      await controller.initialized;

      // 1. Skip rest -> no vibration
      await controller.completeSet();
      await controller.skipRest();
      expect(haptics, 0);

      // 2. Background resume past deadline -> advances, NO vibration
      await controller.completeSet();
      now = now.add(const Duration(minutes: 5));
      await controller.onAppResumed();
      expect(controller.state.workout!.phase, GuidedPhase.performing);
      expect(haptics, 0);

      // 3. Natural foreground expiry via tick() -> advances AND vibrates once
      await controller.completeSet();
      now = now.add(const Duration(seconds: 120));
      final advanced = await controller.tick();
      expect(advanced, isTrue);
      expect(controller.state.workout!.phase, GuidedPhase.performing);
      expect(haptics, 1);

      // 4. Final set -> summary with notSavedBackendUnavailable
      await controller.completeSet();
      expect(controller.state.workout!.phase, GuidedPhase.summary);
      expect(
        controller.state.saveOutcome,
        GuidedWorkoutSaveOutcome.notSavedBackendUnavailable,
      );

      await controller.finish();
      expect(store.data['trainee-1'], isNull);
      controller.dispose();
    });

    test('null traineeId enters error status and all-invalid exercises enter empty',
        () async {
      final now = DateTime(2026, 12, 15, 10, 0);
      final store = _InMemoryGuidedStore();

      final unauth = GuidedWorkoutController(
        store: store,
        sink: const LocalOnlyGuidedWorkoutResultSink(),
        clock: () => now,
        onRestEnded: () async {},
        traineeId: null,
        selection: _selection(),
      );
      await unauth.initialized;
      expect(unauth.state.status, GuidedWorkoutViewStatus.error);
      unauth.dispose();

      final empty = GuidedWorkoutController(
        store: store,
        sink: const LocalOnlyGuidedWorkoutResultSink(),
        clock: () => now,
        onRestEnded: () async {},
        traineeId: 'trainee-1',
        selection: _selection(sets: 0),
      );
      await empty.initialized;
      expect(empty.state.status, GuidedWorkoutViewStatus.empty);
      empty.dispose();
    });
  });
}
