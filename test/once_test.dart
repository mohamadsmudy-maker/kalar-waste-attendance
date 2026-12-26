// test/once_test.dart
//
// 🔂 ئینتەرنێتی لاواز: کارەکە گەیشت بەڵام وەڵامەکەی ون بوو. نابێت دوو جار تۆمار بێت.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/once.dart';
import 'package:kalar_waste_attendance/services/outbox.dart';
import 'package:kalar_waste_attendance/services/store_lot_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// سێرڤەرێکی ساختە بە هەمان ڕێسای فەنکشنی once
class _Server {
  final done = <String, dynamic>{};
  final recorded = <(String, Map<String, dynamic>)>[];

  /// وەڵامی چەند داواکاری ون دەبێت (کارەکە هەر تۆمار دەکرێت)
  int loseAnswers = 0;

  /// وەڵامی هەر کارێک
  dynamic Function(String job, Map<String, dynamic> args) answer = (_, _) => 'ok';

  Future<dynamic> call(String fn, Map<String, dynamic> p) async {
    expect(fn, 'once');
    final key = p['p_key'] as String, job = p['p_job'] as String;
    if (!done.containsKey(key)) {
      final r = answer(job, p['p_args'] as Map<String, dynamic>);
      final status = r is Map && job != 'adjustments' ? r['status'] : 'ok';
      if (r is String && r != 'ok' || status != 'ok') return r;
      recorded.add((job, p['p_args'] as Map<String, dynamic>));
      done[key] = r;
    }
    if (loseAnswers > 0) {
      loseAnswers--;
      throw const SocketException('Connection reset by peer');
    }
    return done[key];
  }
}

void main() {
  late _Server server;
  setUp(() {
    server = _Server();
    Once.reset();
    Once.debugRpc = server.call;
    Outbox.memoryStore = {};
    Outbox.pending.value = 0;
    Outbox.failed.value = const [];
  });
  tearDown(() {
    Once.debugRpc = null;
    Outbox.memoryStore = null;
  });

  Future<dynamic> never() async => fail('the old way must not be used');

  test('keys are proper random uuids', () {
    final keys = {for (var i = 0; i < 200; i++) Once.newKey()};
    expect(keys.length, 200);
    expect(keys.every(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$').hasMatch), isTrue);
  });

  Future<String> receive(String key, {Duration? slow}) => Outbox.run<String>(
        key: key,
        label: 'هاتن',
        call: {'rpc': 'store_receive', 'params': {'p_item': 1, 'p_qty': 5}},
        queued: 'queued',
        online: () async {
          final r = await Once.send('store_receive', {'p_item': 1, 'p_qty': 5}, key: key, plain: never);
          if (slow != null) await Future<void>.delayed(slow);
          return '$r';
        },
      );

  test('the answer was lost: kept, sent again, recorded once', () async {
    server.loseAnswers = 1;
    expect(await receive(Once.newKey()), 'queued');
    expect(server.recorded.length, 1, reason: 'it did reach the server');
    expect(Outbox.pending.value, 1);
    expect(await Outbox.flush(), isTrue);
    expect(server.recorded.length, 1, reason: 'sending it again records nothing');
    expect(Outbox.pending.value, 0);
    expect(Outbox.failed.value, isEmpty, reason: 'and the worker sees no error');
  });

  test('a late answer (after the 25 seconds the app waits) is not a second record', () async {
    Outbox.patience = const Duration(milliseconds: 40);
    addTearDown(() => Outbox.patience = const Duration(seconds: 25));
    expect(await receive(Once.newKey(), slow: const Duration(milliseconds: 120)), 'queued');
    expect(await Outbox.flush(), isTrue);
    expect(server.recorded.length, 1);
    expect(Outbox.pending.value, 0);
    await Future<void>.delayed(const Duration(milliseconds: 120));
  });

  test('two separate jobs with the same content are two records', () async {
    expect(await receive(Once.newKey()), 'ok');
    expect(await receive(Once.newKey()), 'ok');
    expect(server.recorded.length, 2, reason: 'a driver may log one trip twice');
  });

  test('a fine waiting for approval is not taken for a refusal', () async {
    server.answer = (_, _) => {'id': 7, 'status': 'pending'};
    await Outbox.add(
        key: Once.newKey(), label: 'ئیزافی', call: {'insert': 'adjustments', 'row': {'worker_id': 1, 'amount': 5000}});
    await Outbox.flush();
    expect(server.recorded.single.$1, 'adjustments');
    expect(Outbox.failed.value, isEmpty);
  });

  test('direct jobs: pressing the button again after a lost answer', () async {
    server.answer = (_, _) => {'status': 'ok', 'id': 3};
    server.loseAnswers = 1;
    await expectLater(LotApi.create(1, 2, 30, ''), throwsA(isA<SocketException>()));
    expect((await LotApi.create(1, 2, 30, ''))['status'], 'ok');
    expect(server.recorded.length, 1, reason: 'one lot of 30, not two');
    // ژمارەیەکی تر، یان هەمان ژمارە دوای وەڵام: کارێکی نوێیە
    await LotApi.create(1, 2, 20, '');
    await LotApi.create(1, 2, 30, '');
    expect(server.recorded.length, 3);
  });

  test('a refused job may be tried again with the same content', () async {
    var stock = 0;
    server.answer = (_, a) => {'status': stock >= (a['p_qty'] as int) ? 'ok' : 'short'};
    expect((await LotApi.create(1, 2, 30, ''))['status'], 'short');
    stock = 50;
    expect((await LotApi.create(1, 2, 30, ''))['status'], 'ok');
    expect(server.recorded.length, 1);
  });

  test('scan with a lost answer, then kept for later: the worker gets one piece', () async {
    server.answer = (_, _) => {'status': 'ok', 'remaining': 9};
    server.loseAnswers = 1;
    await expectLater(LotApi.give(4, 55, null), throwsA(isA<SocketException>()));
    await LotApi.queueGive(4, 55, 'دان');
    await Outbox.flush();
    expect(server.recorded.length, 1);
    expect(Outbox.failed.value, isEmpty);
    // پارچەیەکی تر بە هەمان کرێکار دواتر: کارێکی نوێیە
    await LotApi.give(4, 55, null);
    expect(server.recorded.length, 2);
  });

  test('a server without once(): everything works the old way', () async {
    var asked = 0, old = 0;
    Once.debugRpc = (_, _) async {
      asked++;
      throw const PostgrestException(message: 'Could not find the function public.once', code: 'PGRST202');
    };
    Future<dynamic> plain() async {
      old++;
      return 'ok';
    }

    expect(await Once.send('store_receive', const {}, key: Once.newKey(), plain: plain), 'ok');
    expect(await Once.send('store_receive', const {}, key: Once.newKey(), plain: plain), 'ok');
    expect((asked, old), (1, 2), reason: 'asked once, then straight to the old way');
  });

  test('jobs kept by the old version of the app are still read', () {
    final op = OutboxOp.fromJson({'id': '1', 'label': 'x', 'call': {'rpc': 'store_receive', 'params': {}}, 'at': '2026-12-26T05:00:00', 'uid': 'u'});
    expect(op.key, isNull);
    expect(OutboxOp.fromJson({...op.toJson(), 'key': 'k'}).key, 'k');
  });
}
