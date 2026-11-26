// test/auth_service_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/auth_service.dart';

void main() {
  test('phone numbers are normalised', () {
    expect(AuthService.normalizePhone('07701234567'), '07701234567');
    expect(AuthService.normalizePhone('+964 770 123 4567'), '07701234567');
    expect(AuthService.normalizePhone('00964-7701234567'), '07701234567');
    expect(AuthService.normalizePhone('٠٧٧٠١٢٣٤٥٦٧'), '07701234567');
    expect(AuthService.normalizePhone('7701234567'), '07701234567');
    expect(AuthService.normalizePhone('0770123'), isNull);
    expect(AuthService.normalizePhone('abc'), isNull);
  });

  test('phone becomes an internal email', () {
    expect(AuthService.emailFor('07701234567'), '07701234567@kalar-waste.app');
  });
}
