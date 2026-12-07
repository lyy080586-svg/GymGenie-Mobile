/// GymGenie — GetExercisesByMuscleGroupUseCase Tests
///
/// Verifies that the use case correctly delegates to the repository
/// and returns Right(data) on success or Left(AppException) on failure.
library;

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/features/exercises/domain/entities/pagination_params.dart';
import 'package:gym_genie/features/exercises/domain/usecases/get_exercises_by_muscle_group_usecase.dart';

import '../../../../helpers/mocks.dart';
import '../../../../helpers/test_fixtures.dart';

void main() {
  late MockExerciseRepository mockRepository;
  late GetExercisesByMuscleGroupUseCase useCase;

  setUpAll(() {
    registerFallbackValue(const PaginationParams());
  });

  setUp(() {
    mockRepository = MockExerciseRepository();
    useCase = GetExercisesByMuscleGroupUseCase(mockRepository);
  });

  const tParams = MuscleGroupParams(
    muscleGroup: 'chest',
    pagination: PaginationParams(page: 0),
  );

  group('GetExercisesByMuscleGroupUseCase', () {
    test('should return Right(List<Exercise>) on successful fetch', () async {
      // Arrange
      when(() => mockRepository.getExercisesByMuscleGroup(
            muscleGroup: any(named: 'muscleGroup'),
            params: any(named: 'params'),
          )).thenAnswer((_) async => const Right(TestFixtures.testExerciseList));

      // Act
      final result = await useCase(tParams);

      // Assert
      expect(result, const Right(TestFixtures.testExerciseList));
      verify(() => mockRepository.getExercisesByMuscleGroup(
            muscleGroup: 'chest',
            params: const PaginationParams(page: 0),
          )).called(1);
      verifyNoMoreInteractions(mockRepository);
    });

    test('should return Left(AppException) when repository fails', () async {
      // Arrange
      const tException = NetworkException(
        message: 'You are offline and no cached data is available.',
      );
      when(() => mockRepository.getExercisesByMuscleGroup(
            muscleGroup: any(named: 'muscleGroup'),
            params: any(named: 'params'),
          )).thenAnswer((_) async => const Left(tException));

      // Act
      final result = await useCase(tParams);

      // Assert
      expect(result, const Left(tException));
      verify(() => mockRepository.getExercisesByMuscleGroup(
            muscleGroup: 'chest',
            params: const PaginationParams(page: 0),
          )).called(1);
    });

    test('should pass correct muscle group and pagination to repository',
        () async {
      // Arrange
      const customParams = MuscleGroupParams(
        muscleGroup: 'legs',
        pagination: PaginationParams(page: 2, pageSize: 10),
      );
      when(() => mockRepository.getExercisesByMuscleGroup(
            muscleGroup: any(named: 'muscleGroup'),
            params: any(named: 'params'),
          )).thenAnswer((_) async => const Right([]));

      // Act
      await useCase(customParams);

      // Assert
      verify(() => mockRepository.getExercisesByMuscleGroup(
            muscleGroup: 'legs',
            params: const PaginationParams(page: 2, pageSize: 10),
          )).called(1);
    });
  });
}
