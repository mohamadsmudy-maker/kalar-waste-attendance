// test/server_clock_test.dart
//
// کاتی مۆبایل دەستکاری بکرێت، ئەپ هەر کاتی سێرڤەر بەکاردێنێت.
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/duty_service.dart';
import 'package:kalar_waste_attendance/services/server_clock.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late DateTime phone;
  final server = DateTime.utc(2026, 11, 23, 2, 30); // 5:30 ی بەیانی بە کاتی عێراق

  setUp(() {
    ServerClock.reset();
    phone = DateTime.utc(2026, 11, 23, 4, 30); // مۆبایل ٢ کاتژمێر لە پێشە
    ServerClock.deviceNow = () => phone;
  });
  tearDown(ServerClock.reset);

  test('before any sync the phone clock is used and marked untrusted', () {
    expect(ServerClock.trusted, isFalse);
    expect(ServerClock.now(), phone);
  });

  test('after sync the server time is used, not the phone', () {
    ServerClock.set(server);
    expect(ServerClock.trusted, isTrue);
    expect(ServerClock.now().toUtc().difference(server).inSeconds.abs(), lessThan(2));
    expect(ServerClock.phoneClockWrong, isTrue);
    expect(ServerClock.skew!.inHours, 2);
  });

  test('moving the phone clock back (to look early) changes nothing', () {
    ServerClock.set(server);
    phone = phone.subtract(const Duration(hours: 1));
    expect(ServerClock.now().toUtc().difference(server).inSeconds.abs(), lessThan(2));
  });

  test('if the phone slept, the real elapsed time is still counted', () {
    ServerClock.set(server);
    phone = phone.add(const Duration(minutes: 20)); // Stopwatch وەستا بوو، کاتی مۆبایل ڕۆیشت
    expect(ServerClock.now().toUtc().difference(server).inMinutes, 20);
  });

  test('events carry the server time and say so', () async {
    SharedPreferences.setMockInitialValues({});
    final duty = DutyService.instance;
    await duty.resetForTest();
    final sent = <Map<String, dynamic>>[];
    DutyService.poster = (events) async {
      sent.addAll(events);
      return DutyPosted(events.length);
    };
    ServerClock.set(server);
    await duty.debugStartWithoutGps('morning');
    final at = DateTime.parse(sent.single['at'] as String);
    expect(at.difference(server).inSeconds.abs(), lessThan(2), reason: 'not the phone time (2 hours ahead)');
    expect(sent.single['trusted'], isTrue);
  });
}
