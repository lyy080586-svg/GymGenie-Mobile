import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/features/progress_photos/data/models/progress_photo_dto.dart';
import 'package:gym_genie/features/progress_photos/domain/entities/photo_type.dart';

void main() {
  group('PhotoType', () {
    test('fromString parses valid types correctly', () {
      expect(PhotoType.fromString('before'), PhotoType.before);
      expect(PhotoType.fromString('BEFORE'), PhotoType.before);
      expect(PhotoType.fromString('after'), PhotoType.after);
      expect(PhotoType.fromString('AFTER'), PhotoType.after);
    });

    test('fromString throws ArgumentError for unsupported types', () {
      expect(() => PhotoType.fromString('during'), throwsArgumentError);
      expect(() => PhotoType.fromString('side'), throwsArgumentError);
      expect(() => PhotoType.fromString(''), throwsArgumentError);
    });

    test('toDbString returns expected string representation', () {
      expect(PhotoType.before.toDbString(), 'before');
      expect(PhotoType.after.toDbString(), 'after');
    });
  });

  group('ProgressPhotoDto', () {
    final tUploadedAt = DateTime.parse('2026-11-01T12:00:00.000Z');
    final tJson = {
      'id': '11111111-1111-1111-1111-111111111111',
      'trainee_id': '22222222-2222-2222-2222-222222222222',
      'photo_type': 'before',
      'storage_path':
          '22222222-2222-2222-2222-222222222222/2026/11/photo-1.jpg',
      'month': 11,
      'year': 2026,
      'uploaded_at': '2026-11-01T12:00:00.000Z',
    };

    final tDto = ProgressPhotoDto(
      id: '11111111-1111-1111-1111-111111111111',
      traineeId: '22222222-2222-2222-2222-222222222222',
      photoType: PhotoType.before,
      storagePath:
          '22222222-2222-2222-2222-222222222222/2026/11/photo-1.jpg',
      month: 11,
      year: 2026,
      uploadedAt: tUploadedAt,
    );

    test('fromJson parses full database map correctly', () {
      final result = ProgressPhotoDto.fromJson(tJson);
      expect(result, equals(tDto));
      expect(result.photoType, PhotoType.before);
      expect(result.month, 11);
      expect(result.year, 2026);
    });

    test('toJson serializes correctly', () {
      final json = tDto.toJson();
      expect(json, equals(tJson));
    });

    test('toInsertPayload generates payload without database-generated fields', () {
      final payload = tDto.toInsertPayload();
      expect(payload.containsKey('id'), isFalse);
      expect(payload.containsKey('uploaded_at'), isFalse);
      expect(payload['trainee_id'], '22222222-2222-2222-2222-222222222222');
      expect(payload['photo_type'], 'before');
      expect(payload['storage_path'],
          '22222222-2222-2222-2222-222222222222/2026/11/photo-1.jpg');
      expect(payload['month'], 11);
      expect(payload['year'], 2026);
    });

    test('toEntity converts to pure domain entity', () {
      final entity = tDto.toEntity(signedUrl: 'https://example.com/signed');
      expect(entity.id, tDto.id);
      expect(entity.traineeId, tDto.traineeId);
      expect(entity.photoType, PhotoType.before);
      expect(entity.storagePath, tDto.storagePath);
      expect(entity.month, 11);
      expect(entity.year, 2026);
      expect(entity.signedUrl, 'https://example.com/signed');
    });

    test('fromEntity converts domain entity back to DTO', () {
      final entity = tDto.toEntity();
      final dto = ProgressPhotoDto.fromEntity(entity);
      expect(dto, equals(tDto));
    });
  });
}

