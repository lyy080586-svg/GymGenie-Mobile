import 'package:flutter_test/flutter_test.dart';
import 'package:gym_genie/features/settings/data/profile_information_service.dart';

void main() {
  test('requires a non-empty, bounded name', () {
    expect(ProfileInformationService.validateFullName('  '), isNotNull);
    expect(
      ProfileInformationService.validateFullName(List.filled(121, 'A').join()),
      isNotNull,
    );
    expect(ProfileInformationService.validateFullName('  مريم أحمد  '), isNull);
  });

  test('accepts blank optional phone and common Arabic/English formats', () {
    expect(ProfileInformationService.validatePhone(''), isNull);
    expect(ProfileInformationService.validatePhone('+20 10 1234 5678'), isNull);
    expect(ProfileInformationService.validatePhone('٠١٠١٢٣٤٥٦٧٨'), isNull);
    expect(ProfileInformationService.validatePhone('phone'), isNotNull);
    expect(ProfileInformationService.validatePhone('+++++'), isNotNull);
  });
}
