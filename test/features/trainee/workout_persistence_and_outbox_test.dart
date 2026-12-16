import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/trainee/data/guided_workout_local_store.dart';
import 'package:gym_genie/features/trainee/data/workout_sync_outbox.dart';
import 'package:gym_genie/features/trainee/data/workout_tracking_remote.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_engine.dart';
import 'package:gym_genie/features/trainee/domain/guided_workout/guided_workout_models.dart';
import 'package:gym_genie/features/trainee/domain/workout_session_models.dart';
import 'package:gym_genie/features/trainee/presentation/pages/guided_workout_page.dart';
import 'package:gym_genie/features/trainee/presentation/providers/guided_workout_controller.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class _InMemoryGuidedStore implements GuidedWorkoutLocalStore {
  final Map<String, String> _raw = {};

  @override
  Future<void> clear(String traineeId) async => _raw.remove(traineeId);

  @override
  Future<GuidedWorkoutState?> load(String traineeId) async {
    final encoded = _raw[traineeId];
    return encoded == null ? null : GuidedWorkoutState.decode(encoded);
  }

  @override
  Future<void> save(String traineeId, GuidedWorkoutState state) async {
    _raw[traineeId] = state.encode();
  }
}

class _InMemoryOutboxStore implements WorkoutSyncOutboxStore {
  final Map<String, List<WorkoutOutboxEntry>> queues = {};
  final Map<String, Map<String, double>> weights = {};

  @override
  Future<List<WorkoutOutboxEntry>> loadQueue(String traineeId) async =>
      List<WorkoutOutboxEntry>.from(queues[traineeId] ?? const []);

  @override
  Future<void> saveQueue(
    String traineeId,
    List<WorkoutOutboxEntry> entries,
  ) async {
    if (entries.isEmpty) {
      queues.remove(traineeId);
    } else {
      queues[traineeId] = List<WorkoutOutboxEntry>.from(entries);
    }
  }

  @override
  Future<Map<String, double>> loadLastWeights(String traineeId) async =>
      Map<String, double>.from(weights[traineeId] ?? const {});

  @override
  Future<void> saveLastWeight(
    String traineeId,
    String exerciseId,
    double weightKg,
  ) async {
    final map = weights.putIfAbsent(traineeId, () => <String, double>{});
    map[exerciseId] = double.parse(weightKg.toStringAsFixed(2));
  }
}

class _RecordedRpcCall {
  const _RecordedRpcCall(this.operation, this.params);
  final String operation;
  final Map<String, dynamic> params;
}

class _FakeWorkoutRemote implements WorkoutTrackingRemote {
  final List<_RecordedRpcCall> calls = [];
  WorkoutTrackingRemoteException? nextError;
  bool offline = false;
  Future<void> Function(String op, Map<String, dynamic> params)? onCall;

  Future<Map<String, dynamic>> _handle(
    String op,
    Map<String, dynamic> params,
  ) async {
    calls.add(_RecordedRpcCall(op, params));
    if (onCall != null) {
      await onCall!(op, params);
    }
    if (nextError != null) {
      final err = nextError!;
      nextError = null;
      throw err;
    }
    if (offline) {
      throw const WorkoutTrackingRemoteException(
        kind: WorkoutSyncErrorKind.transient,
        code: 'network_error',
        message: 'No network',
      );
    }
    return {'outcome': 'ok'};
  }

  @override
  Future<Map<String, dynamic>> startSession({
    required String sessionId,
    required String requestId,
    required String workoutPlanId,
    required String workoutDayId,
    required DateTime startedAtUtc,
    bool abandonStale = true,
  }) =>
      _handle('start_workout_session', {
        'p_session_id': sessionId,
        'p_request_id': requestId,
        'p_workout_plan_id': workoutPlanId,
        'p_workout_day_id': workoutDayId,
        'p_started_at': startedAtUtc.toUtc().toIso8601String(),
        'p_abandon_stale': abandonStale,
      });

  @override
  Future<Map<String, dynamic>> logSet({
    required String requestId,
    required String setLogId,
    required String sessionId,
    required int setNumber,
    required bool isCompleted,
    String? exerciseLogId,
    int? sortOrder,
    int? actualRepetitions,
    double? weightKg,
  }) =>
      _handle('log_workout_set', {
        'p_request_id': requestId,
        'p_set_log_id': setLogId,
        'p_session_id': sessionId,
        'p_set_number': setNumber,
        'p_is_completed': isCompleted,
        'p_exercise_log_id': exerciseLogId,
        'p_sort_order': sortOrder,
        'p_actual_repetitions': actualRepetitions,
        'p_weight_kg': weightKg,
      });

  @override
  Future<Map<String, dynamic>> finishSession({
    required String requestId,
    required String sessionId,
    required String finalStatus,
    required DateTime endedAtUtc,
  }) =>
      _handle('finish_workout_session', {
        'p_request_id': requestId,
        'p_session_id': sessionId,
        'p_final_status': finalStatus,
        'p_ended_at': endedAtUtc.toUtc().toIso8601String(),
      });
}

class _MockUser extends Mock implements sb.User {}

class _FixedAuthNotifier extends StateNotifier<AppAuthState>
    implements AuthNotifier {
  _FixedAuthNotifier(sb.User user)
      : super(AppAuthState(status: AuthStatus.authenticated, user: user));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

WorkoutPlanSelection _sampleSelection({int sets = 2}) => WorkoutPlanSelection(
      planId: 'plan-1',
      planName: 'Upper Body',
      dayId: 'day-1',
      dayName: 'Push Day',
      dayOfWeek: 1,
      exercises: [
        WorkoutExercisePrescription(
          planExerciseId: 'wpe-1',
          exerciseId: 'ex-bench',
          name: 'Bench Press',
          order: 0,
          sets: sets,
          repetitions: 12,
        ),
        const WorkoutExercisePrescription(
          planExerciseId: 'wpe-2',
          exerciseId: 'ex-fly',
          name: 'Chest Fly',
          order: 1,
          sets: 1,
          repetitions: 15,
        ),
      ],
    );

sb.User _traineeUser() {
  final user = _MockUser();
  when(() => user.id).thenReturn('trainee-1');
  return user;
}

Widget _wrapPage({
  required Widget child,
  required List<Override> overrides,
  Locale locale = const Locale('en'),
}) {
  return ProviderScope(
    overrides: overrides,
    child: MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.lightTheme,
      home: child,
    ),
  );
}

void main() {
  group('SupabaseWorkoutTrackingRemote RPC contract & error classification', () {
    test('sends exact 00022 v2 RPC names and parameter payloads', () async {
      final calls = <(String, Map<String, dynamic>)>[];
      final remote = SupabaseWorkoutTrackingRemote.forTesting((fn, params) async {
        calls.add((fn, params));
        return {'outcome': 'created', 'session': {'id': 'sess-1'}};
      });

      final startedAt = DateTime.utc(2026, 12, 16, 10, 0);
      await remote.startSession(
        sessionId: 'sess-1',
        requestId: 'req-1',
        workoutPlanId: 'plan-1',
        workoutDayId: 'day-1',
        startedAtUtc: startedAt,
      );
      await remote.logSet(
        requestId: 'req-2',
        setLogId: 'set-1',
        sessionId: 'sess-1',
        setNumber: 1,
        isCompleted: true,
        sortOrder: 0,
        actualRepetitions: 12,
        weightKg: 42.556,
      );
      await remote.finishSession(
        requestId: 'req-3',
        sessionId: 'sess-1',
        finalStatus: 'completed',
        endedAtUtc: startedAt.add(const Duration(minutes: 30)),
      );

      expect(calls.map((c) => c.$1).toList(), [
        'start_workout_session',
        'log_workout_set',
        'finish_workout_session',
      ]);
      expect(calls[0].$2, {
        'p_session_id': 'sess-1',
        'p_request_id': 'req-1',
        'p_workout_plan_id': 'plan-1',
        'p_workout_day_id': 'day-1',
        'p_started_at': '2026-12-16T10:00:00.000Z',
        'p_abandon_stale': true,
      });
      expect(calls[1].$2, {
        'p_request_id': 'req-2',
        'p_set_log_id': 'set-1',
        'p_session_id': 'sess-1',
        'p_set_number': 1,
        'p_is_completed': true,
        'p_exercise_log_id': null,
        'p_sort_order': 0,
        'p_actual_repetitions': 12,
        'p_weight_kg': 42.56,
      });
      expect(calls[2].$2, {
        'p_request_id': 'req-3',
        'p_session_id': 'sess-1',
        'p_final_status': 'completed',
        'p_ended_at': '2026-12-16T10:30:00.000Z',
      });
    });

    test('treats active_session_exists for another session ID as permanent', () async {
      final remote = SupabaseWorkoutTrackingRemote.forTesting((fn, params) async {
        return {
          'outcome': 'active_session_exists',
          'session': {'id': 'other-session-id'},
        };
      });

      await expectLater(
        remote.startSession(
          sessionId: 'sess-new',
          requestId: 'req-1',
          workoutPlanId: 'plan-1',
          workoutDayId: 'day-1',
          startedAtUtc: DateTime.utc(2026, 12, 16, 10, 0),
        ),
        throwsA(
          isA<WorkoutTrackingRemoteException>()
              .having((e) => e.kind, 'kind', WorkoutSyncErrorKind.permanent)
              .having((e) => e.code, 'code', 'active_session_exists'),
        ),
      );
    });

    test('classifies PostgrestException permanent vs transient errors', () async {
      final permanentCodes = ['22023', '42501', '28000', '23503', '23514'];
      for (final code in permanentCodes) {
        final ex = SupabaseWorkoutTrackingRemote.classifyPostgrestException(
          sb.PostgrestException(message: 'denied', code: code),
        );
        expect(ex.kind, WorkoutSyncErrorKind.permanent, reason: 'code $code');
      }

      final server503 = SupabaseWorkoutTrackingRemote.classifyPostgrestException(
        const sb.PostgrestException(message: 'upstream down', code: '503'),
      );
      expect(server503.kind, WorkoutSyncErrorKind.transient);

      final netRemote = SupabaseWorkoutTrackingRemote.forTesting((_, __) async {
        throw const SocketException('offline');
      });
      await expectLater(
        netRemote.finishSession(
          requestId: 'req-1',
          sessionId: 'sess-1',
          finalStatus: 'completed',
          endedAtUtc: DateTime.utc(2026, 12, 16),
        ),
        throwsA(
          isA<WorkoutTrackingRemoteException>().having(
            (e) => e.kind,
            'kind',
            WorkoutSyncErrorKind.transient,
          ),
        ),
      );
    });
  });

  group('WorkoutSyncService FIFO outbox, backoff, retries, and single-flight', () {
    test('drains full offline workout strictly FIFO without duplicates', () async {
      var now = DateTime.utc(2026, 12, 16, 9, 0);
      final remote = _FakeWorkoutRemote()..offline = true;
      final store = _InMemoryOutboxStore();
      final service = WorkoutSyncService(
        remote: remote,
        store: store,
        clock: () => now,
      );

      await service.enqueue(WorkoutOutboxEntry(
        requestId: 'r-start',
        traineeId: 't1',
        sessionId: 's1',
        operation: WorkoutOutboxOperation.startSession,
        payload: {
          'workoutPlanId': 'p1',
          'workoutDayId': 'd1',
          'startedAtUtc': now.toIso8601String(),
        },
        createdAtUtc: now,
      ));
      await service.enqueue(WorkoutOutboxEntry(
        requestId: 'r-set-1',
        traineeId: 't1',
        sessionId: 's1',
        operation: WorkoutOutboxOperation.logSet,
        payload: {
          'setLogId': 'sl-1',
          'setNumber': 1,
          'isCompleted': true,
          'sortOrder': 0,
          'actualRepetitions': 12,
          'weightKg': 40.0,
        },
        createdAtUtc: now,
      ));
      await service.enqueue(WorkoutOutboxEntry(
        requestId: 'r-finish',
        traineeId: 't1',
        sessionId: 's1',
        operation: WorkoutOutboxOperation.finishSession,
        payload: {
          'finalStatus': 'completed',
          'endedAtUtc': now.add(const Duration(minutes: 20)).toIso8601String(),
        },
        createdAtUtc: now,
      ));

      // Attempt while offline: head fails transiently, sets 5s backoff, halts session s1.
      final offlineSnap = await service.flush('t1');
      expect(offlineSnap.pendingCount, 3);
      expect(offlineSnap.failedCount, 0);
      expect(remote.calls.length, 1);
      expect(remote.calls.first.operation, 'start_workout_session');

      // Before backoff expires (t+3s), flush does not hit network.
      now = now.add(const Duration(seconds: 3));
      await service.flush('t1');
      expect(remote.calls.length, 1);

      // Back online after backoff (t+6s): retries start with exact same requestId, then set, then finish.
      remote.offline = false;
      now = now.add(const Duration(seconds: 3));
      final syncedSnap = await service.flush('t1');
      expect(syncedSnap.isSynced, isTrue);
      expect(remote.calls.map((c) => c.operation).toList(), [
        'start_workout_session',
        'start_workout_session',
        'log_workout_set',
        'finish_workout_session',
      ]);
      expect(remote.calls[0].params['p_request_id'], 'r-start');
      expect(remote.calls[1].params['p_request_id'], 'r-start');
      expect(await store.loadQueue('t1'), isEmpty);
    });

    test('permanent failure halts that session without blocking a newer session and recovers on retryFailed', () async {
      final now = DateTime.utc(2026, 12, 16, 9, 0);
      final remote = _FakeWorkoutRemote();
      final store = _InMemoryOutboxStore();
      final service = WorkoutSyncService(
        remote: remote,
        store: store,
        clock: () => now,
      );

      await service.enqueue(WorkoutOutboxEntry(
        requestId: 'r-s1-start',
        traineeId: 't1',
        sessionId: 's1',
        operation: WorkoutOutboxOperation.startSession,
        payload: {
          'workoutPlanId': 'p1',
          'workoutDayId': 'd1',
          'startedAtUtc': now.toIso8601String(),
        },
        createdAtUtc: now,
      ));
      await service.enqueue(WorkoutOutboxEntry(
        requestId: 'r-s1-finish',
        traineeId: 't1',
        sessionId: 's1',
        operation: WorkoutOutboxOperation.finishSession,
        payload: {
          'finalStatus': 'completed',
          'endedAtUtc': now.toIso8601String(),
        },
        createdAtUtc: now,
      ));
      await service.enqueue(WorkoutOutboxEntry(
        requestId: 'r-s2-start',
        traineeId: 't1',
        sessionId: 's2',
        operation: WorkoutOutboxOperation.startSession,
        payload: {
          'workoutPlanId': 'p2',
          'workoutDayId': 'd2',
          'startedAtUtc': now.toIso8601String(),
        },
        createdAtUtc: now,
      ));

      remote.nextError = const WorkoutTrackingRemoteException(
        kind: WorkoutSyncErrorKind.permanent,
        code: '22023',
        message: 'Plan inactive',
      );

      final snap = await service.flush('t1');
      // s1 start failed permanently -> s1 finish blocked, s2 start still flushed!
      expect(snap.failedCount, 1);
      expect(snap.pendingCount, 1);
      expect(remote.calls.map((c) => c.params['p_session_id']).toList(), [
        's1',
        's2',
      ]);

      // Manual retry recovers s1 start + s1 finish.
      final recovered = await service.retryFailed('t1');
      expect(recovered.isSynced, isTrue);
      expect(remote.calls.length, 4);
    });

    test('single-flight mutex prevents concurrent duplicate RPC calls', () async {
      final now = DateTime.utc(2026, 12, 16, 9, 0);
      final gate = Completer<void>();
      final remote = _FakeWorkoutRemote()
        ..onCall = (_, __) => gate.future;
      final store = _InMemoryOutboxStore();
      final service = WorkoutSyncService(
        remote: remote,
        store: store,
        clock: () => now,
      );

      await service.enqueue(WorkoutOutboxEntry(
        requestId: 'r-once',
        traineeId: 't1',
        sessionId: 's1',
        operation: WorkoutOutboxOperation.startSession,
        payload: {
          'workoutPlanId': 'p1',
          'workoutDayId': 'd1',
          'startedAtUtc': now.toIso8601String(),
        },
        createdAtUtc: now,
      ));

      final f1 = service.flush('t1');
      final f2 = service.flush('t1');
      gate.complete();
      await Future.wait([f1, f2]);

      expect(remote.calls.length, 1);
    });
  });

  group('GuidedWorkoutController persistence ON-by-default, delayed start, auto-save, early stop & recovery', () {
    test('default flag is ON and kill-switch OFF performs zero remote/outbox writes', () async {
      expect(kDefaultWorkoutPersistenceEnabled, isTrue);

      final now = DateTime(2026, 12, 16, 10, 0);
      final localStore = _InMemoryGuidedStore();
      final outboxStore = _InMemoryOutboxStore();
      final remote = _FakeWorkoutRemote();
      final syncService = WorkoutSyncService(
        remote: remote,
        store: outboxStore,
        clock: () => now,
      );

      final controller = GuidedWorkoutController(
        store: localStore,
        sink: const LocalOnlyGuidedWorkoutResultSink(),
        clock: () => now,
        onRestEnded: () async {},
        traineeId: 'trainee-1',
        selection: _sampleSelection(sets: 1),
        persistenceEnabled: false,
        syncService: syncService,
      );
      await controller.initialized;
      await controller.completeSet();
      await controller.skipRest();
      await controller.completeSet();

      expect(controller.state.workout!.phase, GuidedPhase.summary);
      expect(remote.calls, isEmpty);
      expect(outboxStore.queues, isEmpty);
      expect(outboxStore.weights, isEmpty);
    });

    test('flag ON: delayed start (0 sets = 0 writes), Option B edits, active Undo, auto-save on last set, and post-save immutability', () async {
      final now = DateTime(2026, 12, 16, 10, 0);
      var idSeq = 0;
      String nextId() => 'uuid-${++idSeq}';

      final localStore = _InMemoryGuidedStore();
      final outboxStore = _InMemoryOutboxStore();
      await outboxStore.saveLastWeight('trainee-1', 'ex-bench', 60.0);
      final remote = _FakeWorkoutRemote();
      final syncService = WorkoutSyncService(
        remote: remote,
        store: outboxStore,
        clock: () => now,
      );

      final controller = GuidedWorkoutController(
        store: localStore,
        sink: const LocalOnlyGuidedWorkoutResultSink(),
        clock: () => now,
        onRestEnded: () async {},
        traineeId: 'trainee-1',
        selection: _sampleSelection(sets: 1),
        persistenceEnabled: true,
        syncService: syncService,
        uuidGenerator: nextId,
      );
      await controller.initialized;
      await controller.flushPendingSync();

      // Zero-set rule: start_workout_session is NOT sent until Set 1 is completed.
      expect(controller.state.workout!.sessionId, isNotNull);
      expect(controller.state.workout!.hasServerSessionStarted, isFalse);
      expect(remote.calls, isEmpty);

      // Pre-filled from target (12) and last-used weight (60 kg).
      expect(controller.state.draftReps, 12);
      expect(controller.state.draftWeightKg, 60.0);

      // 1-tap Complete set 1 -> enqueues start_workout_session THEN log_workout_set.
      await controller.completeSet();
      await controller.flushPendingSync();
      expect(controller.state.workout!.hasServerSessionStarted, isTrue);
      expect(
        remote.calls.map((c) => c.operation).toList(),
        ['start_workout_session', 'log_workout_set'],
      );

      // Active Undo while resting sends log_workout_set(is_completed: false).
      await controller.undo();
      await controller.flushPendingSync();
      expect(controller.state.workout!.phase, GuidedPhase.performing);
      expect(remote.calls.last.operation, 'log_workout_set');
      expect(remote.calls.last.params['p_is_completed'], isFalse);

      // Re-complete Exercise 1 and advance to Exercise 2.
      await controller.completeSet();
      await controller.skipRest();

      // Exercise 2: quick-edit reps to 14 and weight to 22.5 kg.
      expect(controller.state.draftReps, 15);
      expect(controller.state.draftWeightKg, isNull);
      controller.setDraftReps(14);
      controller.setDraftWeight(22.5);
      await controller.completeSet();
      await controller.flushPendingSync();

      // Completing the last set auto-finalizes & saves status 'completed'!
      expect(controller.state.workout!.phase, GuidedPhase.summary);
      expect(controller.state.workout!.isFinalized, isTrue);
      expect(controller.state.workout!.canUndo, isFalse);
      expect(controller.state.syncSnapshot.isSynced, isTrue);
      expect(
        (await outboxStore.loadLastWeights('trainee-1'))['ex-fly'],
        22.5,
      );

      final finishCall = remote.calls.last;
      expect(finishCall.operation, 'finish_workout_session');
      expect(finishCall.params['p_final_status'], 'completed');

      // Undo after finalized save is a no-op (state + remote unchanged).
      final callCountAfterSave = remote.calls.length;
      await controller.undo();
      expect(controller.state.workout!.phase, GuidedPhase.summary);
      expect(controller.state.workout!.isFinalized, isTrue);
      expect(remote.calls.length, callCountAfterSave);
    });

    test('early stop with 0 sets creates zero server rows; >= 1 set saves abandoned', () async {
      final now = DateTime(2026, 12, 16, 10, 0);
      final localStore = _InMemoryGuidedStore();
      final outboxStore = _InMemoryOutboxStore();
      final remote = _FakeWorkoutRemote();
      final syncService = WorkoutSyncService(
        remote: remote,
        store: outboxStore,
        clock: () => now,
      );

      // Case 1: 0 sets completed -> endWorkout returns true (pop) and writes nothing.
      final c0 = GuidedWorkoutController(
        store: localStore,
        sink: const LocalOnlyGuidedWorkoutResultSink(),
        clock: () => now,
        onRestEnded: () async {},
        traineeId: 'trainee-1',
        selection: _sampleSelection(sets: 2),
        persistenceEnabled: true,
        syncService: syncService,
      );
      await c0.initialized;
      final poppedEmpty = await c0.endWorkout();
      await c0.flushPendingSync();
      expect(poppedEmpty, isTrue);
      expect(remote.calls, isEmpty);
      expect(await localStore.load('trainee-1'), isNull);

      // Case 2: 1 set completed -> endWorkout saves 'abandoned' and shows partial summary.
      final c1 = GuidedWorkoutController(
        store: localStore,
        sink: const LocalOnlyGuidedWorkoutResultSink(),
        clock: () => now,
        onRestEnded: () async {},
        traineeId: 'trainee-1',
        selection: _sampleSelection(sets: 2),
        persistenceEnabled: true,
        syncService: syncService,
      );
      await c1.initialized;
      await c1.completeSet();
      final poppedPartial = await c1.endWorkout();
      await c1.flushPendingSync();
      expect(poppedPartial, isFalse);
      expect(c1.state.workout!.endedEarly, isTrue);
      expect(c1.state.workout!.isFinalized, isTrue);
      expect(remote.calls.last.operation, 'finish_workout_session');
      expect(remote.calls.last.params['p_final_status'], 'abandoned');
    });

    test('app-kill recovery marks leftover in_progress session abandoned at last set time and offers start fresh', () async {
      final start = DateTime.utc(2026, 12, 16, 9, 0);
      final lastSetAt = DateTime.utc(2026, 12, 16, 9, 12);
      final reopenAt = DateTime.utc(2026, 12, 16, 11, 0);

      final localStore = _InMemoryGuidedStore();
      final outboxStore = _InMemoryOutboxStore();
      final remote = _FakeWorkoutRemote();
      final syncService = WorkoutSyncService(
        remote: remote,
        store: outboxStore,
        clock: () => reopenAt,
      );

      // Simulate a killed in_progress session saved in Hive with 1 completed set.
      var killed = GuidedWorkoutEngine.start(
        _sampleSelection(sets: 2),
        nowUtc: start,
        nowLocal: start.toLocal(),
        sessionId: 'sess-killed-1',
      )!;
      killed = GuidedWorkoutEngine.completeSet(
        killed,
        lastSetAt,
        actualReps: 12,
        setLogId: 'set-killed-1',
      ).copyWith(hasServerSessionStarted: true);
      await localStore.save('trainee-1', killed);

      final controller = GuidedWorkoutController(
        store: localStore,
        sink: const LocalOnlyGuidedWorkoutResultSink(),
        clock: () => reopenAt,
        onRestEnded: () async {},
        traineeId: 'trainee-1',
        selection: _sampleSelection(sets: 2),
        persistenceEnabled: true,
        syncService: syncService,
      );
      await controller.initialized;
      await controller.flushPendingSync(forceDue: true);

      // Recovered as abandoned with ended_at == lastSetAt, and prompts to start fresh.
      expect(controller.state.status, GuidedWorkoutViewStatus.resumePrompt);
      expect(controller.state.pendingResume?.recoveredFromKill, isTrue);
      final finishCall = remote.calls.firstWhere(
        (c) => c.operation == 'finish_workout_session',
      );
      expect(finishCall.params['p_session_id'], 'sess-killed-1');
      expect(finishCall.params['p_final_status'], 'abandoned');
      expect(finishCall.params['p_ended_at'], lastSetAt.toIso8601String());

      // Starting fresh clears old snapshot and creates a brand-new session UUID.
      await controller.startFreshAfterRecovery();
      expect(controller.state.status, GuidedWorkoutViewStatus.ready);
      expect(controller.state.workout!.sessionId, isNot('sess-killed-1'));
      expect(controller.state.workout!.completedSetCount, 0);
    });

    test('engine undoLastSet is a no-op when isFinalized is true', () {
      final now = DateTime.utc(2026, 12, 16, 10, 0);
      var s = GuidedWorkoutEngine.start(
        _sampleSelection(sets: 1),
        nowUtc: now,
        nowLocal: now,
        sessionId: 'sess-1',
      )!;
      s = GuidedWorkoutEngine.completeSet(s, now, actualReps: 12);
      s = GuidedWorkoutEngine.endRest(s);
      s = GuidedWorkoutEngine.completeSet(s, now, actualReps: 15);
      expect(s.canUndo, isTrue);

      final finalized = GuidedWorkoutEngine.finalize(s, now);
      expect(finalized.isFinalized, isTrue);
      expect(finalized.canUndo, isFalse);
      expect(identical(GuidedWorkoutEngine.undoLastSet(finalized), finalized), isTrue);
    });
  });

  group('GuidedWorkoutPage widget integration (Option B, Auto-save, Offline, Retry)', () {
    testWidgets('Kill switch OFF hides Option B chips and shows local-only unsaved notice', (tester) async {
      final now = DateTime(2026, 12, 16, 10, 0);
      final localStore = _InMemoryGuidedStore();
      await tester.pumpWidget(_wrapPage(
        overrides: [
          authNotifierProvider.overrideWith((_) => _FixedAuthNotifier(_traineeUser())),
          workoutPersistenceEnabledProvider.overrideWithValue(false),
          guidedWorkoutLocalStoreProvider.overrideWithValue(localStore),
          guidedWorkoutClockProvider.overrideWithValue(() => now),
          restEndedFeedbackProvider.overrideWithValue(() async {}),
        ],
        child: GuidedWorkoutPage(selection: _sampleSelection(sets: 1)),
      ));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('guided-edit-reps-button')), findsNothing);
      expect(find.byKey(const ValueKey('guided-edit-weight-button')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('guided-complete-set-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('guided-skip-rest-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('guided-complete-set-button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('guided-summary-not-saved-banner')), findsOneWidget);
      expect(find.byKey(const ValueKey('guided-summary-save-button')), findsNothing);
    });

    testWidgets('Flag ON: Option B quick edit (Arabic digits), auto-save on finish, offline banner & retry sync', (tester) async {
      final now = DateTime(2026, 12, 16, 10, 0);
      final localStore = _InMemoryGuidedStore();
      final outboxStore = _InMemoryOutboxStore();
      final remote = _FakeWorkoutRemote()..offline = true;
      final syncService = WorkoutSyncService(
        remote: remote,
        store: outboxStore,
        clock: () => now,
      );

      await tester.pumpWidget(_wrapPage(
        overrides: [
          authNotifierProvider.overrideWith((_) => _FixedAuthNotifier(_traineeUser())),
          guidedWorkoutLocalStoreProvider.overrideWithValue(localStore),
          guidedWorkoutClockProvider.overrideWithValue(() => now),
          restEndedFeedbackProvider.overrideWithValue(() async {}),
          workoutPersistenceEnabledProvider.overrideWithValue(true),
          workoutSyncServiceProvider.overrideWithValue(syncService),
        ],
        child: GuidedWorkoutPage(selection: _sampleSelection(sets: 1)),
      ));
      await tester.pumpAndSettle();

      // Edit reps & weight using Arabic-Indic numerals in Option B bottom sheet.
      await tester.tap(find.byKey(const ValueKey('guided-edit-weight-button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('guided-optionb-reps-field')),
        '١٠',
      );
      await tester.enterText(
        find.byKey(const ValueKey('guided-optionb-weight-field')),
        '٤٢٫٥',
      );
      await tester.tap(find.byKey(const ValueKey('guided-optionb-apply-button')));
      await tester.pumpAndSettle();

      expect(find.text('Reps: 10'), findsOneWidget);
      expect(find.text('Weight: 42.5 kg'), findsOneWidget);

      // Complete both exercises while offline -> auto-finalizes & shows offline banner + Retry sync.
      await tester.tap(find.byKey(const ValueKey('guided-complete-set-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('guided-skip-rest-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('guided-complete-set-button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('guided-summary-not-saved-banner')), findsNothing);
      expect(find.byKey(const ValueKey('guided-undo-button')), findsNothing);
      expect(find.byKey(const ValueKey('guided-summary-offline-banner')), findsOneWidget);
      expect(find.byKey(const ValueKey('guided-summary-retry-sync-button')), findsOneWidget);

      // Go back online and tap Retry sync -> drains outbox and shows Saved banner.
      remote.offline = false;
      await tester.tap(find.byKey(const ValueKey('guided-summary-retry-sync-button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('guided-summary-saved-banner')), findsOneWidget);
      expect(find.byKey(const ValueKey('guided-summary-retry-sync-button')), findsNothing);
      expect(
        remote.calls
            .where((c) => c.operation == 'log_workout_set')
            .first
            .params['p_actual_repetitions'],
        10,
      );
      expect(
        remote.calls
            .where((c) => c.operation == 'log_workout_set')
            .first
            .params['p_weight_kg'],
        42.5,
      );
    });
  });
}
