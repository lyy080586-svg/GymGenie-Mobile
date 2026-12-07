/// GymGenie — ExerciseImage DTO
///
/// Data Transfer Object for the `exercise_images` table.
/// Handles JSON serialization and mapping to the pure domain entity.
///
/// This class is the ONLY place where JSON keys from the Supabase
/// response are referenced — the domain layer never sees raw JSON.
library;

import 'package:gym_genie/features/exercises/domain/entities/exercise_image.dart';

/// DTO for a single exercise image row from Supabase.
class ExerciseImageDto {
  const ExerciseImageDto({
    required this.id,
    required this.exerciseId,
    required this.imageUrl,
    required this.stepNumber,
  });

  final String id;
  final String exerciseId;
  final String imageUrl;
  final int stepNumber;

  // ── JSON Serialization ──────────────────────────────────────────────

  /// Creates a DTO from a Supabase JSON response map.
  factory ExerciseImageDto.fromJson(Map<String, dynamic> json) {
    return ExerciseImageDto(
      id: json['id'] as String,
      exerciseId: json['exercise_id'] as String,
      imageUrl: json['image_url'] as String,
      stepNumber: json['step_number'] as int,
    );
  }

  /// Converts the DTO to a JSON map (useful for caching).
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'exercise_id': exerciseId,
      'image_url': imageUrl,
      'step_number': stepNumber,
    };
  }

  // ── Domain Mapping ──────────────────────────────────────────────────

  /// Maps this DTO to a pure domain [ExerciseImage] entity.
  ExerciseImage toEntity() {
    return ExerciseImage(
      id: id,
      exerciseId: exerciseId,
      imageUrl: imageUrl,
      stepNumber: stepNumber,
    );
  }

  /// Creates a DTO from a domain entity (reverse mapping for caching).
  factory ExerciseImageDto.fromEntity(ExerciseImage entity) {
    return ExerciseImageDto(
      id: entity.id,
      exerciseId: entity.exerciseId,
      imageUrl: entity.imageUrl,
      stepNumber: entity.stepNumber,
    );
  }
}
