import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/outbox.dart';
import 'package:kalar_waste_attendance/services/store_lot_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  setUp(() async {
    Outbox.memoryStore = {};
    Outbox.failed.value = const [];
    Outbox.pending.value = 0;
  });

  test('offline work is queued, sent in order later, and rejections are reported', () async {
    final sent = <String>[];
    var online = false;
    Outbox.debugSender = (op) async {
      if (!online) throw const SocketException('Network is unreachable');
      sent.add(op.label);
      return op.label.contains('زۆر') ? 'short' : 'ok';
    };
    Outbox.describe = (c, _) => c == 'short' ? 'ئەوەندە لە مەخزەن نییە' : c;

    // ١) بێ ئینتەرنێت: هەڵدەگیرێت و نرخی «queued» دەگەڕێتەوە
    final r1 = await Outbox.run<String>(
      online: () async => throw const SocketException('Failed host lookup'),
      label: 'لێبڕین • 5000',
      call: {'insert': 'adjustments', 'row': {'amount': 5000}},
      photo: Uint8List.fromList([1, 2, 3]),
      photoBucket: 'complaints',
      photoPath: 'fines/1/x.jpg',
      queued: 'queued',
    );
    expect(r1, 'queued');
    await Outbox.run<String>(
      online: () async => throw const SocketException('Failed host lookup'),
      label: 'دانی کەرەستە زۆر',
      call: {'rpc': 'store_issue', 'params': {'p_qty': 99}},
      queued: 'queued',
    );
    expect(Outbox.pending.value, 2);
    final ops = await Outbox.list();
    expect(ops.first.photoB64, isNotNull);
    expect(ops.first.call['insert'], 'adjustments');

    // هەڵەی تر (نەک ئینتەرنێت) هەڵناگیرێت
    await expectLater(
      Outbox.run<String>(online: () async => throw Exception('forbidden'), label: 'x', call: const {}, queued: 'queued'),
      throwsException,
    );
    expect(Outbox.pending.value, 2);

    // ٢) هێشتا بێ ئینتەرنێت: هیچ نانێردرێت
    await Outbox.flush();
    expect(Outbox.pending.value, 2);

    // ٣) ئینتەرنێت گەڕایەوە: بە ڕیز دەنێردرێن؛ ڕەتکراوەکە پیشان دەدرێت
    online = true;
    await Outbox.flush();
    expect(sent, ['لێبڕین • 5000', 'دانی کەرەستە زۆر']);
    expect(Outbox.pending.value, 0);
    expect(Outbox.failed.value, [('دانی کەرەستە زۆر', 'ئەوەندە لە مەخزەن نییە')]);

    // ٤) ئۆنلاین: ڕاستەوخۆ دەنێردرێت
    expect(await Outbox.run<String>(online: () async => 'ok', label: 'y', call: const {}, queued: 'queued'), 'ok');
    expect(Outbox.pending.value, 0);

    await Outbox.clearFailed();
    expect(Outbox.failed.value, isEmpty);
    Outbox.debugSender = null;
  });

  test('a busy server does not reject kept work, but it cannot block the rest for ever', () async {
    addTearDown(() {
      Outbox.debugSender = null;
      Outbox.patienceWithServer = const Duration(minutes: 30);
    });
    final sent = <String>[];
    var busy = true;
    Outbox.debugSender = (op) async {
      if (busy && op.label == 'یەکەم') throw const PostgrestException(message: 'timeout', code: '57014');
      sent.add(op.label);
      return 'ok';
    };
    for (final l in ['یەکەم', 'دووەم']) {
      await Outbox.add(label: l, call: const {'rpc': 'store_issue', 'params': {}});
    }
    expect(await Outbox.flush(), isFalse);
    expect(Outbox.pending.value, 2, reason: 'both wait, in order');
    expect(Outbox.failed.value, isEmpty);
    busy = false;
    expect(await Outbox.flush(), isTrue);
    expect(sent, ['یەکەم', 'دووەم']);

    // هەرگیز سەرناکەوێت: دوای ماوەیەک دەچێتە لیستی ڕەتکراوەکان
    sent.clear();
    busy = true;
    Outbox.patienceWithServer = Duration.zero;
    for (final l in ['یەکەم', 'دووەم']) {
      await Outbox.add(label: l, call: const {'rpc': 'store_issue', 'params': {}});
    }
    await Outbox.flush();
    expect(sent, ['دووەم']);
    expect(Outbox.pending.value, 0);
    expect(Outbox.failed.value.single.$1, 'یەکەم');
    await Outbox.clearFailed();
  });

  test('a lot hand-out without internet is queued as store_lot_give', () async {
    Outbox.debugSender = (op) async => throw const SocketException('Network is unreachable');
    await LotApi.queueGive(4, 55, 'دانی هێلەک بە کرێکاری ژمارە 55');
    final ops = await Outbox.list();
    expect(ops, hasLength(1));
    expect(ops.single.call['rpc'], 'store_lot_give');
    expect(ops.single.call['params'], {'p_lot': 4, 'p_worker': 55, 'p_reason': null});
    Outbox.debugSender = null;
  });
}
