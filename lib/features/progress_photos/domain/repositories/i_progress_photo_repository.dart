/// GymGenie — Progress Photo Repository Interface
///
/// Clean Architecture domain contract for trainee progress photo operations.
/// All methods return [Result<T>] (`Either<AppException, T>`).
library;

import 'dart:io';

import 'package:gym_genie/core/types/result.dart';
import 'package:gym_genie/features/progress_photos/domain/entities/photo_type.dart';
import 'package:gym_genie/features/progress_photos/domain/entities/progress_photo.dart';

/// Contract defining progress photo repository operations.
abstract class IProgressPhotoRepository {
  /// Uploads a progress photo for the current authenticated trainee.
  Future<Result<ProgressPhoto>> uploadProgressPhoto({
    required File imageFile,
    required PhotoType photoType,
    int? month,
    int? year,
  });

  /// Retrieves all progress photos for the authenticated trainee for a given month and year.
  Future<Result<List<ProgressPhoto>>> getMonthlyProgressPhotos({
    required int month,
    required int year,
  });

  /// Resolves a temporary signed URL for a progress photo.
  Future<Result<String>> getPhotoSignedUrl({
    required String storagePath,
    int expiresInSeconds = 3600,
  });

  /// Deletes a progress photo record and its corresponding storage object.
  Future<Result<void>> deleteProgressPhoto({
    required String photoId,
  });
}
