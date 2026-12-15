import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_engine.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_models.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';

WorkoutPlanSelection _fiveExerciseSelection() => const WorkoutPlanSelection(
      planId: 'plan-1',
      planName: 'Hypertrophy',
      dayId: 'day-1',
      dayName: 'Upper Push',
      dayOfWeek: 1,
      exercises: [
        WorkoutExercisePrescription(
          planExerciseId: 'pe-1',
          exerciseId: 'ex-1',
          name: 'Bench Press',
          order: 0,
          sets: 4,
          repetitions: 12,
          notes: 'Controlled tempo',
          description: 'Press cleanly.',
          imageUrl: 'https://lh3.googleusercontent.com/d/1DemoBenchPress00001',
          videoUrl: 'https://www.youtube.com/embed/dQw4w9WgXcQ?mute=1',
        ),
        WorkoutExercisePrescription(
          planExerciseId: 'pe-2',
          exerciseId: 'ex-2',
          name: 'Incline Press',
          order: 1,
          sets: 2,
          repetitions: 10,
        ),
        WorkoutExercisePrescription(
          planExerciseId: 'pe-3',
          exerciseId: 'ex-3',
          name: 'Lateral Raise',
          order: 2,
          sets: 1,
          repetitions: 15,
        ),
        WorkoutExercisePrescription(
          planExerciseId: 'pe-4',
          exerciseId: 'ex-4',
          name: 'Cable Fly',
          order: 3,
          sets: 1,
          repetitions: 12,
        ),
        WorkoutExercisePrescription(
          planExerciseId: 'pe-5',
          exerciseId: 'ex-5',
          name: 'Tricep Pushdown',
          order: 4,
          sets: 1,
          repetitions: 15,
        ),
      ],
    );

void main() {
  final startLocal = DateTime(2026, 12, 15, 10, 0);
  final startUtc = DateTime.utc(2026, 12, 15, 8, 0);

  group('GuidedWorkoutEngine progression & rest deadline', () {
    test(
        '5 exercises (first 4x12): progresses sets 1..4 -> rest -> exercise 2 set 1, and last set goes straight to summary with no rest',
        () {
      var now = startUtc;
      var state = GuidedWorkoutEngine.start(
        _fiveExerciseSelection(),
        nowUtc: now,
        nowLocal: startLocal,
      )!;

      expect(state.phase, GuidedPhase.performing);
      expect(state.currentExercise, 0);
      expect(state.runnablePosition(0), 1);
      expect(state.runnableIndices.length, 5);
      expect(state.currentSetNumber, 1);
      expect(state.exercises[0].targetReps, 12);
      expect(state.exercises[0].restSeconds, kDefaultRestSeconds);

      // Complete sets 1..4 of exercise 1
      for (var setNum = 1; setNum <= 4; setNum++) {
        expect(state.currentExercise, 0);
        expect(state.currentSetNumber, setNum);
        state = GuidedWorkoutEngine.completeSet(state, now);
        expect(state.phase, GuidedPhase.resting);
        expect(
          GuidedWorkoutEngine.restRemaining(state, now),
          const Duration(seconds: 120),
        );
        // Advance clock by 2 minutes and reconcile
        now = now.add(const Duration(seconds: 120));
        final rec = GuidedWorkoutEngine.reconcile(state, now);
        expect(rec.advanced, isTrue);
        state = rec.state;
        expect(state.phase, GuidedPhase.performing);
      }

      // Now on exercise 2 (index 1), set 1 of 2
      expect(state.currentExercise, 1);
      expect(state.runnablePosition(1), 2);
      expect(state.currentSetNumber, 1);
      expect(state.isExerciseDone(0), isTrue);

      // Complete remaining exercises (2 sets of ex 2 + 1 each of ex 3, 4, 5)
      for (var i = 0; i < 4; i++) {
        state = GuidedWorkoutEngine.completeSet(state, now);
        expect(state.phase, GuidedPhase.resting);
        state = GuidedWorkoutEngine.endRest(state);
        expect(state.phase, GuidedPhase.performing);
      }

      // Very last set of exercise 5 -> straight to summary, NO rest
      expect(state.currentExercise, 4);
      expect(state.currentSetNumber, 1);
      state = GuidedWorkoutEngine.completeSet(state, now);
      expect(state.phase, GuidedPhase.summary);
      expect(state.restDeadlineUtc, isNull);
      expect(state.endedEarly, isFalse);
      expect(state.endedAtUtc, now);
      expect(state.allDone, isTrue);
      expect(state.completedSetCount, state.totalSets);
    });

    test('rest remaining follows deadline across background clock jumps', () {
      var now = startUtc;
      var state = GuidedWorkoutEngine.start(
        _fiveExerciseSelection(),
        nowUtc: now,
        nowLocal: startLocal,
      )!;
      state = GuidedWorkoutEngine.completeSet(state, now);

      // 45 seconds later
      expect(
        GuidedWorkoutEngine.restRemaining(
          state,
          now.add(const Duration(seconds: 45)),
        ),
        const Duration(seconds: 75),
      );

      // 10 minutes in background -> remaining is 0 and reconcile advances
      final tenMinutesLater = now.add(const Duration(minutes: 10));
      expect(
        GuidedWorkoutEngine.restRemaining(state, tenMinutesLater),
        Duration.zero,
      );
      final rec = GuidedWorkoutEngine.reconcile(state, tenMinutesLater);
      expect(rec.advanced, isTrue);
      expect(rec.state.phase, GuidedPhase.performing);
      expect(rec.state.currentExercise, 0);
      expect(rec.state.currentSetNumber, 2);
    });

    test('adjustRest supports +30s, -30s, clamps at 600s, and ends rest at 0',
        () {
      var now = startUtc;
      var state = GuidedWorkoutEngine.start(
        _fiveExerciseSelection(),
        nowUtc: now,
        nowLocal: startLocal,
      )!;
      state = GuidedWorkoutEngine.completeSet(state, now);

      // +30s -> 150s
      state = GuidedWorkoutEngine.adjustRest(state, now, 30);
      expect(
        GuidedWorkoutEngine.restRemaining(state, now),
        const Duration(seconds: 150),
      );
      expect(state.restTotalSeconds, 150);

      // Pump +30s many times -> clamped at kMaxRestSeconds (600s)
      for (var i = 0; i < 20; i++) {
        state = GuidedWorkoutEngine.adjustRest(state, now, 30);
      }
      expect(
        GuidedWorkoutEngine.restRemaining(state, now),
        const Duration(seconds: kMaxRestSeconds),
      );

      // -30s -> 570s
      state = GuidedWorkoutEngine.adjustRest(state, now, -30);
      expect(
        GuidedWorkoutEngine.restRemaining(state, now),
        const Duration(seconds: 570),
      );

      // Advance so 20s remain, then -30s ends rest immediately
      now = now.add(const Duration(seconds: 550));
      expect(
        GuidedWorkoutEngine.restRemaining(state, now),
        const Duration(seconds: 20),
      );
      state = GuidedWorkoutEngine.adjustRest(state, now, -30);
      expect(state.phase, GuidedPhase.performing);
      expect(state.restDeadlineUtc, isNull);
      expect(state.currentSetNumber, 2);
    });
  });

  group('GuidedWorkoutEngine undo, jumpTo, wrap-around, and endWorkout', () {
    test('undo works during rest, during performing, and from summary', () {
      var now = startUtc;
      var state = GuidedWorkoutEngine.start(
        const WorkoutPlanSelection(
          planId: 'p1',
          planName: 'Short',
          dayId: 'd1',
          dayName: 'Day 1',
          dayOfWeek: 1,
          exercises: [
            WorkoutExercisePrescription(
              planExerciseId: 'pe-1',
              exerciseId: 'ex-1',
              name: 'Squat',
              order: 0,
              sets: 2,
              repetitions: 5,
            ),
          ],
        ),
        nowUtc: now,
        nowLocal: startLocal,
      )!;

      // Undo on empty log is a no-op
      expect(GuidedWorkoutEngine.undoLastSet(state), same(state));

      // Complete set 1 -> resting; undo restores set 1 performing
      state = GuidedWorkoutEngine.completeSet(state, now);
      expect(state.phase, GuidedPhase.resting);
      state = GuidedWorkoutEngine.undoLastSet(state);
      expect(state.phase, GuidedPhase.performing);
      expect(state.completedSets[0], 0);
      expect(state.currentSetNumber, 1);

      // Complete set 1 -> skip rest -> performing set 2; undo restores set 1
      state = GuidedWorkoutEngine.completeSet(state, now);
      state = GuidedWorkoutEngine.endRest(state);
      expect(state.currentSetNumber, 2);
      state = GuidedWorkoutEngine.undoLastSet(state);
      expect(state.phase, GuidedPhase.performing);
      expect(state.currentSetNumber, 1);

      // Complete set 1 -> skip -> complete set 2 -> summary; undo returns to set 2
      state = GuidedWorkoutEngine.completeSet(state, now);
      state = GuidedWorkoutEngine.endRest(state);
      state = GuidedWorkoutEngine.completeSet(state, now);
      expect(state.phase, GuidedPhase.summary);
      state = GuidedWorkoutEngine.undoLastSet(state);
      expect(state.phase, GuidedPhase.performing);
      expect(state.currentSetNumber, 2);
      expect(state.endedAtUtc, isNull);
      expect(state.endedEarly, isFalse);
    });

    test('jumpTo ignores done/non-runnable exercises and wraps around', () {
      const selection = WorkoutPlanSelection(
        planId: 'p1',
        planName: 'Mix',
        dayId: 'd1',
        dayName: 'Day 1',
        dayOfWeek: 1,
        exercises: [
          WorkoutExercisePrescription(
            planExerciseId: 'pe-0',
            exerciseId: 'ex-0',
            name: 'Warmup (missing sets)',
            order: 0,
            sets: 0,
            repetitions: 10,
          ),
          WorkoutExercisePrescription(
            planExerciseId: 'pe-1',
            exerciseId: 'ex-1',
            name: 'Exercise A',
            order: 1,
            sets: 1,
            repetitions: 10,
          ),
          WorkoutExercisePrescription(
            planExerciseId: 'pe-2',
            exerciseId: 'ex-2',
            name: 'Exercise B',
            order: 2,
            sets: 1,
            repetitions: 8,
          ),
        ],
      );

      var state = GuidedWorkoutEngine.start(
        selection,
        nowUtc: startUtc,
        nowLocal: startLocal,
      )!;
      // Starts on first runnable exercise (index 1), skipping sets=0 at index 0
      expect(state.currentExercise, 1);

      // Jump to non-runnable index 0 is a no-op
      expect(GuidedWorkoutEngine.jumpTo(state, 0), same(state));

      // Jump to index 2 and complete it -> rests, then wraps around to index 1!
      state = GuidedWorkoutEngine.jumpTo(state, 2);
      expect(state.currentExercise, 2);
      state = GuidedWorkoutEngine.completeSet(state, startUtc);
      expect(state.phase, GuidedPhase.resting);
      state = GuidedWorkoutEngine.endRest(state);
      expect(state.currentExercise, 1);

      // Jumping back to completed index 2 is a no-op
      expect(GuidedWorkoutEngine.jumpTo(state, 2), same(state));
    });

    test('endWorkout marks endedEarly when incomplete', () {
      var state = GuidedWorkoutEngine.start(
        _fiveExerciseSelection(),
        nowUtc: startUtc,
        nowLocal: startLocal,
      )!;
      state = GuidedWorkoutEngine.completeSet(state, startUtc);
      final endedAt = startUtc.add(const Duration(minutes: 5));
      state = GuidedWorkoutEngine.endWorkout(state, endedAt);

      expect(state.phase, GuidedPhase.summary);
      expect(state.endedEarly, isTrue);
      expect(state.endedAtUtc, endedAt);
      expect(state.restDeadlineUtc, isNull);
    });
  });

  group('GuidedWorkoutEngine missing data & JSON serialization', () {
    test('handles missing reps, empty name, all-invalid exercises, empty planId',
        () {
      // Empty planId -> null
      expect(
        GuidedWorkoutEngine.start(
          const WorkoutPlanSelection(
            planId: '',
            planName: 'X',
            dayId: 'd1',
            dayName: 'Day',
            dayOfWeek: 1,
            exercises: [
              WorkoutExercisePrescription(
                planExerciseId: 'pe-1',
                exerciseId: 'ex-1',
                name: 'Pushup',
                order: 0,
                sets: 3,
                repetitions: 10,
              ),
            ],
          ),
          nowUtc: startUtc,
          nowLocal: startLocal,
        ),
        isNull,
      );

      // All exercises with sets <= 0 -> null
      expect(
        GuidedWorkoutEngine.start(
          const WorkoutPlanSelection(
            planId: 'p1',
            planName: 'X',
            dayId: 'd1',
            dayName: 'Day',
            dayOfWeek: 1,
            exercises: [
              WorkoutExercisePrescription(
                planExerciseId: 'pe-1',
                exerciseId: 'ex-1',
                name: 'No sets',
                order: 0,
                sets: 0,
                repetitions: 10,
              ),
            ],
          ),
          nowUtc: startUtc,
          nowLocal: startLocal,
        ),
        isNull,
      );

      // reps = 0 -> targetReps is null; empty name allowed
      final state = GuidedWorkoutEngine.start(
        const WorkoutPlanSelection(
          planId: 'p1',
          planName: 'X',
          dayId: 'd1',
          dayName: 'Day',
          dayOfWeek: 1,
          exercises: [
            WorkoutExercisePrescription(
              planExerciseId: 'pe-1',
              exerciseId: 'ex-1',
              name: '   ',
              order: 0,
              sets: 2,
              repetitions: 0,
            ),
          ],
        ),
        nowUtc: startUtc,
        nowLocal: startLocal,
      )!;
      expect(state.exercises.single.name, isEmpty);
      expect(state.exercises.single.targetReps, isNull);
      expect(state.exercises.single.sets, 2);
    });

    test('JSON round-trip preserves full state and rejects corrupt payloads',
        () {
      var state = GuidedWorkoutEngine.start(
        _fiveExerciseSelection(),
        nowUtc: startUtc,
        nowLocal: startLocal,
      )!;
      state = GuidedWorkoutEngine.completeSet(state, startUtc);

      final decoded = GuidedWorkoutState.decode(state.encode());
      expect(decoded.planId, state.planId);
      expect(decoded.dayId, state.dayId);
      expect(decoded.localDate, state.localDate);
      expect(decoded.phase, GuidedPhase.resting);
      expect(decoded.restDeadlineUtc, state.restDeadlineUtc);
      expect(decoded.completedSets, state.completedSets);
      expect(decoded.log.length, 1);
      expect(decoded.exercises.length, 5);
      expect(decoded.exercises.first.imageUrl, state.exercises.first.imageUrl);
      expect(decoded.exercises.first.videoUrl, state.exercises.first.videoUrl);

      expect(
        () => GuidedWorkoutState.decode('not-json'),
        throwsFormatException,
      );
      expect(
        () => GuidedWorkoutState.decode('{"schemaVersion":999}'),
        throwsFormatException,
      );
    });

    test('isSameLocalDay compares local calendar date', () {
      final state = GuidedWorkoutEngine.start(
        _fiveExerciseSelection(),
        nowUtc: startUtc,
        nowLocal: DateTime(2026, 12, 15, 23, 55),
      )!;
      expect(
        GuidedWorkoutEngine.isSameLocalDay(
          state,
          DateTime(2026, 12, 15, 23, 59),
        ),
        isTrue,
      );
      expect(
        GuidedWorkoutEngine.isSameLocalDay(
          state,
          DateTime(2026, 12, 16, 0, 1),
        ),
        isFalse,
      );
    });
  });
}
