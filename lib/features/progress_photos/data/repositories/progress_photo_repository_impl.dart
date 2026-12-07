/// GymGenie — Progress Photo Repository Implementation
///
/// Implements [IProgressPhotoRepository] by delegating to [ProgressPhotoService].
/// Translates [ApiResponse] into domain-level [Result] (`Either<AppException, T>`).
library;

import 'dart:io';

import 'package:dartz/dartz.dart';

import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/core/types/result.dart';
import 'package:gym_genie/features/progress_photos/data/services/progress_photo_service.dart';
import 'package:gym_genie/features/progress_photos/domain/entities/photo_type.dart';
import 'package:gym_genie/features/progress_photos/domain/entities/progress_photo.dart';
import 'package:gym_genie/features/progress_photos/domain/repositories/i_progress_photo_repository.dart';

/// Concrete implementation of [IProgressPhotoRepository].
class ProgressPhotoRepositoryImpl implements IProgressPhotoRepository {
  const ProgressPhotoRepositoryImpl(this._service);

  final ProgressPhotoService _service;

  @override
  Future<Result<ProgressPhoto>> uploadProgressPhoto({
    required File imageFile,
    required PhotoType photoType,
    int? month,
    int? year,
  }) async {
    final response = await _service.uploadProgressPhoto(
      imageFile: imageFile,
      photoType: photoType,
      month: month,
      year: year,
    );

    return switch (response) {
      ApiSuccess(:final data) => Right(data.toEntity()),
      ApiFailure(:final exception) => Left(exception),
    };
  }

  @override
  Future<Result<List<ProgressPhoto>>> getMonthlyProgressPhotos({
    required int month,
    required int year,
  }) async {
    final response = await _service.getMonthlyProgressPhotos(
      month: month,
      year: year,
    );

    return switch (response) {
      ApiSuccess(:final data) =>
        Right(data.map((dto) => dto.toEntity()).toList()),
      ApiFailure(:final exception) => Left(exception),
    };
  }

  @override
  Future<Result<String>> getPhotoSignedUrl({
    required String storagePath,
    int expiresInSeconds = 3600,
  }) async {
    final response = await _service.getPhotoSignedUrl(
      storagePath: storagePath,
      expiresInSeconds: expiresInSeconds,
    );

    return switch (response) {
      ApiSuccess(:final data) => Right(data),
      ApiFailure(:final exception) => Left(exception),
    };
  }

  @override
  Future<Result<void>> deleteProgressPhoto({
    required String photoId,
  }) async {
    final response = await _service.deleteProgressPhoto(photoId: photoId);

    return switch (response) {
      ApiSuccess() => const Right(null),
      ApiFailure(:final exception) => Left(exception),
    };
  }
}
