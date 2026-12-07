/// GymGenie — Exercise DTO
///
/// Data Transfer Object for the `exercises` table.
/// Handles JSON serialization, nested `exercise_images` join parsing,
/// and mapping to the pure domain [Exercise] entity.
///
/// Two JSON shapes are supported:
/// - **List response** (no images): lightweight projection from selective queries.
/// - **Detail response** (with images): includes joined `exercise_images(*)`.
library;

import 'package:gym_genie/features/exercises/data/models/exercise_image_dto.dart';
import 'package:gym_genie/features/exercises/domain/entities/exercise.dart';

/// DTO for a single exercise row from Supabase.
class ExerciseDto {
  const ExerciseDto({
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

  final String id;
  final String name;
  final String muscleGroup;
  final String? description;
  final String? youtubeUrl;
  final String? reps;
  final String? tips;
  final String? mistakes;
  final String? thumbnailUrl;
  final DateTime? createdAt;

  /// Nested image DTOs — populated only when fetched with a join query.
  final List<ExerciseImageDto> images;

  // ── JSON Serialization ──────────────────────────────────────────────

  /// Normalizes Google Drive sharing links to direct high-speed CDN URLs.
  static String? _normalizeImageUrl(String? url) {
    if (url == null || url.trim().isEmpty) return null;
    final trimmed = url.trim();
    final fileDMatch =
        RegExp(r'/file/d/([a-zA-Z0-9_-]+)', caseSensitive: false)
            .firstMatch(trimmed);
    if (fileDMatch != null) {
      return 'https://lh3.googleusercontent.com/d/${fileDMatch.group(1)}';
    }
    final idMatch =
        RegExp(r'[?&]id=([a-zA-Z0-9_-]+)', caseSensitive: false)
            .firstMatch(trimmed);
    if (idMatch != null) {
      return 'https://lh3.googleusercontent.com/d/${idMatch.group(1)}';
    }
    return trimmed;
  }

  /// Creates a DTO from a Supabase JSON response map.
  ///
  /// Handles both the list projection (no `exercise_images` key)
  /// and the detail projection (with `exercise_images` array).
  factory ExerciseDto.fromJson(Map<String, dynamic> json) {
    // Parse nested images if present (from joined query).
    final rawImages = json['exercise_images'];
    final List<ExerciseImageDto> parsedImages;
    if (rawImages is List && rawImages.isNotEmpty) {
      parsedImages = rawImages
          .map((img) => ExerciseImageDto.fromJson(img as Map<String, dynamic>))
          .toList()
        // Sort by step_number ascending for correct display order.
        ..sort((a, b) => a.stepNumber.compareTo(b.stepNumber));
    } else {
      parsedImages = const [];
    }

    return ExerciseDto(
      id: json['id'] as String,
      name: json['name'] as String,
      muscleGroup: json['muscle_group'] as String,
      description: json['description'] as String?,
      youtubeUrl: json['youtube_url'] as String?,
      reps: json['reps'] as String?,
      tips: json['tips'] as String?,
      mistakes: json['mistakes'] as String?,
      thumbnailUrl: _normalizeImageUrl(
        (json['thumbnail_url'] ?? json['image_url']) as String?,
      ),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
      images: parsedImages,
    );
  }

  /// Converts the DTO to a JSON map (useful for local caching).
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'muscle_group': muscleGroup,
      'description': description,
      'youtube_url': youtubeUrl,
      'reps': reps,
      'tips': tips,
      'mistakes': mistakes,
      'thumbnail_url': thumbnailUrl,
      'image_url': thumbnailUrl,
      'created_at': createdAt?.toIso8601String(),
      'exercise_images': images.map((img) => img.toJson()).toList(),
    };
  }

  // ── Domain Mapping ──────────────────────────────────────────────────

  /// Maps this DTO to a pure domain [Exercise] entity.
  Exercise toEntity() {
    return Exercise(
      id: id,
      name: name,
      muscleGroup: muscleGroup,
      description: description,
      youtubeUrl: youtubeUrl,
      reps: reps,
      tips: tips,
      mistakes: mistakes,
      thumbnailUrl: thumbnailUrl,
      createdAt: createdAt,
      images: images.map((img) => img.toEntity()).toList(),
    );
  }

  /// Creates a DTO from a domain entity (reverse mapping for caching).
  factory ExerciseDto.fromEntity(Exercise entity) {
    return ExerciseDto(
      id: entity.id,
      name: entity.name,
      muscleGroup: entity.muscleGroup,
      description: entity.description,
      youtubeUrl: entity.youtubeUrl,
      reps: entity.reps,
      tips: entity.tips,
      mistakes: entity.mistakes,
      thumbnailUrl: entity.thumbnailUrl,
      createdAt: entity.createdAt,
      images:
          entity.images.map((img) => ExerciseImageDto.fromEntity(img)).toList(),
    );
  }
}
