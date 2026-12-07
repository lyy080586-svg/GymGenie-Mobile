import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/features/owner/data/owner_management_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late SupabaseClient client;
  late OwnerManagementService service;

  setUp(() {
    // The invalid-input cases below return before making any network request.
    client = SupabaseClient('http://127.0.0.1:54321', 'local-test-key');
    service = OwnerManagementService(client);
  });

  tearDown(() => client.dispose());

  Future<void> create({
    String email = 'trainee@example.com',
    String password = 'temporary-password',
    String name = 'Trainee Example',
    DateTime? start,
    DateTime? end,
  }) =>
      service.createTrainee(
        email: email,
        password: password,
        fullName: name,
        phone: '',
        startDate: start ?? DateTime(2026, 1, 1),
        endDate: end ?? DateTime(2026, 2, 1),
      );

  test('rejects invalid trainee email before account provisioning', () async {
    await expectLater(
      create(email: 'not-an-email'),
      throwsA(isA<OwnerWorkflowFailure>().having(
        (failure) => failure.message,
        'message',
        contains('valid email'),
      )),
    );
  });

  test('rejects short temporary passwords before account provisioning',
      () async {
    await expectLater(
      create(password: 'short'),
      throwsA(isA<OwnerWorkflowFailure>().having(
        (failure) => failure.message,
        'message',
        contains('8 characters'),
      )),
    );
  });

  test('rejects reversed subscription dates before account provisioning',
      () async {
    await expectLater(
      create(start: DateTime(2026, 3, 1), end: DateTime(2026, 2, 1)),
      throwsA(isA<OwnerWorkflowFailure>().having(
        (failure) => failure.message,
        'message',
        contains('on or after'),
      )),
    );
  });
}
