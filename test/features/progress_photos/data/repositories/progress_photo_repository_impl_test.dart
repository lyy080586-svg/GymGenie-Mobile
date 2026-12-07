import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:gym_genie/core/errors/app_exceptions.dart';
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/features/progress_photos/data/models/progress_photo_dto.dart';
import 'package:gym_genie/features/progress_photos/data/repositories/progress_photo_repository_impl.dart';
import 'package:gym_genie/features/progress_photos/data/services/progress_photo_service.dart';
import 'package:gym_genie/features/progress_photos/domain/entities/photo_type.dart';
import 'package:gym_genie/features/progress_photos/domain/entities/progress_photo.dart';

class MockProgressPhotoService extends Mock implements ProgressPhotoService {}

class FakeFile extends Fake implements File {
  @override
  String get path => '/dummy/path/photo.jpg';
}

void main() {
  late MockProgressPhotoService mockService;
  late ProgressPhotoRepositoryImpl repository;

  setUpAll(() {
    registerFallbackValue(FakeFile());
    registerFallbackValue(PhotoType.before);
  });

  setUp(() {
    mockService = MockProgressPhotoService();
    repository = ProgressPhotoRepositoryImpl(mockService);
  });

  final tUploadedAt = DateTime.parse('2026-11-01T12:00:00.000Z');
  final tDto = ProgressPhotoDto(
    id: 'photo-1',
    traineeId: 'trainee-123',
    photoType: PhotoType.before,
    storagePath: 'trainee-123/2026/11/photo-1.jpg',
    month: 11,
    year: 2026,
    uploadedAt: tUploadedAt,
  );

  final tEntity = ProgressPhoto(
    id: 'photo-1',
    traineeId: 'trainee-123',
    photoType: PhotoType.before,
    storagePath: 'trainee-123/2026/11/photo-1.jpg',
    month: 11,
    year: 2026,
    uploadedAt: tUploadedAt,
  );

  group('uploadProgressPhoto', () {
    final tFile = FakeFile();

    test('returns Right(ProgressPhoto) on ApiSuccess', () async {
      when(
        () => mockService.uploadProgressPhoto(
          imageFile: any(named: 'imageFile'),
          photoType: any(named: 'photoType'),
          month: any(named: 'month'),
          year: any(named: 'year'),
        ),
      ).thenAnswer((_) async => ApiSuccess(tDto));

      final result = await repository.uploadProgressPhoto(
        imageFile: tFile,
        photoType: PhotoType.before,
        month: 11,
        year: 2026,
      );

      expect(result.isRight(), isTrue);
      result.fold(
        (_) => fail('Expected Right'),
        (photo) => expect(photo, equals(tEntity)),
      );
    });

    test('returns Left(AppException) on ApiFailure', () async {
      const tException = ValidationException(message: 'Invalid file');
      when(
        () => mockService.uploadProgressPhoto(
          imageFile: any(named: 'imageFile'),
          photoType: any(named: 'photoType'),
          month: any(named: 'month'),
          year: any(named: 'year'),
        ),
      ).thenAnswer((_) async => const ApiFailure(tException));

      final result = await repository.uploadProgressPhoto(
        imageFile: tFile,
        photoType: PhotoType.before,
      );

      expect(result.isLeft(), isTrue);
      result.fold(
        (failure) => expect(failure, equals(tException)),
        (_) => fail('Expected Left'),
      );
    });
  });

  group('getMonthlyProgressPhotos', () {
    test('returns Right(List<ProgressPhoto>) on ApiSuccess', () async {
      when(
        () => mockService.getMonthlyProgressPhotos(
          month: any(named: 'month'),
          year: any(named: 'year'),
        ),
      ).thenAnswer((_) async => ApiSuccess([tDto]));

      final result = await repository.getMonthlyProgressPhotos(
        month: 11,
        year: 2026,
      );

      expect(result.isRight(), isTrue);
      result.fold(
        (_) => fail('Expected Right'),
        (photos) {
          expect(photos.length, 1);
          expect(photos.first, equals(tEntity));
        },
      );
    });

    test('returns Left(AppException) on ApiFailure', () async {
      const tException = AuthException(message: 'Not authenticated');
      when(
        () => mockService.getMonthlyProgressPhotos(
          month: any(named: 'month'),
          year: any(named: 'year'),
        ),
      ).thenAnswer((_) async => const ApiFailure(tException));

      final result = await repository.getMonthlyProgressPhotos(
        month: 11,
        year: 2026,
      );

      expect(result.isLeft(), isTrue);
      result.fold(
        (failure) => expect(failure, equals(tException)),
        (_) => fail('Expected Left'),
      );
    });
  });

  group('getPhotoSignedUrl', () {
    test('returns Right(String) on ApiSuccess', () async {
      const tUrl = 'https://supabase.co/storage/v1/object/sign/progress-photos/test.jpg';
      when(
        () => mockService.getPhotoSignedUrl(
          storagePath: any(named: 'storagePath'),
          expiresInSeconds: any(named: 'expiresInSeconds'),
        ),
      ).thenAnswer((_) async => const ApiSuccess(tUrl));

      final result = await repository.getPhotoSignedUrl(
        storagePath: 'trainee-123/2026/11/test.jpg',
      );

      expect(result.isRight(), isTrue);
      result.fold(
        (_) => fail('Expected Right'),
        (url) => expect(url, equals(tUrl)),
      );
    });

    test('returns Left(AppException) on ApiFailure', () async {
      const tException = NotFoundException(message: 'Object not found');
      when(
        () => mockService.getPhotoSignedUrl(
          storagePath: any(named: 'storagePath'),
          expiresInSeconds: any(named: 'expiresInSeconds'),
        ),
      ).thenAnswer((_) async => const ApiFailure(tException));

      final result = await repository.getPhotoSignedUrl(
        storagePath: 'invalid/path.jpg',
      );

      expect(result.isLeft(), isTrue);
      result.fold(
        (failure) => expect(failure, equals(tException)),
        (_) => fail('Expected Left'),
      );
    });
  });

  group('deleteProgressPhoto', () {
    test('returns Right(null) on ApiSuccess', () async {
      when(
        () => mockService.deleteProgressPhoto(photoId: any(named: 'photoId')),
      ).thenAnswer((_) async => const ApiSuccess(null));

      final result = await repository.deleteProgressPhoto(photoId: 'photo-1');

      expect(result.isRight(), isTrue);
    });

    test('returns Left(AppException) on ApiFailure', () async {
      const tException = NotFoundException(message: 'Photo not found');
      when(
        () => mockService.deleteProgressPhoto(photoId: any(named: 'photoId')),
      ).thenAnswer((_) async => const ApiFailure(tException));

      final result = await repository.deleteProgressPhoto(photoId: 'photo-1');

      expect(result.isLeft(), isTrue);
      result.fold(
        (failure) => expect(failure, equals(tException)),
        (_) => fail('Expected Left'),
      );
    });
  });
}

