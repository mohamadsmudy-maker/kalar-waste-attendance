import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/workshop/repair_requests_screen.dart';
import 'package:kalar_waste_attendance/services/repair_request_service.dart';
import 'package:kalar_waste_attendance/theme.dart';

Map<String, dynamic> _row(int id, String state, {String status = 'open', String desc = 'تایە', List events = const []}) => {
      'id': id,
      'vehicle_id': 1,
      'vehicle': 'کابیسەی 215',
      'plate': '12345',
      'driver': 'شۆفێر',
      'work_date': '2026-12-21',
      'status': status,
      'req_state': state,
      'urgent': id == 1,
      'description': desc,
      'created_by_name': 'شۆفێر',
      'created_at': '2026-12-21T08:00:00Z',
      'events': events,
      if (state == 'rejected') ...{'reject_reason': 'no_parts', 'reject_note': 'پارچەی نییە'},
    };

Future<void> _pump(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(412 * 2, 900 * 2);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(theme: AppTheme.light(), home: Directionality(textDirection: TextDirection.rtl, child: home)));
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  final old = RepairRequestService.loader;
  tearDown(() => RepairRequestService.loader = old);

  test('RepairRequest: دۆخەکان', () {
    expect(RepairRequest.fromMap(_row(1, 'new')).stage.$2, 'new');
    expect(RepairRequest.fromMap(_row(2, 'seen')).pending, isTrue);
    expect(RepairRequest.fromMap(_row(3, 'accepted')).pending, isFalse);
    final rej = RepairRequest.fromMap(_row(4, 'rejected', status: 'rejected'));
    expect(rej.stage.$2, 'rejected');
    expect(rej.rejectText, 'ئەشیا دەست ناکەوێت — پارچەی نییە');
    expect(RepairRequest.fromMap(_row(5, 'accepted', status: 'done')).stage.$2, 'done');
  });

  testWidgets('سندوقی داواکاری: چاوەڕێ + فلتەر', (t) async {
    RepairRequestService.loader = ({int? vehicle}) async => [
          RepairRequest.fromMap(_row(1, 'new', desc: 'تایە تەقیوە')),
          RepairRequest.fromMap(_row(2, 'accepted', desc: 'دەرگا')),
          RepairRequest.fromMap(_row(3, 'rejected', status: 'rejected', desc: 'شوشە')),
        ];
    await _pump(t, const RepairRequestsScreen());
    expect(find.text('تایە تەقیوە'), findsOneWidget);
    expect(find.text('دەرگا'), findsNothing); // لە «چاوەڕێ» نییە
    expect(find.byKey(const Key('rq-accept-1')), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('rq-f-rejected')));
    await t.tap(find.byKey(const Key('rq-f-rejected')));
    await t.pump();
    expect(find.text('شوشە'), findsOneWidget);
    expect(find.textContaining('ئەشیا دەست ناکەوێت'), findsOneWidget);
    expect(find.byKey(const Key('rq-accept-3')), findsNothing);
  });

  testWidgets('ڕەتکردنەوە: هۆ پێویستە', (t) async {
    RepairRequestService.loader = ({int? vehicle}) async => [RepairRequest.fromMap(_row(1, 'seen'))];
    await _pump(t, const RepairRequestsScreen());
    await t.tap(find.byKey(const Key('rq-reject-1')));
    await t.pumpAndSettle();
    expect(find.text('هۆکە هەڵبژێرە'), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('rq-reason-other')));
    await t.tap(find.byKey(const Key('rq-reason-other')));
    await t.pump();
    expect(find.text('هۆکە هەڵبژێرە'), findsOneWidget); // «تر» بێ تێبینی بەس نییە
    await t.enterText(find.byKey(const Key('rq-reject-note')), 'دەچێتە دەرەوە');
    await t.pump();
    expect(find.text('ڕەتبکەوە و بنێرە بۆ شۆفێر'), findsOneWidget);
  });

  testWidgets('مێژوو: هەنگاوەکان دەردەکەون', (t) async {
    final r = RepairRequest.fromMap(_row(2, 'accepted', events: [
      {'at': '2026-12-21T08:00:00Z', 'kind': 'created', 'by': 'شۆفێر', 'note': 'بریک'},
      {'at': '2026-12-21T09:00:00Z', 'kind': 'seen', 'by': 'وەرشە'},
      {'at': '2026-12-21T09:05:00Z', 'kind': 'accepted', 'by': 'وەرشە'},
    ]));
    await _pump(t, Builder(builder: (c) => TextButton(onPressed: () => showRepairTimeline(c, r), child: const Text('go'))));
    await t.tap(find.text('go'));
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400)); // پەیجە، نەک پەنجەرە
    expect(find.text('داواکاری نێردرا'), findsOneWidget);
    expect(find.text('وەرشە بینی'), findsOneWidget);
    expect(find.text('وەرشە قبوڵی کرد'), findsOneWidget);
  });

  testWidgets('پەڕەی تەواو: زانیاری، مێژوو و بڕیار', (t) async {
    final r = RepairRequest.fromMap({
      ..._row(2, 'seen', desc: 'کارەبا، پاتری، زەیت و ماتۆڕ'),
      'seen_at': '2026-12-21T09:00:00Z',
      'seen_by': 'وەرشە',
      'events': [
        {'at': '2026-12-21T08:00:00Z', 'kind': 'created', 'by': 'شۆفێر', 'note': 'x'},
        {'at': '2026-12-21T09:00:00Z', 'kind': 'seen', 'by': 'وەرشە'},
      ],
    });
    String? result;
    await _pump(
      t,
      Builder(
        builder: (c) => TextButton(
          onPressed: () async => result = await openRepairRequest(c, r, canDecide: true, canFix: true),
          child: const Text('go'),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.text('کارەبا، پاتری، زەیت و ماتۆڕ'), findsOneWidget);
    expect(find.text('وردەکاری'), findsOneWidget);
    expect(find.text('وەرشە بینی'), findsWidgets);
    expect(find.byKey(const Key('rqp-accept')), findsOneWidget);
    expect(find.byKey(const Key('rqp-reject')), findsOneWidget);
    await t.tap(find.byKey(const Key('rqp-fix')));
    await t.pumpAndSettle();
    expect(result, 'fix');
  });

  testWidgets('پەڕەی تەواو: شۆفێر دوگمەی بڕیاری نییە', (t) async {
    final r = RepairRequest.fromMap(_row(3, 'accepted'));
    await _pump(t, RepairRequestPage(r: r));
    expect(find.byKey(const Key('rqp-accept')), findsNothing);
    expect(find.byKey(const Key('rqp-fix')), findsNothing);
  });

  test('RepairRequest: وێنەی کێشە', () {
    expect(RepairRequest.fromMap({..._row(1, 'new'), 'problem_photo': 'u/1.jpg'}).photo, 'u/1.jpg');
    expect(RepairRequest.fromMap(_row(1, 'new')).photo, isNull);
  });
}
