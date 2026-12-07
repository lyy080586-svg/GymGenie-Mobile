/// GymGenie — Exercise Entity
///
/// Pure domain entity representing an exercise in the workout library.
/// This class has NO dependencies on Supabase, Hive, Flutter, or any
/// serialization library. It is the single source of truth for what
/// an "Exercise" means in the business domain.
library;

import 'package:equatable/equatable.dart';

import 'package:gym_genie/features/exercises/domain/entities/exercise_image.dart';

/// Represents a single exercise with all its metadata and instructions.
///
/// Immutable by design — all fields are final. Equality is based on [id]
/// and all other fields via [Equatable].
class Exercise extends Equatable {
  const Exercise({
    required this.id,
    required this.name,
    required this.muscleGroup,
    this.description,
    this.youtubeUrl,
    this.reps,
    this.tips,
    this.mistakes,
    this.thumbnailUrl,
    this.createdAt,
    this.images = const [],
  });

  /// Unique identifier (UUID from the database).
  final String id;

  /// Display name of the exercise (e.g., "Barbell Bench Press").
  /// Must be at least 3 characters per the database constraint.
  final String name;

  /// The muscle group this exercise targets.
  /// Must be one of: chest, back, legs, shoulders, arms, abs.
  final String muscleGroup;

  /// Detailed description of how to perform the exercise.
  final String? description;

  /// YouTube video URL for the exercise demonstration.
  final String? youtubeUrl;

  /// Recommended sets and reps (e.g., "4 sets x 8-12 reps").
  final String? reps;

  /// Pro tips for performing the exercise correctly.
  final String? tips;

  /// Common mistakes to avoid.
  final String? mistakes;

  /// URL of the exercise thumbnail image.
  final String? thumbnailUrl;

  /// When the exercise was added to the library.
  final DateTime? createdAt;

  /// Step-by-step instructional images for this exercise.
  /// Empty by default; populated via Supabase foreign key joins
  /// only on the detail screen.
  final List<ExerciseImage> images;

  /// Whether this exercise has a video demonstration.
  bool get hasVideo => youtubeUrl != null && youtubeUrl!.isNotEmpty;

  /// Whether this exercise has step-by-step images.
  bool get hasImages => images.isNotEmpty;

  /// Returns the muscle group with the first letter capitalized.
  String get muscleGroupDisplay => muscleGroup.isEmpty
      ? ''
      : '${muscleGroup[0].toUpperCase()}${muscleGroup.substring(1)}';

  @override
  List<Object?> get props => [
        id,
        name,
        muscleGroup,
        description,
        youtubeUrl,
        reps,
        tips,
        mistakes,
        thumbnailUrl,
        createdAt,
        images,
      ];

  @override
  String toString() =>
      'Exercise(id: $id, name: $name, muscleGroup: $muscleGroup)';
}
