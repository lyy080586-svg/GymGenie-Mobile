/// GymGenie — Test Fixtures
///
/// Shared test data used across all test files.
/// Provides consistent Exercise, ExerciseImage, and ExerciseDto instances
/// for deterministic, reproducible tests.
library;

import 'package:gym_genie/features/exercises/data/models/exercise_dto.dart';
import 'package:gym_genie/features/exercises/data/models/exercise_image_dto.dart';
import 'package:gym_genie/features/exercises/domain/entities/exercise.dart';
import 'package:gym_genie/features/exercises/domain/entities/exercise_image.dart';

/// Provides pre-built test data for use in unit, widget, and integration tests.
abstract final class TestFixtures {
  // ── Exercise Images ─────────────────────────────────────────────────

  static const testImage1 = ExerciseImage(
    id: 'img-1',
    exerciseId: 'ex-1',
    imageUrl: 'https://example.com/step1.jpg',
    stepNumber: 1,
  );

  static const testImage2 = ExerciseImage(
    id: 'img-2',
    exerciseId: 'ex-1',
    imageUrl: 'https://example.com/step2.jpg',
    stepNumber: 2,
  );

  static const testImages = [testImage1, testImage2];

  // ── Exercises ───────────────────────────────────────────────────────

  static const testExercise1 = Exercise(
    id: 'ex-1',
    name: 'Barbell Bench Press',
    muscleGroup: 'chest',
    description: 'A compound chest exercise.',
    youtubeUrl: 'https://www.youtube.com/watch?v=rT7DgCr-3pg',
    reps: '4 sets x 8-12 reps',
    tips: 'Keep your back arched.',
    mistakes: 'Do not bounce the bar off your chest.',
    thumbnailUrl: 'https://example.com/bench.jpg',
    createdAt: null,
  );

  static const testExercise2 = Exercise(
    id: 'ex-2',
    name: 'Incline Dumbbell Press',
    muscleGroup: 'chest',
    description: 'Targets upper chest.',
    reps: '3 sets x 10-12 reps',
    thumbnailUrl: 'https://example.com/incline.jpg',
  );

  static const testExercise3 = Exercise(
    id: 'ex-3',
    name: 'Barbell Back Squat',
    muscleGroup: 'legs',
    description: 'The king of leg exercises.',
    reps: '4 sets x 6-10 reps',
  );

  /// A list of test exercises (page 1).
  static const testExerciseList = [testExercise1, testExercise2, testExercise3];

  /// Exercise with images (for detail screen tests).
  static const testExerciseWithImages = Exercise(
    id: 'ex-1',
    name: 'Barbell Bench Press',
    muscleGroup: 'chest',
    description: 'A compound chest exercise.',
    youtubeUrl: 'https://www.youtube.com/watch?v=rT7DgCr-3pg',
    reps: '4 sets x 8-12 reps',
    tips: 'Keep your back arched.',
    mistakes: 'Do not bounce the bar off your chest.',
    thumbnailUrl: 'https://example.com/bench.jpg',
    images: testImages,
  );

  // ── DTOs ────────────────────────────────────────────────────────────

  static const testImageDto1 = ExerciseImageDto(
    id: 'img-1',
    exerciseId: 'ex-1',
    imageUrl: 'https://example.com/step1.jpg',
    stepNumber: 1,
  );

  static const testImageDto2 = ExerciseImageDto(
    id: 'img-2',
    exerciseId: 'ex-1',
    imageUrl: 'https://example.com/step2.jpg',
    stepNumber: 2,
  );

  static const testExerciseDto1 = ExerciseDto(
    id: 'ex-1',
    name: 'Barbell Bench Press',
    muscleGroup: 'chest',
    description: 'A compound chest exercise.',
    youtubeUrl: 'https://www.youtube.com/watch?v=rT7DgCr-3pg',
    reps: '4 sets x 8-12 reps',
    tips: 'Keep your back arched.',
    mistakes: 'Do not bounce the bar off your chest.',
    thumbnailUrl: 'https://example.com/bench.jpg',
  );

  static const testExerciseDto2 = ExerciseDto(
    id: 'ex-2',
    name: 'Incline Dumbbell Press',
    muscleGroup: 'chest',
    description: 'Targets upper chest.',
    reps: '3 sets x 10-12 reps',
    thumbnailUrl: 'https://example.com/incline.jpg',
  );

  static const testExerciseDto3 = ExerciseDto(
    id: 'ex-3',
    name: 'Barbell Back Squat',
    muscleGroup: 'legs',
    description: 'The king of leg exercises.',
    reps: '4 sets x 6-10 reps',
  );

  static const testExerciseDtoList = [
    testExerciseDto1,
    testExerciseDto2,
    testExerciseDto3,
  ];

  static const testExerciseDtoWithImages = ExerciseDto(
    id: 'ex-1',
    name: 'Barbell Bench Press',
    muscleGroup: 'chest',
    description: 'A compound chest exercise.',
    youtubeUrl: 'https://www.youtube.com/watch?v=rT7DgCr-3pg',
    reps: '4 sets x 8-12 reps',
    tips: 'Keep your back arched.',
    mistakes: 'Do not bounce the bar off your chest.',
    thumbnailUrl: 'https://example.com/bench.jpg',
    images: [testImageDto1, testImageDto2],
  );

  // ── JSON Maps ───────────────────────────────────────────────────────

  static final testExerciseJson1 = {
    'id': 'ex-1',
    'name': 'Barbell Bench Press',
    'muscle_group': 'chest',
    'description': 'A compound chest exercise.',
    'youtube_url': 'https://www.youtube.com/watch?v=rT7DgCr-3pg',
    'reps': '4 sets x 8-12 reps',
    'tips': 'Keep your back arched.',
    'mistakes': 'Do not bounce the bar off your chest.',
    'thumbnail_url': 'https://example.com/bench.jpg',
    'created_at': null,
  };
}
