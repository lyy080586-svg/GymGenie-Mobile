/// GymGenie — Exercise Data Layer Providers (Riverpod DI)
///
/// Wires up the entire exercise data layer using Riverpod:
///
/// ```
/// SupabaseClient
///   → ExerciseService
///     → ExerciseRemoteDataSource
///       → ExerciseRepositoryImpl ← ExerciseLocalDataSource + NetworkInfo
///         → IExerciseRepository (exposed to domain)
///           → Use Cases
/// ```
///
/// No [GetIt] — all DI is pure Riverpod.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/network/network_info.dart';
import 'package:gym_genie/core/services/supabase_client_provider.dart';
import 'package:gym_genie/features/exercises/data/datasources/exercise_local_datasource.dart';
import 'package:gym_genie/features/exercises/data/datasources/exercise_remote_datasource.dart';
import 'package:gym_genie/features/exercises/data/repositories/exercise_repository_impl.dart';
import 'package:gym_genie/features/exercises/data/services/exercise_service.dart';
import 'package:gym_genie/features/exercises/domain/repositories/i_exercise_repository.dart';
import 'package:gym_genie/features/exercises/domain/usecases/get_all_exercises_usecase.dart';
import 'package:gym_genie/features/exercises/domain/usecases/get_exercise_detail_usecase.dart';
import 'package:gym_genie/features/exercises/domain/usecases/get_exercises_by_muscle_group_usecase.dart';
import 'package:gym_genie/features/exercises/domain/usecases/invalidate_cache_usecase.dart';
import 'package:gym_genie/features/exercises/domain/usecases/search_exercises_usecase.dart';

// ═════════════════════════════════════════════════════════════════════
// SERVICE LAYER
// ═════════════════════════════════════════════════════════════════════

/// Provides the [ExerciseService] (Supabase SDK wrapper).
final exerciseServiceProvider = Provider<ExerciseService>(
  (ref) => ExerciseServiceImpl(ref.watch(supabaseClientProvider)),
);

// ═════════════════════════════════════════════════════════════════════
// DATA SOURCES
// ═════════════════════════════════════════════════════════════════════

/// Provides the [ExerciseRemoteDataSource].
final exerciseRemoteDataSourceProvider = Provider<ExerciseRemoteDataSource>(
  (ref) => ExerciseRemoteDataSourceImpl(
    ref.watch(exerciseServiceProvider),
  ),
);

/// Provides the Hive box for exercise caching.
final exerciseCacheBoxProvider = Provider<Box<String>>(
  (ref) => Hive.box<String>(AppConstants.exerciseCacheBox),
);

/// Provides the [ExerciseLocalDataSource].
final exerciseLocalDataSourceProvider = Provider<ExerciseLocalDataSource>(
  (ref) => ExerciseLocalDataSourceImpl(
    ref.watch(exerciseCacheBoxProvider),
  ),
);

// ═════════════════════════════════════════════════════════════════════
// REPOSITORY
// ═════════════════════════════════════════════════════════════════════

/// Provides the [IExerciseRepository] implementation.
///
/// This is the provider that use cases and the presentation layer consume.
final exerciseRepositoryProvider = Provider<IExerciseRepository>(
  (ref) => ExerciseRepositoryImpl(
    remoteDataSource: ref.watch(exerciseRemoteDataSourceProvider),
    localDataSource: ref.watch(exerciseLocalDataSourceProvider),
    networkInfo: ref.watch(networkInfoProvider),
  ),
);

// ═════════════════════════════════════════════════════════════════════
// USE CASES
// ═════════════════════════════════════════════════════════════════════

/// Provides [GetAllExercisesUseCase].
final getAllExercisesUseCaseProvider = Provider<GetAllExercisesUseCase>(
  (ref) => GetAllExercisesUseCase(ref.watch(exerciseRepositoryProvider)),
);

/// Provides [GetExercisesByMuscleGroupUseCase].
final getExercisesByMuscleGroupUseCaseProvider =
    Provider<GetExercisesByMuscleGroupUseCase>(
  (ref) => GetExercisesByMuscleGroupUseCase(
    ref.watch(exerciseRepositoryProvider),
  ),
);

/// Provides [GetExerciseDetailUseCase].
final getExerciseDetailUseCaseProvider = Provider<GetExerciseDetailUseCase>(
  (ref) => GetExerciseDetailUseCase(ref.watch(exerciseRepositoryProvider)),
);

/// Provides [SearchExercisesUseCase].
final searchExercisesUseCaseProvider = Provider<SearchExercisesUseCase>(
  (ref) => SearchExercisesUseCase(ref.watch(exerciseRepositoryProvider)),
);

/// Provides [InvalidateCacheUseCase].
final invalidateCacheUseCaseProvider = Provider<InvalidateCacheUseCase>(
  (ref) => InvalidateCacheUseCase(ref.watch(exerciseRepositoryProvider)),
);
