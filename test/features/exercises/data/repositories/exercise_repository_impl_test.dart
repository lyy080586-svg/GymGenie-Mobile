/// GymGenie — ExerciseRepositoryImpl Tests
///
/// Tests the cache-first strategy:
/// 1. Cache valid → return cached data (no remote call)
/// 2. Cache invalid + online → fetch remote, save to cache, return data
/// 3. Cache invalid + online + remote fails → return stale cache
/// 4. Cache invalid + offline → return stale cache or NetworkException
///
/// Uses Arrange-Act-Assert pattern with setUp/group structure.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/features/exercises/data/models/exercise_dto.dart';
import 'package:gym_genie/features/exercises/data/repositories/exercise_repository_impl.dart';
import 'package:gym_genie/features/exercises/domain/entities/exercise.dart';
import 'package:gym_genie/features/exercises/domain/entities/pagination_params.dart';

import '../../../../helpers/mocks.dart';
import '../../../../helpers/test_fixtures.dart';

void main() {
  late MockExerciseRemoteDataSource mockRemote;
  late MockExerciseLocalDataSource mockLocal;
  late MockNetworkInfo mockNetworkInfo;
  late ExerciseRepositoryImpl repository;

  setUpAll(() {
    registerFallbackValue(<ExerciseDto>[]);
    registerFallbackValue(TestFixtures.testExerciseDto1);
  });

  setUp(() {
    mockRemote = MockExerciseRemoteDataSource();
    mockLocal = MockExerciseLocalDataSource();
    mockNetworkInfo = MockNetworkInfo();
    repository = ExerciseRepositoryImpl(
      remoteDataSource: mockRemote,
      localDataSource: mockLocal,
      networkInfo: mockNetworkInfo,
    );
  });

  const tParams = PaginationParams(page: 0);

  // ═════════════════════════════════════════════════════════════════════
  // getExercises (all exercises)
  // ═════════════════════════════════════════════════════════════════════

  group('getExercises', () {
    test(
      'should return cached data when cache is valid (no remote call)',
      () async {
        // Arrange
        when(() => mockLocal.getCachedExercises(any()))
            .thenAnswer((_) async => TestFixtures.testExerciseDtoList);

        // Act
        final result = await repository.getExercises(params: tParams);

        // Assert
        expect(result.isRight(), true);
        result.fold(
          (_) => fail('Expected Right'),
          (exercises) {
            expect(exercises, isA<List<Exercise>>());
            expect(exercises.length, 3);
            expect(exercises.first.name, 'Barbell Bench Press');
          },
        );

        verify(() => mockLocal.getCachedExercises(any())).called(1);
        verifyNever(() => mockRemote.getExercises(
              rangeStart: any(named: 'rangeStart'),
              rangeEnd: any(named: 'rangeEnd'),
            ));
      },
    );

    test(
      'should fetch from remote, cache result, and return data when cache is empty',
      () async {
        // Arrange
        when(() => mockLocal.getCachedExercises(any()))
            .thenAnswer((_) async => null);
        when(() => mockNetworkInfo.isConnected)
            .thenAnswer((_) async => true);
        when(() => mockRemote.getExercises(
              rangeStart: any(named: 'rangeStart'),
              rangeEnd: any(named: 'rangeEnd'),
            )).thenAnswer((_) async => TestFixtures.testExerciseDtoList);
        when(() => mockLocal.cacheExercises(any(), any()))
            .thenAnswer((_) async {});

        // Act
        final result = await repository.getExercises(params: tParams);

        // Assert
        expect(result.isRight(), true);
        result.fold(
          (_) => fail('Expected Right'),
          (exercises) {
            expect(exercises.length, 3);
            expect(exercises[1].name, 'Incline Dumbbell Press');
          },
        );

        // Verify remote was called and result was cached.
        verify(() => mockRemote.getExercises(
              rangeStart: tParams.rangeStart,
              rangeEnd: tParams.rangeEnd,
            )).called(1);
        verify(() => mockLocal.cacheExercises(any(), any())).called(1);
      },
    );

    test(
      'should return stale cache when remote fails and stale cache exists',
      () async {
        // Arrange — first getCachedExercises returns null (cache miss/expired),
        // subsequent calls return stale data (for the _tryStaleCache fallback).
        var callCount = 0;
        when(() => mockLocal.getCachedExercises(any()))
            .thenAnswer((_) async {
          callCount++;
          return callCount <= 1 ? null : TestFixtures.testExerciseDtoList;
        });
        when(() => mockNetworkInfo.isConnected)
            .thenAnswer((_) async => true);
        when(() => mockRemote.getExercises(
              rangeStart: any(named: 'rangeStart'),
              rangeEnd: any(named: 'rangeEnd'),
            )).thenThrow(
          const NetworkException(message: 'Connection timed out'),
        );

        // Act
        final result = await repository.getExercises(params: tParams);

        // Assert — should return stale cache, not the error.
        expect(result.isRight(), true);
        result.fold(
          (_) => fail('Expected Right with stale cache'),
          (exercises) => expect(exercises.length, 3),
        );
      },
    );

    test(
      'should return Left(NetworkException) when offline and no cache at all',
      () async {
        // Arrange
        when(() => mockLocal.getCachedExercises(any()))
            .thenAnswer((_) async => null);
        when(() => mockNetworkInfo.isConnected)
            .thenAnswer((_) async => false);

        // Act
        final result = await repository.getExercises(params: tParams);

        // Assert
        expect(result.isLeft(), true);
        result.fold(
          (failure) {
            expect(failure, isA<NetworkException>());
            expect(failure.message,
                'You are offline and no cached data is available.');
          },
          (_) => fail('Expected Left'),
        );

        // Verify remote was never called.
        verifyNever(() => mockRemote.getExercises(
              rangeStart: any(named: 'rangeStart'),
              rangeEnd: any(named: 'rangeEnd'),
            ));
      },
    );
  });

  // ═════════════════════════════════════════════════════════════════════
  // getExercisesByMuscleGroup
  // ═════════════════════════════════════════════════════════════════════

  group('getExercisesByMuscleGroup', () {
    test('should return cached data when cache is valid', () async {
      // Arrange
      when(() => mockLocal.getCachedExercises(any()))
          .thenAnswer((_) async => TestFixtures.testExerciseDtoList);

      // Act
      final result = await repository.getExercisesByMuscleGroup(
        muscleGroup: 'chest',
        params: tParams,
      );

      // Assert
      expect(result.isRight(), true);
      verifyNever(() => mockRemote.getExercisesByMuscleGroup(
            muscleGroup: any(named: 'muscleGroup'),
            rangeStart: any(named: 'rangeStart'),
            rangeEnd: any(named: 'rangeEnd'),
          ));
    });

    test('should fetch remote when cache is empty and online', () async {
      // Arrange
      when(() => mockLocal.getCachedExercises(any()))
          .thenAnswer((_) async => null);
      when(() => mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      when(() => mockRemote.getExercisesByMuscleGroup(
            muscleGroup: any(named: 'muscleGroup'),
            rangeStart: any(named: 'rangeStart'),
            rangeEnd: any(named: 'rangeEnd'),
          )).thenAnswer((_) async => [TestFixtures.testExerciseDto1]);
      when(() => mockLocal.cacheExercises(any(), any()))
          .thenAnswer((_) async {});

      // Act
      final result = await repository.getExercisesByMuscleGroup(
        muscleGroup: 'chest',
        params: tParams,
      );

      // Assert
      expect(result.isRight(), true);
      verify(() => mockRemote.getExercisesByMuscleGroup(
            muscleGroup: 'chest',
            rangeStart: tParams.rangeStart,
            rangeEnd: tParams.rangeEnd,
          )).called(1);
    });
  });

  // ═════════════════════════════════════════════════════════════════════
  // getExerciseDetail
  // ═════════════════════════════════════════════════════════════════════

  group('getExerciseDetail', () {
    test('should return cached detail when cache is valid', () async {
      // Arrange
      when(() => mockLocal.getCachedExerciseDetail(any()))
          .thenAnswer((_) async => TestFixtures.testExerciseDtoWithImages);

      // Act
      final result = await repository.getExerciseDetail(exerciseId: 'ex-1');

      // Assert
      expect(result.isRight(), true);
      result.fold(
        (_) => fail('Expected Right'),
        (exercise) {
          expect(exercise.id, 'ex-1');
          expect(exercise.images.length, 2);
        },
      );
      verifyNever(() => mockRemote.getExerciseDetail(
            exerciseId: any(named: 'exerciseId'),
          ));
    });

    test('should fetch from remote when cache is empty', () async {
      // Arrange
      when(() => mockLocal.getCachedExerciseDetail(any()))
          .thenAnswer((_) async => null);
      when(() => mockNetworkInfo.isConnected)
          .thenAnswer((_) async => true);
      when(() => mockRemote.getExerciseDetail(
            exerciseId: any(named: 'exerciseId'),
          )).thenAnswer((_) async => TestFixtures.testExerciseDtoWithImages);
      when(() => mockLocal.cacheExerciseDetail(any(), any()))
          .thenAnswer((_) async {});

      // Act
      final result = await repository.getExerciseDetail(exerciseId: 'ex-1');

      // Assert
      expect(result.isRight(), true);
      verify(() => mockRemote.getExerciseDetail(exerciseId: 'ex-1'))
          .called(1);
      verify(() => mockLocal.cacheExerciseDetail(any(), any())).called(1);
    });

    test('should return Left(NetworkException) when offline and no cache',
        () async {
      // Arrange
      when(() => mockLocal.getCachedExerciseDetail(any()))
          .thenAnswer((_) async => null);
      when(() => mockNetworkInfo.isConnected)
          .thenAnswer((_) async => false);

      // Act
      final result = await repository.getExerciseDetail(exerciseId: 'ex-1');

      // Assert
      expect(result.isLeft(), true);
      result.fold(
        (failure) => expect(failure, isA<NetworkException>()),
        (_) => fail('Expected Left'),
      );
    });
  });

  // ═════════════════════════════════════════════════════════════════════
  // invalidateCache
  // ═════════════════════════════════════════════════════════════════════

  group('invalidateCache', () {
    test('should delegate to local data source', () async {
      // Arrange
      when(() => mockLocal.clearCache()).thenAnswer((_) async {});

      // Act
      await repository.invalidateCache();

      // Assert
      verify(() => mockLocal.clearCache()).called(1);
    });
  });
}
