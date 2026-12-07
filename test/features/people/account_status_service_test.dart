import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/features/people/data/account_status_service.dart';

void main() {
  test('confirms only a successful matching Edge Function response', () {
    expect(
      AccountStatusService.parseResponse(
        status: 200,
        data: {'success': true, 'is_active': false},
        requestedActive: false,
      ).confirmed,
      isTrue,
    );
    expect(
      AccountStatusService.parseResponse(
        status: 200,
        data: {'success': true, 'is_active': true},
        requestedActive: false,
      ).confirmed,
      isFalse,
    );
    expect(
      AccountStatusService.parseResponse(
        status: 200,
        data: {'message': 'accepted'},
        requestedActive: true,
      ).confirmed,
      isFalse,
    );
  });

  test('maps authorization and unresolved transition responses', () {
    expect(
      AccountStatusService.parseResponse(
        status: 403,
        data: {'error': 'Forbidden'},
        requestedActive: true,
      ).failure,
      AccountStatusFailure.authorization,
    );
    expect(
      AccountStatusService.parseResponse(
        status: 423,
        data: {'error': 'Reconciliation required'},
        requestedActive: true,
      ).failure,
      AccountStatusFailure.conflict,
    );
  });
}
