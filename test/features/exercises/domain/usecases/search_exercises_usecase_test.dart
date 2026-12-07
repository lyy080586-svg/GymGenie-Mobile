/// GymGenie — SearchExercisesUseCase Tests
///
/// Verifies search use case delegates correctly to the repository
/// and handles both success and failure paths.
library;

import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/features/exercises/domain/entities/pagination_params.dart';
import 'package:gym_genie/features/exercises/domain/usecases/search_exercises_usecase.dart';

import '../../../../helpers/mocks.dart';
import '../../../../helpers/test_fixtures.dart';

void main() {
  late MockExerciseRepository mockRepository;
  late SearchExercisesUseCase useCase;

  setUpAll(() {
    registerFallbackValue(const PaginationParams());
  });

  setUp(() {
    mockRepository = MockExerciseRepository();
    useCase = SearchExercisesUseCase(mockRepository);
  });

  const tParams = SearchParams(
    query: 'bench',
    pagination: PaginationParams(page: 0),
  );

  group('SearchExercisesUseCase', () {
    test('should return Right(List<Exercise>) when search succeeds', () async {
      // Arrange
      when(() => mockRepository.searchExercises(
            query: any(named: 'query'),
            params: any(named: 'params'),
          )).thenAnswer((_) async => const Right([TestFixtures.testExercise1]));

      // Act
      final result = await useCase(tParams);

      // Assert
      expect(result, const Right([TestFixtures.testExercise1]));
      verify(() => mockRepository.searchExercises(
            query: 'bench',
            params: const PaginationParams(page: 0),
          )).called(1);
      verifyNoMoreInteractions(mockRepository);
    });

    test('should return Left(AppException) when search fails', () async {
      // Arrange
      const tException = ServerException(message: 'Search service unavailable');
      when(() => mockRepository.searchExercises(
            query: any(named: 'query'),
            params: any(named: 'params'),
          )).thenAnswer((_) async => const Left(tException));

      // Act
      final result = await useCase(tParams);

      // Assert
      expect(result, const Left(tException));
    });

    test('should return Right(empty list) when no results match', () async {
      // Arrange
      when(() => mockRepository.searchExercises(
            query: any(named: 'query'),
            params: any(named: 'params'),
          )).thenAnswer((_) async => const Right([]));

      // Act
      final result = await useCase(tParams);

      // Assert
      result.fold(
        (failure) => fail('Expected Right but got Left: $failure'),
        (exercises) => expect(exercises, isEmpty),
      );
    });

    test('should forward query and pagination correctly', () async {
      // Arrange
      const customParams = SearchParams(
        query: 'squat',
        pagination: PaginationParams(page: 1, pageSize: 10),
      );
      when(() => mockRepository.searchExercises(
            query: any(named: 'query'),
            params: any(named: 'params'),
          )).thenAnswer((_) async => const Right([]));

      // Act
      await useCase(customParams);

      // Assert
      verify(() => mockRepository.searchExercises(
            query: 'squat',
            params: const PaginationParams(page: 1, pageSize: 10),
          )).called(1);
    });
  });
}
