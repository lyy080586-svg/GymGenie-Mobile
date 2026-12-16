import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/features/trainee/data/guided_workout_local_store.dart';
import 'package:gym_genie/features/trainee/data/workout_tracking_remote.dart';

enum WorkoutOutboxOperation {
  startSession,
  logSet,
  finishSession,
}

enum WorkoutOutboxStatus {
  pending,
  failedPermanent,
}

/// Durable mutation record queued for idempotent replay against `00022` v2 RPCs.
class WorkoutOutboxEntry {
  const WorkoutOutboxEntry({
    required this.requestId,
    required this.traineeId,
    required this.sessionId,
    required this.operation,
    required this.payload,
    required this.createdAtUtc,
    this.attemptCount = 0,
    this.nextAttemptAtUtc,
    this.status = WorkoutOutboxStatus.pending,
    this.lastError,
  });

  final String requestId;
  final String traineeId;
  final String sessionId;
  final WorkoutOutboxOperation operation;
  final Map<String, dynamic> payload;
  final DateTime createdAtUtc;
  final int attemptCount;
  final DateTime? nextAttemptAtUtc;
  final WorkoutOutboxStatus status;
  final String? lastError;

  WorkoutOutboxEntry copyWith({
    int? attemptCount,
    DateTime? nextAttemptAtUtc,
    bool clearNextAttemptAt = false,
    WorkoutOutboxStatus? status,
    String? lastError,
    bool clearLastError = false,
  }) {
    return WorkoutOutboxEntry(
      requestId: requestId,
      traineeId: traineeId,
      sessionId: sessionId,
      operation: operation,
      payload: payload,
      createdAtUtc: createdAtUtc,
      attemptCount: attemptCount ?? this.attemptCount,
      nextAttemptAtUtc: clearNextAttemptAt
          ? null
          : (nextAttemptAtUtc ?? this.nextAttemptAtUtc),
      status: status ?? this.status,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
    );
  }

  Map<String, dynamic> toJson() => {
        'requestId': requestId,
        'traineeId': traineeId,
        'sessionId': sessionId,
        'operation': operation.name,
        'payload': payload,
        'createdAtUtc': createdAtUtc.toUtc().toIso8601String(),
        'attemptCount': attemptCount,
        'nextAttemptAtUtc': nextAttemptAtUtc?.toUtc().toIso8601String(),
        'status': status.name,
        'lastError': lastError,
      };

  factory WorkoutOutboxEntry.fromJson(Map<String, dynamic> json) {
    final requestId = (json['requestId'] as String? ?? '').trim();
    final traineeId = (json['traineeId'] as String? ?? '').trim();
    final sessionId = (json['sessionId'] as String? ?? '').trim();
    final opName = json['operation'] as String?;
    final op = WorkoutOutboxOperation.values
        .where((v) => v.name == opName)
        .firstOrNull;
    final createdAt = DateTime.tryParse(json['createdAtUtc'] as String? ?? '');
    if (requestId.isEmpty ||
        traineeId.isEmpty ||
        sessionId.isEmpty ||
        op == null ||
        createdAt == null) {
      throw const FormatException('Invalid WorkoutOutboxEntry');
    }
    final statusName = json['status'] as String?;
    final status = WorkoutOutboxStatus.values
            .where((v) => v.name == statusName)
            .firstOrNull ??
        WorkoutOutboxStatus.pending;
    final nextRaw = json['nextAttemptAtUtc'] as String?;
    final nextAt = nextRaw == null ? null : DateTime.tryParse(nextRaw)?.toUtc();
    final rawPayload = json['payload'];
    final payload = rawPayload is Map
        ? Map<String, dynamic>.from(rawPayload)
        : <String, dynamic>{};

    return WorkoutOutboxEntry(
      requestId: requestId,
      traineeId: traineeId,
      sessionId: sessionId,
      operation: op,
      payload: payload,
      createdAtUtc: createdAt.toUtc(),
      attemptCount: (json['attemptCount'] as num?)?.toInt() ?? 0,
      nextAttemptAtUtc: nextAt,
      status: status,
      lastError: json['lastError'] as String?,
    );
  }
}

/// Read-only view of the outbox sync state for a trainee (or specific session).
class WorkoutSyncSnapshot {
  const WorkoutSyncSnapshot({
    this.pendingCount = 0,
    this.failedCount = 0,
    this.isSyncing = false,
    this.lastError,
  });

  final int pendingCount;
  final int failedCount;
  final bool isSyncing;
  final String? lastError;

  bool get isSynced => pendingCount == 0 && failedCount == 0 && !isSyncing;
  bool get hasPermanentFailure => failedCount > 0;
  bool get hasPending => pendingCount > 0;
}

/// Durable storage contract for the workout outbox and last-used exercise weights.
abstract interface class WorkoutSyncOutboxStore {
  Future<List<WorkoutOutboxEntry>> loadQueue(String traineeId);
  Future<void> saveQueue(String traineeId, List<WorkoutOutboxEntry> entries);

  Future<Map<String, double>> loadLastWeights(String traineeId);
  Future<void> saveLastWeight(
    String traineeId,
    String exerciseId,
    double weightKg,
  );
}

class HiveWorkoutSyncOutboxStore implements WorkoutSyncOutboxStore {
  const HiveWorkoutSyncOutboxStore(this._box);

  final Box<String> _box;

  String _queueKey(String traineeId) => 'workout_sync_outbox_v1_$traineeId';
  String _weightsKey(String traineeId) => 'workout_last_weights_v1_$traineeId';

  @override
  Future<List<WorkoutOutboxEntry>> loadQueue(String traineeId) async {
    final key = _queueKey(traineeId);
    final raw = _box.get(key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        await _box.delete(key);
        return const [];
      }
      return decoded
          .map(
            (item) => WorkoutOutboxEntry.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList(growable: true);
    } on FormatException {
      await _box.delete(key);
      return const [];
    } on TypeError {
      await _box.delete(key);
      return const [];
    }
  }

  @override
  Future<void> saveQueue(
    String traineeId,
    List<WorkoutOutboxEntry> entries,
  ) async {
    final key = _queueKey(traineeId);
    if (entries.isEmpty) {
      await _box.delete(key);
      return;
    }
    await _box.put(
      key,
      jsonEncode(entries.map((e) => e.toJson()).toList(growable: false)),
    );
  }

  @override
  Future<Map<String, double>> loadLastWeights(String traineeId) async {
    final key = _weightsKey(traineeId);
    final raw = _box.get(key);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        await _box.delete(key);
        return const {};
      }
      final result = <String, double>{};
      for (final entry in decoded.entries) {
        final value = (entry.value as num?)?.toDouble();
        if (value != null && value >= 0 && value <= 1500) {
          result[entry.key.toString()] = value;
        }
      }
      return result;
    } on FormatException {
      await _box.delete(key);
      return const {};
    } on TypeError {
      await _box.delete(key);
      return const {};
    }
  }

  @override
  Future<void> saveLastWeight(
    String traineeId,
    String exerciseId,
    double weightKg,
  ) async {
    final trimmedId = exerciseId.trim();
    if (trimmedId.isEmpty || weightKg < 0 || weightKg > 1500) return;
    final current = Map<String, double>.from(await loadLastWeights(traineeId));
    current[trimmedId] = double.parse(weightKg.toStringAsFixed(2));
    await _box.put(_weightsKey(traineeId), jsonEncode(current));
  }
}

/// Coordinates durable FIFO offline queueing, exponential backoff retries,
/// single-flight flushing, and Option B last-used weight persistence.
class WorkoutSyncService {
  WorkoutSyncService({
    required WorkoutTrackingRemote remote,
    required WorkoutSyncOutboxStore store,
    required DateTime Function() clock,
  })  : _remote = remote,
        _store = store,
        _clock = clock;

  static const int kBaseBackoffSeconds = 5;
  static const int kMaxBackoffSeconds = 300;

  final WorkoutTrackingRemote _remote;
  final WorkoutSyncOutboxStore _store;
  final DateTime Function() _clock;

  final Map<String, Future<WorkoutSyncSnapshot>> _inFlight = {};
  final Set<String> _rerunRequested = {};
  final Set<String> _rerunForceDue = {};
  final Map<String, Future<void>> _queueLocks = {};

  /// Serializes local queue read-modify-write sections per trainee so
  /// concurrent [enqueue], [retryFailed], and [_drainOnce] updates never
  /// overwrite each other. Never held across remote network RPC calls.
  Future<T> _withQueueLock<T>(
    String traineeId,
    Future<T> Function() action,
  ) {
    final previous = _queueLocks[traineeId] ?? Future<void>.value();
    final completer = Completer<void>();
    final nextLock = completer.future;
    _queueLocks[traineeId] = nextLock;

    return previous.then((_) async {
      try {
        return await action();
      } finally {
        if (identical(_queueLocks[traineeId], nextLock)) {
          _queueLocks.remove(traineeId);
        }
        completer.complete();
      }
    });
  }

  /// Computes deterministic exponential backoff capped at 5 minutes.
  static Duration backoffForAttempt(int attemptCount) {
    final exponent = math.max(0, math.min(attemptCount - 1, 10));
    final seconds = math.min(
      kBaseBackoffSeconds * (1 << exponent),
      kMaxBackoffSeconds,
    );
    return Duration(seconds: seconds);
  }

  Future<void> enqueue(WorkoutOutboxEntry entry) => _withQueueLock(
        entry.traineeId,
        () async {
          final queue = List<WorkoutOutboxEntry>.from(
            await _store.loadQueue(entry.traineeId),
          );
          if (queue.any((existing) => existing.requestId == entry.requestId)) {
            return;
          }
          queue.add(entry);
          await _store.saveQueue(entry.traineeId, queue);
        },
      );

  Future<WorkoutSyncSnapshot> snapshot(
    String traineeId, {
    String? sessionId,
  }) async {
    final queue = await _store.loadQueue(traineeId);
    return _buildSnapshot(
      queue,
      isSyncing: _inFlight.containsKey(traineeId),
      sessionId: sessionId,
    );
  }

  Future<Map<String, double>> loadLastWeights(String traineeId) =>
      _store.loadLastWeights(traineeId);

  Future<void> saveLastWeight(
    String traineeId,
    String exerciseId,
    double weightKg,
  ) =>
      _store.saveLastWeight(traineeId, exerciseId, weightKg);

  /// Resets permanently failed entries for [traineeId] (or [sessionId]) to
  /// `pending` and immediately flushes due entries.
  Future<WorkoutSyncSnapshot> retryFailed(
    String traineeId, {
    String? sessionId,
  }) async {
    await _withQueueLock(traineeId, () async {
      final queue = List<WorkoutOutboxEntry>.from(
        await _store.loadQueue(traineeId),
      );
      var changed = false;
      for (var i = 0; i < queue.length; i++) {
        final entry = queue[i];
        if (sessionId != null && entry.sessionId != sessionId) continue;
        if (entry.status == WorkoutOutboxStatus.failedPermanent ||
            entry.nextAttemptAtUtc != null) {
          queue[i] = entry.copyWith(
            status: WorkoutOutboxStatus.pending,
            clearNextAttemptAt: true,
            clearLastError: true,
          );
          changed = true;
        }
      }
      if (changed) {
        await _store.saveQueue(traineeId, queue);
      }
    });
    return flush(traineeId, forceDue: true, sessionId: sessionId);
  }

  /// Drains pending entries in strict per-session FIFO order under a
  /// single-flight mutex per trainee.
  Future<WorkoutSyncSnapshot> flush(
    String traineeId, {
    bool forceDue = false,
    String? sessionId,
  }) {
    final existing = _inFlight[traineeId];
    if (existing != null) {
      _rerunRequested.add(traineeId);
      if (forceDue) _rerunForceDue.add(traineeId);
      return existing.then((_) => snapshot(traineeId, sessionId: sessionId));
    }

    final future = _runFlushLoop(traineeId, initialForceDue: forceDue);
    _inFlight[traineeId] = future;
    future.whenComplete(() {
      _inFlight.remove(traineeId);
    });
    return future.then((_) => snapshot(traineeId, sessionId: sessionId));
  }

  Future<WorkoutSyncSnapshot> _runFlushLoop(
    String traineeId, {
    required bool initialForceDue,
  }) async {
    var forceDue = initialForceDue;
    while (true) {
      _rerunRequested.remove(traineeId);
      _rerunForceDue.remove(traineeId);

      await _drainOnce(traineeId, forceDue: forceDue);

      if (!_rerunRequested.contains(traineeId)) {
        final queue = await _store.loadQueue(traineeId);
        return _buildSnapshot(queue, isSyncing: false);
      }
      forceDue = _rerunForceDue.contains(traineeId);
    }
  }

  Future<void> _drainOnce(String traineeId, {required bool forceDue}) async {
    final blockedSessions = <String>{};
    var cursor = 0;

    while (true) {
      final queue = List<WorkoutOutboxEntry>.from(
        await _store.loadQueue(traineeId),
      );
      if (cursor >= queue.length) break;

      final entry = queue[cursor];
      if (entry.status == WorkoutOutboxStatus.failedPermanent) {
        blockedSessions.add(entry.sessionId);
        cursor++;
        continue;
      }
      if (blockedSessions.contains(entry.sessionId)) {
        cursor++;
        continue;
      }

      final nowUtc = _clock().toUtc();
      if (!forceDue &&
          entry.nextAttemptAtUtc != null &&
          nowUtc.isBefore(entry.nextAttemptAtUtc!)) {
        blockedSessions.add(entry.sessionId);
        cursor++;
        continue;
      }

      try {
        await _dispatch(entry);
        await _withQueueLock(traineeId, () async {
          final latest = List<WorkoutOutboxEntry>.from(
            await _store.loadQueue(traineeId),
          );
          latest.removeWhere((item) => item.requestId == entry.requestId);
          await _store.saveQueue(traineeId, latest);
        });
      } on WorkoutTrackingRemoteException catch (error) {
        await _withQueueLock(traineeId, () async {
          final latest = List<WorkoutOutboxEntry>.from(
            await _store.loadQueue(traineeId),
          );
          final idx = latest.indexWhere(
            (item) => item.requestId == entry.requestId,
          );
          if (idx >= 0) {
            final attempts = latest[idx].attemptCount + 1;
            if (error.kind == WorkoutSyncErrorKind.permanent) {
              latest[idx] = latest[idx].copyWith(
                attemptCount: attempts,
                status: WorkoutOutboxStatus.failedPermanent,
                clearNextAttemptAt: true,
                lastError: error.message,
              );
            } else {
              final delay = backoffForAttempt(attempts);
              latest[idx] = latest[idx].copyWith(
                attemptCount: attempts,
                status: WorkoutOutboxStatus.pending,
                nextAttemptAtUtc: _clock().toUtc().add(delay),
                lastError: error.message,
              );
            }
            await _store.saveQueue(traineeId, latest);
          }
        });
        blockedSessions.add(entry.sessionId);
        cursor++;
      }
    }
  }

  Future<void> _dispatch(WorkoutOutboxEntry entry) {
    final p = entry.payload;
    return switch (entry.operation) {
      WorkoutOutboxOperation.startSession => _remote.startSession(
          sessionId: entry.sessionId,
          requestId: entry.requestId,
          workoutPlanId: p['workoutPlanId'] as String,
          workoutDayId: p['workoutDayId'] as String,
          startedAtUtc: DateTime.parse(p['startedAtUtc'] as String).toUtc(),
          abandonStale: p['abandonStale'] as bool? ?? true,
        ),
      WorkoutOutboxOperation.logSet => _remote.logSet(
          requestId: entry.requestId,
          setLogId: p['setLogId'] as String,
          sessionId: entry.sessionId,
          setNumber: (p['setNumber'] as num).toInt(),
          isCompleted: p['isCompleted'] as bool? ?? true,
          exerciseLogId: p['exerciseLogId'] as String?,
          sortOrder: (p['sortOrder'] as num?)?.toInt(),
          actualRepetitions: (p['actualRepetitions'] as num?)?.toInt(),
          weightKg: (p['weightKg'] as num?)?.toDouble(),
        ),
      WorkoutOutboxOperation.finishSession => _remote.finishSession(
          requestId: entry.requestId,
          sessionId: entry.sessionId,
          finalStatus: p['finalStatus'] as String,
          endedAtUtc: DateTime.parse(p['endedAtUtc'] as String).toUtc(),
        ),
    };
  }

  WorkoutSyncSnapshot _buildSnapshot(
    List<WorkoutOutboxEntry> queue, {
    required bool isSyncing,
    String? sessionId,
  }) {
    final filtered = sessionId == null
        ? queue
        : queue.where((e) => e.sessionId == sessionId).toList(growable: false);
    var pending = 0;
    var failed = 0;
    String? lastError;
    for (final entry in filtered) {
      if (entry.status == WorkoutOutboxStatus.failedPermanent) {
        failed++;
        lastError ??= entry.lastError;
      } else {
        pending++;
        lastError ??= entry.lastError;
      }
    }
    return WorkoutSyncSnapshot(
      pendingCount: pending,
      failedCount: failed,
      isSyncing: isSyncing,
      lastError: lastError,
    );
  }
}

/// In-memory fallback outbox store used only when Hive is not open (e.g.
/// isolated widget tests without full app bootstrap).
class InMemoryWorkoutSyncOutboxStore implements WorkoutSyncOutboxStore {
  final Map<String, List<WorkoutOutboxEntry>> _queues = {};
  final Map<String, Map<String, double>> _weights = {};

  @override
  Future<List<WorkoutOutboxEntry>> loadQueue(String traineeId) async =>
      List<WorkoutOutboxEntry>.from(_queues[traineeId] ?? const []);

  @override
  Future<void> saveQueue(
    String traineeId,
    List<WorkoutOutboxEntry> entries,
  ) async {
    if (entries.isEmpty) {
      _queues.remove(traineeId);
    } else {
      _queues[traineeId] = List<WorkoutOutboxEntry>.from(entries);
    }
  }

  @override
  Future<Map<String, double>> loadLastWeights(String traineeId) async =>
      Map<String, double>.from(_weights[traineeId] ?? const {});

  @override
  Future<void> saveLastWeight(
    String traineeId,
    String exerciseId,
    double weightKg,
  ) async {
    final trimmedId = exerciseId.trim();
    if (trimmedId.isEmpty || weightKg < 0 || weightKg > 1500) return;
    final current = _weights.putIfAbsent(traineeId, () => {});
    current[trimmedId] = double.parse(weightKg.toStringAsFixed(2));
  }
}

final workoutSyncOutboxStoreProvider = Provider<WorkoutSyncOutboxStore>((ref) {
  if (Hive.isBoxOpen(AppConstants.authBox)) {
    return HiveWorkoutSyncOutboxStore(Hive.box<String>(AppConstants.authBox));
  }
  return InMemoryWorkoutSyncOutboxStore();
});

final workoutSyncServiceProvider = Provider<WorkoutSyncService>(
  (ref) => WorkoutSyncService(
    remote: ref.watch(workoutTrackingRemoteProvider),
    store: ref.watch(workoutSyncOutboxStoreProvider),
    clock: ref.watch(guidedWorkoutClockProvider),
  ),
);
