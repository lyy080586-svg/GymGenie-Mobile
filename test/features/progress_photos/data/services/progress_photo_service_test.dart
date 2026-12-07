import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gym_genie/core/constants/app_constants.dart';
import 'package:gym_genie/core/errors/app_exceptions.dart' as app;
import 'package:gym_genie/core/network/api_response.dart';
import 'package:gym_genie/features/progress_photos/data/services/progress_photo_service.dart';
import 'package:gym_genie/features/progress_photos/domain/entities/photo_type.dart';

// Mocks
class MockSupabaseClient extends Mock implements SupabaseClient {}

class MockGoTrueClient extends Mock implements GoTrueClient {}

class MockSupabaseStorageClient extends Mock implements SupabaseStorageClient {}

class MockStorageFileApi extends Mock implements StorageFileApi {}

class MockSupabaseQueryBuilder extends Mock implements SupabaseQueryBuilder {}

class MockUser extends Mock implements User {}

class MockFile extends Mock implements File {}

// Fakes for Postgrest Builders to ensure proper Future behavior
class FakePostgrestTransformBuilder<T> extends Fake
    implements PostgrestTransformBuilder<T> {
  FakePostgrestTransformBuilder(this._value);
  final T _value;

  @override
  Future<R> then<R>(FutureOr<R> Function(T value) onValue, {Function? onError}) {
    return Future.value(_value).then(onValue, onError: onError);
  }
}

class FakePostgrestFilterBuilder<T> extends Fake
    implements PostgrestFilterBuilder<T> {
  FakePostgrestFilterBuilder([this._value]);
  final dynamic _value;

  @override
  PostgrestFilterBuilder<T> eq(String column, Object value) => this;

  @override
  PostgrestTransformBuilder<Map<String, dynamic>?> maybeSingle() {
    return FakePostgrestTransformBuilder<Map<String, dynamic>?>(
      _value as Map<String, dynamic>?,
    );
  }

  @override
  Future<R> then<R>(FutureOr<R> Function(T value) onValue, {Function? onError}) {
    final dynamic rawValue = _value;
    final value = rawValue is List && rawValue is! T
        ? rawValue.cast<Map<String, dynamic>>() as T
        : rawValue as T;
    return Future.value(value).then(onValue, onError: onError);
  }
}

void main() {
  late MockSupabaseClient mockSupabase;
  late MockGoTrueClient mockAuth;
  late MockSupabaseStorageClient mockStorage;
  late MockStorageFileApi mockStorageFileApi;
  late MockSupabaseQueryBuilder mockQueryBuilder;
  late MockUser mockUser;
  late ProgressPhotoServiceImpl service;

  const tUserId = '11111111-1111-1111-1111-111111111111';
  const tOtherUserId = '22222222-2222-2222-2222-222222222222';

  setUpAll(() {
    registerFallbackValue(const FileOptions());
  });

  setUp(() {
    mockSupabase = MockSupabaseClient();
    mockAuth = MockGoTrueClient();
    mockStorage = MockSupabaseStorageClient();
    mockStorageFileApi = MockStorageFileApi();
    mockQueryBuilder = MockSupabaseQueryBuilder();
    mockUser = MockUser();

    when(() => mockSupabase.auth).thenReturn(mockAuth);
    when(() => mockSupabase.storage).thenReturn(mockStorage);
    when(() => mockStorage.from(AppConstants.progressPhotosBucket))
        .thenReturn(mockStorageFileApi);
    when(() => mockSupabase.from(AppConstants.progressPhotosTable))
        .thenAnswer((_) => mockQueryBuilder);

    when(() => mockUser.id).thenReturn(tUserId);

    service = ProgressPhotoServiceImpl(mockSupabase);
  });

  group('Authentication Guards', () {
    setUp(() {
      when(() => mockAuth.currentUser).thenReturn(null);
    });

    test('uploadProgressPhoto fails if user is not authenticated', () async {
      final mockFile = MockFile();
      final result = await service.uploadProgressPhoto(
        imageFile: mockFile,
        photoType: PhotoType.before,
      );

      expect(result, isA<ApiFailure>());
      final failure = result as ApiFailure;
      expect(failure.exception, isA<app.AuthException>());
    });

    test('getMonthlyProgressPhotos fails if user is not authenticated', () async {
      final result = await service.getMonthlyProgressPhotos(
        month: 11,
        year: 2026,
      );

      expect(result, isA<ApiFailure>());
      final failure = result as ApiFailure;
      expect(failure.exception, isA<app.AuthException>());
    });

    test('getPhotoSignedUrl fails if user is not authenticated', () async {
      final result = await service.getPhotoSignedUrl(
        storagePath: '$tUserId/2026/11/path.jpg',
      );

      expect(result, isA<ApiFailure>());
      final failure = result as ApiFailure;
      expect(failure.exception, isA<app.AuthException>());
    });

    test('deleteProgressPhoto fails if user is not authenticated', () async {
      final result = await service.deleteProgressPhoto(photoId: 'any-id');

      expect(result, isA<ApiFailure>());
      final failure = result as ApiFailure;
      expect(failure.exception, isA<app.AuthException>());
    });
  });

  group('Validation Guards', () {
    setUp(() {
      when(() => mockAuth.currentUser).thenReturn(mockUser);
    });

    test('uploadProgressPhoto rejects invalid month', () async {
      final mockFile = MockFile();
      final result = await service.uploadProgressPhoto(
        imageFile: mockFile,
        photoType: PhotoType.before,
        month: 13, // Invalid
        year: 2026,
      );

      expect(result, isA<ApiFailure>());
      final failure = result as ApiFailure;
      expect(failure.exception, isA<app.ValidationException>());
      expect(failure.exception.message, contains('Invalid month'));
    });

    test('uploadProgressPhoto rejects non-existent file', () async {
      final mockFile = MockFile();
      when(() => mockFile.exists()).thenAnswer((_) async => false);

      final result = await service.uploadProgressPhoto(
        imageFile: mockFile,
        photoType: PhotoType.before,
        month: 11,
        year: 2026,
      );

      expect(result, isA<ApiFailure>());
      final failure = result as ApiFailure;
      expect(failure.exception, isA<app.ValidationException>());
      expect(failure.exception.message, contains('does not exist'));
    });

    test('uploadProgressPhoto rejects empty file', () async {
      final mockFile = MockFile();
      when(() => mockFile.exists()).thenAnswer((_) async => true);
      when(() => mockFile.length()).thenAnswer((_) async => 0);

      final result = await service.uploadProgressPhoto(
        imageFile: mockFile,
        photoType: PhotoType.before,
        month: 11,
        year: 2026,
      );

      expect(result, isA<ApiFailure>());
      final failure = result as ApiFailure;
      expect(failure.exception, isA<app.ValidationException>());
      expect(failure.exception.message, contains('is empty'));
    });

    test('uploadProgressPhoto rejects unsupported image formats (e.g. gif, bmp)',
        () async {
      final mockFile = MockFile();
      when(() => mockFile.exists()).thenAnswer((_) async => true);
      when(() => mockFile.length()).thenAnswer((_) async => 1024);
      when(() => mockFile.path).thenReturn('/path/to/animation.gif');

      final result = await service.uploadProgressPhoto(
        imageFile: mockFile,
        photoType: PhotoType.before,
        month: 11,
        year: 2026,
      );

      expect(result, isA<ApiFailure>());
      final failure = result as ApiFailure;
      expect(failure.exception, isA<app.ValidationException>());
      expect(failure.exception.message, contains('Unsupported image format'));
    });

    test('getPhotoSignedUrl rejects empty storage path', () async {
      final result = await service.getPhotoSignedUrl(storagePath: '   ');

      expect(result, isA<ApiFailure>());
      final failure = result as ApiFailure;
      expect(failure.exception, isA<app.ValidationException>());
      expect(failure.exception.message, contains('cannot be empty'));
    });

    test('deleteProgressPhoto rejects empty photo ID', () async {
      final result = await service.deleteProgressPhoto(photoId: '');

      expect(result, isA<ApiFailure>());
      final failure = result as ApiFailure;
      expect(failure.exception, isA<app.ValidationException>());
      expect(failure.exception.message, contains('cannot be empty'));
    });
  });

  group('Signed URL Ownership Validation', () {
    setUp(() {
      when(() => mockAuth.currentUser).thenReturn(mockUser);
    });

    test(
        'rejects signed URL request for another user path before making Storage call',
        () async {
      const tOtherUserPath = '$tOtherUserId/2026/11/secret.jpg';

      final result = await service.getPhotoSignedUrl(
        storagePath: tOtherUserPath,
        expiresInSeconds: 3600,
      );

      expect(result, isA<ApiFailure>());
      final failure = result as ApiFailure;
      expect(failure.exception, isA<app.ValidationException>());
      expect(failure.exception.message, contains('Access denied'));

      // Storage SDK must NOT be called for other user's path
      verifyNever(() => mockStorageFileApi.createSignedUrl(any(), any()));
    });

    test('returns temporary signed URL for valid own-photo path', () async {
      const tOwnPath = '$tUserId/2026/11/my_photo.jpg';
      const tSignedUrl =
          'https://supabase.co/storage/v1/object/sign/progress-photos/$tOwnPath?token=abc';

      when(() => mockStorageFileApi.createSignedUrl(tOwnPath, 3600))
          .thenAnswer((_) async => tSignedUrl);

      final result = await service.getPhotoSignedUrl(
        storagePath: tOwnPath,
        expiresInSeconds: 3600,
      );

      expect(result, isA<ApiSuccess<String>>());
      final success = result as ApiSuccess<String>;
      expect(success.data, tSignedUrl);
      verify(() => mockStorageFileApi.createSignedUrl(tOwnPath, 3600)).called(1);
    });
  });

  group('Upload and Rollback Logic', () {
    setUp(() {
      when(() => mockAuth.currentUser).thenReturn(mockUser);
    });

    test(
        'uploadProgressPhoto triggers rollback on database insertion failure',
        () async {
      final mockFile = MockFile();
      when(() => mockFile.exists()).thenAnswer((_) async => true);
      when(() => mockFile.length()).thenAnswer((_) async => 5000);
      when(() => mockFile.path).thenReturn('/temp/my_photo.jpg');

      // Storage upload succeeds
      when(
        () => mockStorageFileApi.upload(
          any(),
          mockFile,
          fileOptions: any(named: 'fileOptions'),
        ),
      ).thenAnswer((_) async => 'uploaded');

      // Storage remove (for rollback) succeeds
      when(() => mockStorageFileApi.remove(any()))
          .thenAnswer((_) async => <FileObject>[]);

      // Database insert fails (e.g. Unique constraint violation)
      when(() => mockQueryBuilder.insert(any())).thenThrow(
        const PostgrestException(
          message:
              'duplicate key value violates unique constraint "progress_photos_trainee_id_photo_type_month_year_key"',
          code: '23505',
        ),
      );

      final result = await service.uploadProgressPhoto(
        imageFile: mockFile,
        photoType: PhotoType.before,
        month: 11,
        year: 2026,
      );

      // Verify rollback was invoked
      verify(() => mockStorageFileApi.remove(any())).called(1);

      // Verify failure response preserves Postgrest error
      expect(result, isA<ApiFailure>());
      final failure = result as ApiFailure;
      expect(failure.exception, isA<app.ServerException>());
      expect(failure.exception.message, contains('duplicate key value'));
    });
  });

  group('Safe Deletion and Reliability Logic', () {
    setUp(() {
      when(() => mockAuth.currentUser).thenReturn(mockUser);
    });

    test(
        'Storage removal succeeds with a non-empty result, then DB deletion occurs',
        () async {
      const tPhotoId = 'photo-101';
      const tStoragePath = '$tUserId/2026/11/photo-101.jpg';

      // 1. Mock DB query fetching the photo record
      when(() => mockQueryBuilder.select('*')).thenAnswer(
        (_) => FakePostgrestFilterBuilder<List<Map<String, dynamic>>>({
          'id': tPhotoId,
          'trainee_id': tUserId,
          'storage_path': tStoragePath,
        }),
      );

      // 2. Storage removal succeeds with deleted FileObject
      when(() => mockStorageFileApi.remove([tStoragePath])).thenAnswer(
        (_) async => [FileObject.fromJson({'name': 'photo-101.jpg'})],
      );

      // 3. DB delete succeeds
      when(() => mockQueryBuilder.delete()).thenAnswer(
        (_) => FakePostgrestFilterBuilder<List<Map<String, dynamic>>>(<Map<String, dynamic>>[]),
      );

      final result = await service.deleteProgressPhoto(photoId: tPhotoId);

      expect(result, isA<ApiSuccess<void>>());
      verify(() => mockStorageFileApi.remove([tStoragePath])).called(1);
      verify(() => mockQueryBuilder.delete()).called(1);
    });

    test(
        'Storage removal succeeds with an empty list, then DB deletion occurs (already-missing object retry)',
        () async {
      const tPhotoId = 'photo-102';
      const tStoragePath = '$tUserId/2026/11/photo-102.jpg';

      // 1. Mock DB query fetching the photo record
      when(() => mockQueryBuilder.select('*')).thenAnswer(
        (_) => FakePostgrestFilterBuilder<List<Map<String, dynamic>>>({
          'id': tPhotoId,
          'trainee_id': tUserId,
          'storage_path': tStoragePath,
        }),
      );

      // 2. Storage removal returns empty list [] (Supabase Storage idempotent 200 OK for already missing object)
      when(() => mockStorageFileApi.remove([tStoragePath])).thenAnswer(
        (_) async => <FileObject>[],
      );

      // 3. DB delete succeeds on this retry
      when(() => mockQueryBuilder.delete()).thenAnswer(
        (_) => FakePostgrestFilterBuilder<List<Map<String, dynamic>>>(<Map<String, dynamic>>[]),
      );

      final result = await service.deleteProgressPhoto(photoId: tPhotoId);

      expect(result, isA<ApiSuccess<void>>());
      verify(() => mockStorageFileApi.remove([tStoragePath])).called(1);
      verify(() => mockQueryBuilder.delete()).called(1);
    });

    test(
        'Storage 404 / Bucket not found returns ApiFailure and DB deletion is never called',
        () async {
      const tPhotoId = 'photo-103';
      const tStoragePath = '$tUserId/2026/11/photo-103.jpg';

      // 1. Mock DB query fetching the photo record
      when(() => mockQueryBuilder.select('*')).thenAnswer(
        (_) => FakePostgrestFilterBuilder<List<Map<String, dynamic>>>({
          'id': tPhotoId,
          'trainee_id': tUserId,
          'storage_path': tStoragePath,
        }),
      );

      // 2. Storage removal throws 404 Bucket not found
      when(() => mockStorageFileApi.remove([tStoragePath])).thenThrow(
        const StorageException('Bucket not found', statusCode: '404'),
      );

      final result = await service.deleteProgressPhoto(photoId: tPhotoId);

      // 3. Must return ApiFailure with NotFoundException, and NEVER delete DB record
      expect(result, isA<ApiFailure>());
      final failure = result as ApiFailure;
      expect(failure.exception, isA<app.NotFoundException>());
      expect(failure.exception.message, contains('Bucket not found'));
      verifyNever(() => mockQueryBuilder.delete());
    });

    test(
        'DNS / Host not found returns ApiFailure and DB deletion is never called',
        () async {
      const tPhotoId = 'photo-104';
      const tStoragePath = '$tUserId/2026/11/photo-104.jpg';

      // 1. Mock DB query fetching the photo record
      when(() => mockQueryBuilder.select('*')).thenAnswer(
        (_) => FakePostgrestFilterBuilder<List<Map<String, dynamic>>>({
          'id': tPhotoId,
          'trainee_id': tUserId,
          'storage_path': tStoragePath,
        }),
      );

      // 2. Storage removal throws SocketException (Host not found)
      when(() => mockStorageFileApi.remove([tStoragePath])).thenThrow(
        const SocketException('Failed host lookup: Host not found'),
      );

      final result = await service.deleteProgressPhoto(photoId: tPhotoId);

      // 3. Must return ApiFailure with NetworkException, and NEVER delete DB record
      expect(result, isA<ApiFailure>());
      final failure = result as ApiFailure;
      expect(failure.exception, isA<app.NetworkException>());
      verifyNever(() => mockQueryBuilder.delete());
    });

    test(
        'Other Storage exceptions also return ApiFailure and preserve the DB record',
        () async {
      const tPhotoId = 'photo-105';
      const tStoragePath = '$tUserId/2026/11/photo-105.jpg';

      // 1. Mock DB query fetching the photo record
      when(() => mockQueryBuilder.select('*')).thenAnswer(
        (_) => FakePostgrestFilterBuilder<List<Map<String, dynamic>>>({
          'id': tPhotoId,
          'trainee_id': tUserId,
          'storage_path': tStoragePath,
        }),
      );

      // 2. Storage removal throws a 403 Forbidden / Access Denied error
      when(() => mockStorageFileApi.remove([tStoragePath])).thenThrow(
        const StorageException('Access Denied', statusCode: '403'),
      );

      final result = await service.deleteProgressPhoto(photoId: tPhotoId);

      // 3. Must return ApiFailure with ServerException, and NEVER delete DB record
      expect(result, isA<ApiFailure>());
      final failure = result as ApiFailure;
      expect(failure.exception, isA<app.ServerException>());
      expect(failure.exception.message, contains('Access Denied'));
      verifyNever(() => mockQueryBuilder.delete());
    });

    test(
        'Database deletion failure after successful Storage deletion: returns ApiFailure and preserves record for retry',
        () async {
      const tPhotoId = 'photo-200';
      const tStoragePath = '$tUserId/2026/11/photo-200.jpg';

      // 1. Mock DB query fetching the photo record
      when(() => mockQueryBuilder.select('*')).thenAnswer(
        (_) => FakePostgrestFilterBuilder<List<Map<String, dynamic>>>({
          'id': tPhotoId,
          'trainee_id': tUserId,
          'storage_path': tStoragePath,
        }),
      );

      // 2. Storage removal succeeds
      when(() => mockStorageFileApi.remove([tStoragePath]))
          .thenAnswer((_) async => <FileObject>[]);

      // 3. DB delete fails (e.g., connection lost)
      when(() => mockQueryBuilder.delete()).thenThrow(
        const PostgrestException(message: 'Connection closed unexpectedly', code: '08006'),
      );

      final result = await service.deleteProgressPhoto(photoId: tPhotoId);

      // Verify failure returned with Postgrest error
      expect(result, isA<ApiFailure>());
      final failure = result as ApiFailure;
      expect(failure.exception, isA<app.ServerException>());
      expect(failure.exception.message, contains('Connection closed'));
    });

    test('Attempt to delete another trainee photo fails with NotFoundException',
        () async {
      const tOtherPhotoId = 'photo-999';

      // Record not found for this trainee (belongs to someone else) -> returns null
      when(() => mockQueryBuilder.select('*')).thenAnswer(
        (_) => FakePostgrestFilterBuilder<List<Map<String, dynamic>>>(null),
      );

      final result = await service.deleteProgressPhoto(photoId: tOtherPhotoId);

      expect(result, isA<ApiFailure>());
      final failure = result as ApiFailure;
      expect(failure.exception, isA<app.NotFoundException>());

      // Neither storage nor database delete should be invoked
      verifyNever(() => mockStorageFileApi.remove(any()));
      verifyNever(() => mockQueryBuilder.delete());
    });

    test(
        'deleteProgressPhoto rejects deletion when storage path does not belong to user folder',
        () async {
      // Return a record with another user's storage path
      when(() => mockQueryBuilder.select('*')).thenAnswer(
        (_) => FakePostgrestFilterBuilder<List<Map<String, dynamic>>>({
          'id': 'photo-123',
          'trainee_id': tUserId,
          'storage_path': '$tOtherUserId/2026/11/photo.jpg', // Spoofed path!
        }),
      );

      final result = await service.deleteProgressPhoto(photoId: 'photo-123');

      expect(result, isA<ApiFailure>());
      final failure = result as ApiFailure;
      expect(failure.exception, isA<app.ValidationException>());
      expect(failure.exception.message, contains('Security violation'));

      // Ensure storage remove and db delete were NOT called
      verifyNever(() => mockStorageFileApi.remove(any()));
      verifyNever(() => mockQueryBuilder.delete());
    });
  });
}
