import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/offline_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException, PostgrestException;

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
    OfflineCache.offline.value = false; // ئینتەرنێت گەڕایەوە
    await OfflineCache.fetch('teams', () async => []);
    expect(OfflineCache.offline.value, isFalse, reason: 'back online');
  });

  test('offline with nothing saved: the error is shown', () async {
    expect(() => OfflineCache.fetch('never', () async => throw const SocketException('x')), throwsA(isA<SocketException>()));
  });

  test('known offline: the saved copy at once, without waiting for the network', () async {
    await OfflineCache.fetch('teams', () async => [{'key': 'st'}]);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    OfflineCache.offline.value = true;
    addTearDown(() => OfflineCache.offline.value = false);
    final b = await OfflineCache.fetch('teams', () async => fail('must not wait for the network'));
    expect((b as List).first['key'], 'st');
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

  test('a submission saved while an older one is being sent is not lost', () async {
    final sent = <String>[];
    OfflineQueue.sender = (s) async {
      sent.add('${s.shift}${s.absent}');
      if (s.shift == 'morning' && sent.length == 1) {
        // لە کاتی ناردندا چاودێر لیستێکی تر (و ڕاستکراوەی بەیانی) پاشەکەوت دەکات
        await OfflineQueue.add(PendingSubmission(
            team: 'street', shift: 'evening', absent: [7], date: '2026-11-27', savedAt: DateTime(2026, 11, 27, 18)));
        await OfflineQueue.add(PendingSubmission(
            team: 'street', shift: 'morning', absent: [9], date: '2026-11-27', savedAt: DateTime(2026, 11, 27, 9)));
      }
      return 'ok';
    };
    await OfflineQueue.add(PendingSubmission(
        team: 'street', shift: 'morning', absent: [1], date: '2026-11-27', savedAt: DateTime(2026, 11, 27, 8)));
    await OfflineQueue.flush();
    expect(OfflineQueue.pending.value, 2, reason: 'both new ones are still waiting');
    await OfflineQueue.flush();
    expect(sent, ['morning[1]', 'evening[7]', 'morning[9]']);
    expect(OfflineQueue.pending.value, 0);
  });

  test('temporary: a busy server or an expired sign-in, not a refusal', () {
    for (final e in <Object>[
      const SocketException('Failed host lookup'),
      const AuthException('Invalid Refresh Token'),
      for (final c in ['57014', '40P01', '53300', '55P03', '08006', 'PGRST003', 'PGRST301', '500', '503', '429', '401'])
        PostgrestException(message: 'x', code: c),
    ]) {
      expect(isTemporaryError(e), isTrue, reason: '$e');
    }
    for (final e in <Object>[
      Exception('forbidden'),
      const PostgrestException(message: 'x'),
      for (final c in ['P0001', '23514', '22P02', '42501', 'PGRST202', '400', '403', '404'])
        PostgrestException(message: 'x', code: c),
    ]) {
      expect(isTemporaryError(e), isFalse, reason: '$e');
    }
  });

  test('a kept list survives a busy server; only a real refusal drops it', () async {
    Object? fail = const PostgrestException(message: 'canceling statement due to statement timeout', code: '57014');
    final sent = <List<int>>[];
    OfflineQueue.sender = (s) async {
      if (fail case final e?) throw e;
      sent.add(s.absent);
      return 'ok';
    };
    OfflineQueue.lastResult.value = null;
    await OfflineQueue.add(PendingSubmission(
        team: 'street', shift: 'morning', absent: [2], date: '2026-12-27', savedAt: DateTime(2026, 12, 27, 8)));
    await OfflineQueue.flush();
    expect(OfflineQueue.pending.value, 1, reason: 'kept: the server did not refuse it');
    expect(OfflineQueue.lastResult.value, isNull, reason: 'nothing to tell the supervisor yet');
    fail = null;
    await OfflineQueue.flush();
    expect(sent, [
      [2],
    ]);
    expect(OfflineQueue.pending.value, 0);

    fail = const PostgrestException(message: 'bad data', code: '23514');
    await OfflineQueue.add(PendingSubmission(
        team: 'street', shift: 'morning', absent: [3], date: '2026-12-27', savedAt: DateTime(2026, 12, 27, 9)));
    await OfflineQueue.flush();
    expect(OfflineQueue.pending.value, 0);
    expect(OfflineQueue.lastResult.value, ('street/morning', 'error'));
  });
}
