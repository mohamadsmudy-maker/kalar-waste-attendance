import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/offline_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('online: saved; offline: the saved copy is shown', () async {
    final a = await OfflineCache.fetch('teams', () async => [{'key': 'street', 'name': 'سەر جادە'}]);
    expect(a, hasLength(1));
    expect(OfflineCache.offline.value, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    final b = await OfflineCache.fetch('teams', () async => throw const SocketException('Failed host lookup'));
    expect((b as List).first['name'], 'سەر جادە');
    expect(OfflineCache.offline.value, isTrue);
    await OfflineCache.fetch('teams', () async => []);
    expect(OfflineCache.offline.value, isFalse, reason: 'back online');
  });

  test('offline with nothing saved: the error is shown', () async {
    expect(() => OfflineCache.fetch('never', () async => throw const SocketException('x')), throwsA(isA<SocketException>()));
  });

  test('server errors (not network) are never hidden by the cache', () async {
    await OfflineCache.fetch('me', () async => {'role': 'worker'});
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(() => OfflineCache.fetch('me', () async => throw Exception('permission denied')), throwsException);
  });

  test('queued submissions are sent when the internet is back, newest per team/shift', () async {
    var online = false;
    final sent = <List<int>>[];
    OfflineQueue.sender = (s) async {
      if (!online) throw const SocketException('offline');
      sent.add(s.absent);
      return 'ok';
    };
    final now = DateTime.now();
    await OfflineQueue.add(PendingSubmission(team: 'street', shift: 'morning', absent: [1], date: '2026-11-26', savedAt: now));
    await OfflineQueue.add(PendingSubmission(team: 'street', shift: 'morning', absent: [1, 2], date: '2026-11-26', savedAt: now));
    expect(OfflineQueue.pending.value, 1, reason: 'the second replaces the first');
    await OfflineQueue.flush();
    expect(OfflineQueue.pending.value, 1, reason: 'still offline');
    online = true;
    await OfflineQueue.flush();
    expect(sent, [
      [1, 2],
    ]);
    expect(OfflineQueue.pending.value, 0);
    expect(OfflineQueue.lastResult.value, ('street/morning', 'ok'));
  });
}
