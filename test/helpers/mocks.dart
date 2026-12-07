/// GymGenie — Mock Definitions
///
/// Centralized mock classes used across all test files.
/// Uses `mocktail` for zero-codegen mocking.
library;

import 'package:mocktail/mocktail.dart';

import 'package:gym_genie/core/network/network_info.dart';
import 'package:gym_genie/features/exercises/data/datasources/exercise_local_datasource.dart';
import 'package:gym_genie/features/exercises/data/datasources/exercise_remote_datasource.dart';
import 'package:gym_genie/features/exercises/domain/repositories/i_exercise_repository.dart';
import 'package:gym_genie/features/exercises/domain/usecases/get_all_exercises_usecase.dart';
import 'package:gym_genie/features/exercises/domain/usecases/get_exercises_by_muscle_group_usecase.dart';
import 'package:gym_genie/features/exercises/domain/usecases/search_exercises_usecase.dart';

// ── Domain Layer Mocks ────────────────────────────────────────────────────

class MockExerciseRepository extends Mock implements IExerciseRepository {}

// ── Data Layer Mocks ──────────────────────────────────────────────────────

class MockExerciseRemoteDataSource extends Mock
    implements ExerciseRemoteDataSource {}

class MockExerciseLocalDataSource extends Mock
    implements ExerciseLocalDataSource {}

class MockNetworkInfo extends Mock implements NetworkInfo {}

// ── Use Case Mocks ────────────────────────────────────────────────────────

class MockGetAllExercisesUseCase extends Mock
    implements GetAllExercisesUseCase {}

class MockGetExercisesByMuscleGroupUseCase extends Mock
    implements GetExercisesByMuscleGroupUseCase {}

class MockSearchExercisesUseCase extends Mock
    implements SearchExercisesUseCase {}
