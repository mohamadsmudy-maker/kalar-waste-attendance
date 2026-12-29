// test/purge_test.dart
//
// 🗑 سڕینەوەی مانگە کۆنەکان: بێ یەدەگی ئەمڕۆ هیچ ناسڕدرێتەوە، و دەبێت مانگەکە بنووسرێت.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/purge_screen.dart';
import 'package:kalar_waste_attendance/services/purge_service.dart';

PurgeInfo _info({required bool backup}) => PurgeInfo.fromJson({
      'now': '2026-12-29T10:00:00Z',
      'backup': backup ? {'at': '2026-12-29T08:00:00Z', 'by': 'بەڕێوەبەر'} : null,
      'months': [
        {'month': '2026-07-01', 'rows': 900, 'closed': true, 'allowed': true},
        {'month': '2026-11-01', 'rows': 950, 'closed': true, 'allowed': false},
        {'month': '2026-12-01', 'rows': 800, 'closed': false, 'allowed': false},
      ],
    });

Future<void> _show(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(home: PurgeScreen()));
  await tester.pumpAndSettle();
}

void main() {
  final loader = PurgeService.loader, purge = PurgeService.purge;
  tearDown(() {
    PurgeService.loader = loader;
    PurgeService.purge = purge;
  });

  test('a backup counts only for 24 hours', () {
    expect(_info(backup: true).backupFresh, isTrue);
    final old = PurgeInfo.fromJson({'now': '2026-12-29T10:00:00Z', 'backup': {'at': '2026-12-28T09:00:00Z'}, 'months': []});
    expect(old.backupFresh, isFalse);
    expect(_info(backup: true).months.first.code, '2026-07');
  });

  testWidgets('without a fresh backup nothing can be deleted', (tester) async {
    PurgeService.loader = () async => _info(backup: false);
    await _show(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('سەرەتا یەدەگێکی تەواو بگرە'), findsOneWidget);
    expect(find.textContaining('پێویستی بە یەدەگی ئەمڕۆیە'), findsOneWidget);
    expect(find.byIcon(Icons.delete_forever_rounded), findsNothing);
  });

  testWidgets('an old closed month is deleted after typing it', (tester) async {
    DateTime? asked;
    String? typed;
    PurgeService.loader = () async => _info(backup: true);
    PurgeService.purge = (m, c) async {
      asked = m;
      typed = c;
      return {'ok': true, 'total': 1234};
    };
    await _show(tester);
    expect(find.textContaining('مووچەی دانەخراوە'), findsOneWidget);
    expect(find.textContaining('هێشتا نوێیە'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('purge-2026-07')));
    await tester.pumpAndSettle();
    final go = find.byKey(const Key('purge-go'));
    expect(tester.widget<FilledButton>(go).onPressed, isNull, reason: 'the month is not typed yet');
    await tester.enterText(find.byKey(const Key('purge-confirm')), '2026-07');
    await tester.pump();
    await tester.tap(go);
    await tester.pumpAndSettle();
    expect(asked, DateTime(2026, 7));
    expect(typed, '2026-07');
    expect(find.textContaining('1234 ڕیز'), findsOneWidget);
  });
}
