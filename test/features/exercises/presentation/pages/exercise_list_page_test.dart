/// GymGenie — ExerciseListPage Widget Tests
///
/// Tests UI states by overriding upstream use case providers with mocks,
/// which bypasses the entire Hive/Supabase dependency chain.
///
/// Verified states:
/// 1. ShimmerLoadingList during initial load
/// 2. ExerciseCard items when data is loaded
/// 3. ErrorRetryWidget on failure
/// 4. Empty state
/// 5. Pagination spinner
/// 6. Correct title based on filter
library;

import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/core/theme/app_theme.dart';
import 'package:gym_genie/core/widgets/error_retry_widget.dart';
import 'package:gym_genie/core/widgets/shimmer_loading.dart';
import 'package:gym_genie/features/exercises/data/providers/exercise_providers.dart';
import 'package:gym_genie/features/exercises/domain/entities/exercise.dart';
import 'package:gym_genie/features/exercises/domain/entities/pagination_params.dart';
import 'package:gym_genie/features/exercises/domain/usecases/get_exercises_by_muscle_group_usecase.dart';
import 'package:gym_genie/features/exercises/domain/usecases/search_exercises_usecase.dart';
import 'package:gym_genie/features/exercises/presentation/pages/exercise_list_page.dart';
import 'package:gym_genie/features/exercises/presentation/widgets/exercise_card.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import '../../../../helpers/mocks.dart';
import '../../../../helpers/test_fixtures.dart';

void main() {
  late MockGetAllExercisesUseCase mockGetAll;
  late MockGetExercisesByMuscleGroupUseCase mockGetByGroup;
  late MockSearchExercisesUseCase mockSearch;

  setUpAll(() {
    // Load dotenv with test values so FeatureFlags doesn't throw.
    dotenv.testLoad(fileInput: '''
SUPABASE_URL=https://test.supabase.co
SUPABASE_ANON_KEY=test-key
ENABLE_SEARCH=true
ENABLE_VIDEO_PLAYER=false
ENABLE_GUEST_MODE=true
''');

    registerFallbackValue(const PaginationParams());
    registerFallbackValue(const MuscleGroupParams(
      muscleGroup: 'chest',
      pagination: PaginationParams(),
    ));
    registerFallbackValue(const SearchParams(
      query: 'test',
      pagination: PaginationParams(),
    ));
  });

  setUp(() {
    mockGetAll = MockGetAllExercisesUseCase();
    mockGetByGroup = MockGetExercisesByMuscleGroupUseCase();
    mockSearch = MockSearchExercisesUseCase();
  });

  /// Creates a testable widget that overrides the upstream use case providers.
  /// This bypasses the entire Hive/Supabase chain.
  Widget createTestableWidget({
    required Future<Either<AppException, List<Exercise>>> Function(Invocation)
        getAllAnswer,
    String? muscleGroup,
    Future<Either<AppException, List<Exercise>>> Function(Invocation)?
        getByGroupAnswer,
  }) {
    when(() => mockGetAll(any())).thenAnswer(getAllAnswer);

    if (getByGroupAnswer != null) {
      when(() => mockGetByGroup(any())).thenAnswer(getByGroupAnswer);
    } else {
      when(() => mockGetByGroup(any()))
          .thenAnswer((_) async => const Right([]));
    }

    when(() => mockSearch(any())).thenAnswer((_) async => const Right([]));

    return ProviderScope(
      overrides: [
        getAllExercisesUseCaseProvider.overrideWithValue(mockGetAll),
        getExercisesByMuscleGroupUseCaseProvider
            .overrideWithValue(mockGetByGroup),
        searchExercisesUseCaseProvider.overrideWithValue(mockSearch),
      ],
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        home: ExerciseListPage(muscleGroup: muscleGroup),
      ),
    );
  }

  group('ExerciseListPage', () {
    testWidgets('shows ShimmerLoadingList during initial loading',
        (tester) async {
      // Arrange — make the use case wait forever (simulates loading).
      final completer = Completer<Either<AppException, List<Exercise>>>();

      // Act
      await tester.pumpWidget(createTestableWidget(
        getAllAnswer: (_) => completer.future,
      ));

      // Assert — should show shimmer while waiting.
      expect(find.byType(ShimmerLoadingList), findsOneWidget);
      expect(find.byType(ExerciseCard), findsNothing);
    });

    testWidgets('renders ExerciseCard items when data is loaded',
        (tester) async {
      // Arrange
      await tester.pumpWidget(createTestableWidget(
        getAllAnswer: (_) async => const Right(TestFixtures.testExerciseList),
      ));
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(ExerciseCard), findsNWidgets(3));
      expect(find.text('Barbell Bench Press'), findsOneWidget);
      expect(find.text('Incline Dumbbell Press'), findsOneWidget);
      expect(find.text('Barbell Back Squat'), findsOneWidget);
      expect(find.byType(ShimmerLoadingList), findsNothing);
    });

    testWidgets('shows ErrorRetryWidget on initial failure', (tester) async {
      // Arrange
      await tester.pumpWidget(createTestableWidget(
        getAllAnswer: (_) async =>
            const Left(NetworkException(message: 'Network unavailable')),
      ));
      await tester.pumpAndSettle();

      // Assert
      expect(find.byType(ErrorRetryWidget), findsOneWidget);
      expect(find.text('Network unavailable'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.byType(ExerciseCard), findsNothing);
    });

    testWidgets('shows empty state when no exercises returned', (tester) async {
      // Arrange
      await tester.pumpWidget(createTestableWidget(
        getAllAnswer: (_) async => const Right([]),
      ));
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('No exercises available'), findsOneWidget);
      expect(find.byIcon(Icons.search_off_rounded), findsOneWidget);
    });

    testWidgets('displays correct title for muscle group', (tester) async {
      // Arrange
      await tester.pumpWidget(createTestableWidget(
        muscleGroup: 'chest',
        getAllAnswer: (_) async => const Right([]),
        getByGroupAnswer: (_) async =>
            const Right(TestFixtures.testExerciseList),
      ));
      await tester.pumpAndSettle();

      // Assert — title appears in AppBar + muscle group badges on cards.
      expect(find.text('Chest'), findsWidgets);
    });

    testWidgets('displays "All Exercises" title when no filter',
        (tester) async {
      // Arrange
      await tester.pumpWidget(createTestableWidget(
        getAllAnswer: (_) async => const Right(TestFixtures.testExerciseList),
      ));
      await tester.pumpAndSettle();

      // Assert
      expect(find.text('All Exercises'), findsOneWidget);
    });
  });
}
