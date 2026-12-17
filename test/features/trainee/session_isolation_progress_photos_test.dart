import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import 'package:gym_genie/core/auth/auth_providers.dart';
import 'package:gym_genie/core/auth/session_cleanup.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/services/auth_service.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/features/home/presentation/widgets/role_app_shell.dart';
import 'package:gym_genie/features/trainee/data/trainee_progress_photos_repository.dart';
import 'package:gym_genie/features/trainee/data/workout_consistency_service.dart';
import 'package:gym_genie/features/trainee/domain/progress_photo_models.dart';
import 'package:gym_genie/features/trainee/domain/workout_consistency_models.dart';
import 'package:gym_genie/features/trainee/presentation/pages/trainee_progress_page.dart';
import 'package:gym_genie/features/trainee/presentation/providers/trainee_progress_photos_controller.dart';
import 'package:gym_genie/features/trainer/data/trainer_monitoring_repository.dart';
import 'package:gym_genie/l10n/app_localizations.dart';

class _MockAuthService extends Mock implements AuthService {}

class _MockUser extends Mock implements sb.User {}

class _MockSession extends Mock implements sb.Session {}

class _SpyImageCacheCleaner implements SessionImageCacheCleaner {
  int clearCalls = 0;

  @override
  Future<void> clearAll() async {
    clearCalls++;
  }
}

class _PerUserFakeProgressPhotosRepository
    implements TraineeProgressPhotosRepository {
  _PerUserFakeProgressPhotosRepository(this._userId, this._store);

  final String _userId;
  final Map<String, TraineeProgressPhotosSnapshot> _store;

  @override
  bool get isConfigured => true;

  @override
  Future<TraineeProgressPhotosSnapshot> loadPhotos() async {
    return _store[_userId] ?? TraineeProgressPhotosSnapshot.empty;
  }

  @override
  Future<TraineeProgressPhotosSnapshot> uploadPhoto(
    PickedProgressImage image,
  ) async {
    return loadPhotos();
  }
}

final Uint8List _samplePngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

sb.User _makeUser(String id) {
  final user = _MockUser();
  when(() => user.id).thenReturn(id);
  when(() => user.email).thenReturn('$id@gym.test');
  when(() => user.isAnonymous).thenReturn(false);
  when(() => user.appMetadata).thenReturn(const {});
  when(() => user.userMetadata).thenReturn(const {});
  return user;
}

sb.Session _makeSession(sb.User user) {
  final session = _MockSession();
  when(() => session.user).thenReturn(user);
  return session;
}

void main() {
  late StreamController<sb.AuthState> authStream;
  late _MockAuthService authService;
  late _SpyImageCacheCleaner cacheCleaner;

  late sb.User traineeA;
  late sb.Session sessionA;
  late sb.User traineeB;
  late sb.Session sessionB;
  late Map<String, TraineeProgressPhotosSnapshot> photoStore;

  setUp(() {
    authStream = StreamController<sb.AuthState>.broadcast();
    authService = _MockAuthService();
    cacheCleaner = _SpyImageCacheCleaner();

    traineeA = _makeUser('trainee-a');
    sessionA = _makeSession(traineeA);
    traineeB = _makeUser('trainee-b');
    sessionB = _makeSession(traineeB);

    photoStore = {
      'trainee-a': TraineeProgressPhotosSnapshot(
        before: TraineeProgressPhoto(
          id: 'photo-a-1',
          traineeId: 'trainee-a',
          storagePath: 'trainee-a/uuid-a-1.jpg',
          slot: ProgressPhotoSlot.before,
          takenAt: DateTime.utc(2026, 12, 10),
          createdAt: DateTime.utc(2026, 12, 10),
          signedUrl: 'https://example.test/signed/trainee-a-before',
        ),
      ),
      'trainee-b': TraineeProgressPhotosSnapshot.empty,
    };

    when(() => authService.currentUser).thenReturn(traineeA);
    when(() => authService.currentSession).thenReturn(sessionA);
    when(() => authService.authStateChanges)
        .thenAnswer((_) => authStream.stream);
    when(() => authService.signOut()).thenAnswer((_) async {
      when(() => authService.currentUser).thenReturn(null);
      when(() => authService.currentSession).thenReturn(null);
      authStream.add(const sb.AuthState(sb.AuthChangeEvent.signedOut, null));
      return const ApiSuccess(null);
    });
    when(
      () => authService.signIn(
        email: 'trainee-b@gym.test',
        password: 'Password123',
      ),
    ).thenAnswer((_) async {
      when(() => authService.currentUser).thenReturn(traineeB);
      when(() => authService.currentSession).thenReturn(sessionB);
      authStream.add(sb.AuthState(sb.AuthChangeEvent.signedIn, sessionB));
      return ApiSuccess(traineeB);
    });
  });

  tearDown(() async {
    await authStream.close();
  });

  List<Override> buildOverrides() => [
        authServiceProvider.overrideWithValue(authService),
        sessionImageCacheCleanerProvider.overrideWithValue(cacheCleaner),
        traineeProgressPhotosRepositoryProvider.overrideWith((ref) {
          final uid = watchSessionUserId(ref);
          final status = watchSessionAuthStatus(ref);
          if (status == AuthStatus.unauthenticated || uid == null) {
            return const UninitializedTraineeProgressPhotosRepository();
          }
          return _PerUserFakeProgressPhotosRepository(uid, photoStore);
        }),
      ];

  test(
      'Trainee A loads photos, signs out, Trainee B signs in: B never sees A snapshot and caches are cleared',
      () async {
    final container = ProviderContainer(overrides: buildOverrides());
    addTearDown(container.dispose);

    // Keep controller subscribed across sign-out/sign-in (mirrors mounted tab).
    final seenStates = <TraineeProgressPhotosState>[];
    final sub = container.listen(
      traineeProgressPhotosControllerProvider,
      (_, next) => seenStates.add(next),
      fireImmediately: true,
    );
    addTearDown(sub.close);

    // Allow Trainee A's initial load() microtask to complete.
    await Future<void>.delayed(Duration.zero);
    final stateA = container.read(traineeProgressPhotosControllerProvider);
    expect(stateA.isConfigured, isTrue);
    expect(stateA.snapshot.before?.traineeId, 'trainee-a');
    expect(stateA.snapshot.before?.storagePath, 'trainee-a/uuid-a-1.jpg');

    // Also mutate other user-scoped state providers to verify reset on logout.
    container.read(selectedTrainerTraineeIdProvider.notifier).state =
        'trainee-a';
    container.read(ownerPeopleSegmentProvider.notifier).state = 'trainer';
    container.read(consistencyPeriodProvider.notifier).state =
        ConsistencyPeriod.month;

    // Trainee A signs out.
    seenStates.clear();
    await container.read(authNotifierProvider.notifier).signOut();
    await Future<void>.delayed(Duration.zero);

    expect(cacheCleaner.clearCalls, greaterThanOrEqualTo(1));
    final signedOutState =
        container.read(traineeProgressPhotosControllerProvider);
    expect(signedOutState.isConfigured, isFalse);
    expect(signedOutState.snapshot.isEmpty, isTrue);
    expect(container.read(selectedTrainerTraineeIdProvider), isNull);
    expect(container.read(ownerPeopleSegmentProvider), 'trainee');
    expect(
      container.read(consistencyPeriodProvider),
      ConsistencyPeriod.week,
    );

    // Trainee B signs in without any manual refresh.
    seenStates.clear();
    await container.read(authNotifierProvider.notifier).signIn(
          email: 'trainee-b@gym.test',
          password: 'Password123',
        );
    await Future<void>.delayed(Duration.zero);

    final stateB = container.read(traineeProgressPhotosControllerProvider);
    expect(stateB.isConfigured, isTrue);
    expect(stateB.snapshot.isEmpty, isTrue);
    expect(stateB.snapshot.before, isNull);
    expect(stateB.snapshot.after, isNull);

    // Assert Trainee A's photo NEVER appeared in any intermediate state for B.
    for (final s in seenStates) {
      expect(s.snapshot.before?.traineeId, isNot('trainee-a'));
      expect(s.snapshot.after?.traineeId, isNot('trainee-a'));
    }
  });

  test(
      'Session expiry or server revocation clears caches and purges Trainee A photos without signOut() tap',
      () async {
    final container = ProviderContainer(overrides: buildOverrides());
    addTearDown(container.dispose);

    final sub = container.listen(
      traineeProgressPhotosControllerProvider,
      (_, __) {},
      fireImmediately: true,
    );
    addTearDown(sub.close);

    await Future<void>.delayed(Duration.zero);
    expect(
      container.read(traineeProgressPhotosControllerProvider).snapshot.before
          ?.traineeId,
      'trainee-a',
    );

    // Simulate external session expiry / revocation on authStateChanges stream.
    when(() => authService.currentUser).thenReturn(null);
    when(() => authService.currentSession).thenReturn(null);
    authStream.add(const sb.AuthState(sb.AuthChangeEvent.signedOut, null));
    await Future<void>.delayed(Duration.zero);

    expect(cacheCleaner.clearCalls, greaterThanOrEqualTo(1));
    final postExpiry = container.read(traineeProgressPhotosControllerProvider);
    expect(postExpiry.isConfigured, isFalse);
    expect(postExpiry.snapshot.isEmpty, isTrue);
  });

  testWidgets(
      'TraineeProgressPage scopes cache keys to viewer and never shows Trainee A photo after switching to Trainee B',
      (tester) async {
    final observedCacheKeys = <String>[];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...buildOverrides(),
          progressPhotoImageProviderOverrideProvider.overrideWithValue(
            (signedUrl, cacheKey) {
              observedCacheKeys.add(cacheKey);
              return MemoryImage(_samplePngBytes);
            },
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightThemeFor(const Locale('en')),
          locale: const Locale('en'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Scaffold(
            body: TraineeProgressPage(nowOverride: DateTime(2026, 12, 17)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Trainee A sees their photo and cache key includes Trainee A's viewer ID.
    expect(find.byKey(const ValueKey('progress-slot-before')), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.byIcon(Icons.photo_camera_outlined), findsOneWidget);
    expect(observedCacheKeys, isNotEmpty);
    expect(
      observedCacheKeys.last,
      traineeProgressPhotoCacheKey(
        viewerId: 'trainee-a',
        photoId: 'photo-a-1',
        storagePath: 'trainee-a/uuid-a-1.jpg',
      ),
    );

    // Sign out A, sign in B without tapping Refresh.
    final element = tester.element(find.byType(TraineeProgressPage));
    final container = ProviderScope.containerOf(element);
    await container.read(authNotifierProvider.notifier).signOut();
    await tester.pumpAndSettle();

    await container.read(authNotifierProvider.notifier).signIn(
          email: 'trainee-b@gym.test',
          password: 'Password123',
        );
    await tester.pumpAndSettle();

    // Trainee B has no photos: 0 Image widgets and both slots show empty placeholders.
    expect(find.byType(Image), findsNothing);
    expect(find.byIcon(Icons.photo_camera_outlined), findsNWidgets(2));
    expect(cacheCleaner.clearCalls, greaterThanOrEqualTo(1));
  });

  test('viewer-scoped cache key helpers isolate trainee and trainer keys', () {
    final keyA = traineeProgressPhotoCacheKey(
      viewerId: 'trainee-a',
      photoId: 'p-1',
      storagePath: 'trainee-a/p-1.jpg',
    );
    final keyB = traineeProgressPhotoCacheKey(
      viewerId: 'trainee-b',
      photoId: 'p-1',
      storagePath: 'trainee-a/p-1.jpg',
    );
    final trainerKey1 = trainerProgressPhotoCacheKey(
      viewerId: 'trainer-1',
      photoId: 'p-1',
      storagePath: 'trainee-a/p-1.jpg',
    );
    final trainerKey2 = trainerProgressPhotoCacheKey(
      viewerId: 'trainer-2',
      photoId: 'p-1',
      storagePath: 'trainee-a/p-1.jpg',
    );

    expect(keyA, 'trainee-progress-trainee-a-p-1-trainee-a/p-1.jpg');
    expect(keyA, isNot(equals(keyB)));
    expect(trainerKey1, 'trainer-progress-trainer-1-p-1-trainee-a/p-1.jpg');
    expect(trainerKey1, isNot(equals(trainerKey2)));
  });
}
