/// GymGenie — ExerciseListController Tests
///
/// Tests state transitions:
/// 1. Initial load → loading → data
/// 2. Initial load → loading → error
/// 3. Load next page → loadingMore → append data
/// 4. Refresh → resets and reloads
/// 5. Guards against duplicate loads
library;

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/features/exercises/domain/entities/exercise.dart';
import 'package:gym_genie/features/exercises/domain/entities/pagination_params.dart';
import 'package:gym_genie/features/exercises/domain/usecases/get_exercises_by_muscle_group_usecase.dart';
import 'package:gym_genie/features/exercises/presentation/providers/exercise_list_controller.dart';

import '../../../../helpers/mocks.dart';
import '../../../../helpers/test_fixtures.dart';

void main() {
  late MockGetAllExercisesUseCase mockGetAll;
  late MockGetExercisesByMuscleGroupUseCase mockGetByGroup;
  late ExerciseListController controller;

  // Register fallback values for mocktail matchers.
  setUpAll(() {
    registerFallbackValue(const PaginationParams());
    registerFallbackValue(const MuscleGroupParams(
      muscleGroup: 'chest',
      pagination: PaginationParams(),
    ));
  });

  /// Creates a controller WITHOUT auto-loading (for state inspection).
  ExerciseListController createController({String? muscleGroup}) {
    // We'll manually call loadInitialPage to control timing.
    // But the constructor auto-loads, so we need to set up mocks first.
    return ExerciseListController(
      getAllExercises: mockGetAll,
      getByMuscleGroup: mockGetByGroup,
      muscleGroup: muscleGroup,
    );
  }

  group('ExerciseListController', () {
    // ── Initial Load ────────────────────────────────────────────────

    group('initial load', () {
      setUp(() {
        mockGetAll = MockGetAllExercisesUseCase();
        mockGetByGroup = MockGetExercisesByMuscleGroupUseCase();
      });

      test('should transition to data state on successful initial load',
          () async {
        // Arrange
        when(() => mockGetAll(any()))
            .thenAnswer((_) async => const Right(TestFixtures.testExerciseList));

        // Act — constructor triggers loadInitialPage automatically.
        controller = createController();

        // Wait for async operations to complete.
        await Future<void>.delayed(Duration.zero);

        // Assert
        expect(controller.state.isLoading, false);
        expect(controller.state.exercises.length, 3);
        expect(controller.state.exercises.first.name, 'Barbell Bench Press');
        expect(controller.state.hasReachedEnd, true); // 3 < pageSize (20)
        expect(controller.state.currentPage, 0);
        expect(controller.state.error, isNull);
      });

      test('should transition to error state on failed initial load', () async {
        // Arrange
        const tException = NetworkException(message: 'Connection failed');
        when(() => mockGetAll(any()))
            .thenAnswer((_) async => const Left(tException));

        // Act
        controller = createController();
        await Future<void>.delayed(Duration.zero);

        // Assert
        expect(controller.state.isLoading, false);
        expect(controller.state.exercises, isEmpty);
        expect(controller.state.error, isNotNull);
        expect(controller.state.error!.message, 'Connection failed');
        expect(controller.state.hasError, true);
      });

      test('should use GetByMuscleGroup when muscleGroup is provided',
          () async {
        // Arrange
        when(() => mockGetByGroup(any()))
            .thenAnswer((_) async => const Right([TestFixtures.testExercise1]));

        // Act
        controller = createController(muscleGroup: 'chest');
        await Future<void>.delayed(Duration.zero);

        // Assert
        verify(() => mockGetByGroup(any())).called(1);
        verifyNever(() => mockGetAll(any()));
        expect(controller.state.muscleGroup, 'chest');
      });
    });

    // ── Pagination ──────────────────────────────────────────────────

    group('loadNextPage', () {
      setUp(() {
        mockGetAll = MockGetAllExercisesUseCase();
        mockGetByGroup = MockGetExercisesByMuscleGroupUseCase();
      });

      test('should append new exercises without losing existing ones',
          () async {
        // Arrange — first page returns a full page (20 items).
        final fullPage = List.generate(
          20,
          (i) => Exercise(
            id: 'ex-$i',
            name: 'Exercise $i',
            muscleGroup: 'chest',
          ),
        );
        final secondPage = [
          const Exercise(
            id: 'ex-20',
            name: 'Exercise 20',
            muscleGroup: 'chest',
          ),
        ];

        var callCount = 0;
        when(() => mockGetAll(any())).thenAnswer((_) async {
          callCount++;
          return Right(callCount == 1 ? fullPage : secondPage);
        });

        // Act — initial load
        controller = createController();
        await Future<void>.delayed(Duration.zero);

        expect(controller.state.exercises.length, 20);
        expect(controller.state.hasReachedEnd, false); // Full page = more exists

        // Act — load next page
        await controller.loadNextPage();

        // Assert — exercises were APPENDED, not replaced.
        expect(controller.state.exercises.length, 21);
        expect(controller.state.exercises.last.name, 'Exercise 20');
        expect(controller.state.currentPage, 1);
        expect(controller.state.hasReachedEnd, true); // 1 < pageSize
        expect(controller.state.isLoadingMore, false);
      });

      test('should not load next page when already at end', () async {
        // Arrange — return less than pageSize (signals end).
        when(() => mockGetAll(any()))
            .thenAnswer((_) async => const Right(TestFixtures.testExerciseList));

        controller = createController();
        await Future<void>.delayed(Duration.zero);

        expect(controller.state.hasReachedEnd, true);

        // Act — try to load next page.
        await controller.loadNextPage();

        // Assert — only one call was made (the initial load).
        verify(() => mockGetAll(any())).called(1);
      });

      test('should not load next page when already loading more', () async {
        // Arrange
        final fullPage = List.generate(
          20,
          (i) => Exercise(
            id: 'ex-$i',
            name: 'Exercise $i',
            muscleGroup: 'chest',
          ),
        );
        when(() => mockGetAll(any()))
            .thenAnswer((_) async => Right(fullPage));

        controller = createController();
        await Future<void>.delayed(Duration.zero);

        // Act — fire two loadNextPage calls simultaneously.
        final future1 = controller.loadNextPage();
        final future2 = controller.loadNextPage();
        await Future.wait([future1, future2]);

        // Assert — only initial + one next page call.
        verify(() => mockGetAll(any())).called(2);
      });
    });

    // ── Refresh ─────────────────────────────────────────────────────

    group('refresh', () {
      setUp(() {
        mockGetAll = MockGetAllExercisesUseCase();
        mockGetByGroup = MockGetExercisesByMuscleGroupUseCase();
      });

      test('should reset and reload from page 0', () async {
        // Arrange
        when(() => mockGetAll(any()))
            .thenAnswer((_) async => const Right(TestFixtures.testExerciseList));

        controller = createController();
        await Future<void>.delayed(Duration.zero);

        // Act
        await controller.refresh();

        // Assert — called twice: initial + refresh.
        verify(() => mockGetAll(any())).called(2);
        expect(controller.state.currentPage, 0);
        expect(controller.state.exercises.length, 3);
      });
    });
  });
}
