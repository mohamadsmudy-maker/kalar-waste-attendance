// test/held_shift_test.dart
//
// 🛟 شەفتی ڕاگیراو: کەم کەس دەستیان پێ کردبوو، بۆیە کەس خۆکار ئامادەنەبوو نەکراوە.
// سەرپەرشتیار بۆ هەر ناوێک دەڵێت «هات» یان «نەهات»؛ هیچ وەڵامێک لە پێشەوە دانەنراوە.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/admin_alerts_page.dart';
import 'package:kalar_waste_attendance/screens/admin/alert_switches.dart';
import 'package:kalar_waste_attendance/screens/admin/duty_review_screen.dart';
import 'package:kalar_waste_attendance/services/admin_tools.dart';
import 'package:kalar_waste_attendance/services/duty_review.dart';
import 'package:kalar_waste_attendance/services/features.dart';

final now = DateTime.now();
final today = DateTime(now.year, now.month, now.day);

HeldShift shift({List<({int id, String name, bool driver})>? people, bool closed = false, int expected = 9}) => HeldShift(
      team: 'market',
      shift: 'evening',
      teamName: 'ناوبازاڕ',
      shiftName: 'ئێواران',
      day: today,
      start: DateTime(today.year, today.month, today.day, 13, 30),
      expected: expected,
      closed: closed,
      people: people ??
          const [
            (id: 11, name: 'ئەحمەد', driver: true),
            (id: 12, name: 'کەریم', driver: false),
            (id: 13, name: 'سەلام', driver: false),
          ],
    );

/// سێرڤەرێکی ساختە: دوای بڕیار شەفتەکە لە لیستەکە نامێنێت
class Fake {
  Fake(this.held);
  List<HeldShift> held;
  final log = <(String, Set<int>)>[];
  String answer = 'ok';
  Object? error;

  void install() {
    final (load, holds, decide) = (DutyReviewApi.load, DutyReviewApi.holds, DutyReviewApi.decide);
    addTearDown(() {
      DutyReviewApi.load = load;
      DutyReviewApi.holds = holds;
      DutyReviewApi.decide = decide;
    });
    DutyReviewApi.load = (_, _) async => const [];
    DutyReviewApi.holds = () async => error == null ? held : throw error!;
    DutyReviewApi.decide = (h, absent) async {
      log.add((h.key, absent));
      if (answer == 'ok') held = [];
      return answer;
    };
  }
}

Future<Fake> open(WidgetTester t, List<HeldShift> held, {Object? error, Size size = const Size(420, 1600), double text = 1}) async {
  final f = Fake(held)
    ..error = error
    ..install();
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(text)),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: DutyReviewScreen(teams: const [], shifts: const [], areas: () async => const []),
      ),
    ),
  ));
  await t.pumpAndSettle();
  return f;
}

Finder card(HeldShift h) => find.byKey(ValueKey('held-${h.key}'));
Finder decideButton(HeldShift h) => find.byKey(ValueKey('held-open-${h.key}'));
bool canSave(WidgetTester t) => t
    .widgetList<ButtonStyleButton>(
        find.descendant(of: find.byKey(const Key('held-save')), matching: find.bySubtype<ButtonStyleButton>(), matchRoot: true))
    .any((b) => b.onPressed != null);

void main() {
  test('server answer → held shift', () {
    final h = HeldShift.fromMap({
      'team': 'market',
      'team_name': 'ناوبازاڕ',
      'shift': 'evening',
      'shift_name': 'ئێواران',
      'day': '2026-12-28',
      'start': '2026-12-28T10:30:00+00:00',
      'expected': 9,
      'closed': false,
      'people': [
        {'id': 11, 'name': 'ئەحمەد', 'job': 'driver'},
        {'id': 12, 'name': 'کەریم', 'job': 'worker'},
      ],
    });
    expect((h.key, h.expected, h.closed, h.start), ('market/evening/2026-12-28', 9, false, DateTime.utc(2026, 12, 28, 10, 30).toLocal()));
    expect([for (final p in h.people) (p.id, p.driver)], [(11, true), (12, false)]);
    expect(HeldShift.fromMap(const {'team': 'x', 'shift': 'y', 'day': '2026-12-28'}).people, isEmpty);
  });

  testWidgets('says why nobody was marked absent, and asks who came', (t) async {
    final h = shift();
    await open(t, [h]);
    expect(find.descendant(of: card(h), matching: find.text('ناوبازاڕ • ئێواران')), findsOneWidget);
    expect(find.textContaining('3 لە 9 کەس دەستیان بە کار نەکردووە'), findsOneWidget);
    await t.tap(decideButton(h));
    await t.pumpAndSettle();
    expect(find.text('کێ هاتبوو؟'), findsWidgets);
    for (final p in h.people) {
      expect(find.text(p.name), findsOneWidget);
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('nothing is chosen beforehand: every name needs an answer', (t) async {
    final h = shift();
    final f = await open(t, [h]);
    await t.tap(decideButton(h));
    await t.pumpAndSettle();
    expect(find.text('هێشتا 3 کەس دیاری نەکراوە'), findsOneWidget);
    expect(canSave(t), isFalse);
    await t.tap(find.byKey(const Key('held-came-11')));
    await t.pump();
    await t.tap(find.byKey(const Key('held-absent-12')));
    await t.pump();
    expect(find.text('هێشتا 1 کەس دیاری نەکراوە'), findsOneWidget);
    expect(canSave(t), isFalse);
    await t.tap(find.byKey(const Key('held-absent-13')));
    await t.pump();
    expect(find.text('تۆمارکردن (1 هات، 2 نەهات)'), findsOneWidget);
    // گۆڕینی بڕیار پێش تۆمارکردن
    await t.tap(find.byKey(const Key('held-came-13')));
    await t.pump();
    expect(find.text('تۆمارکردن (2 هات، 1 نەهات)'), findsOneWidget);
    await t.tap(find.byKey(const Key('held-save')));
    await t.pumpAndSettle();
    expect(find.text('1 کەس نەهاتبوون؟'), findsOneWidget, reason: 'an absence costs a day of pay: asks once more');
    expect(f.log, isEmpty);
    await t.tap(find.text('تۆمارکردن'));
    await t.pumpAndSettle();
    expect(f.log.single.$1, h.key);
    expect(f.log.single.$2, {12});
    expect(card(h), findsNothing, reason: 'decided: gone from the page');
    await t.pump(const Duration(seconds: 6));
    expect(t.takeException(), isNull);
  });

  testWidgets('«everyone came» saves at once; going back saves nothing', (t) async {
    final h = shift();
    final f = await open(t, [h]);
    await t.tap(decideButton(h));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('held-all-absent')));
    await t.pump();
    await t.tap(find.byKey(const Key('held-save')));
    await t.pumpAndSettle();
    await t.tap(find.text('پاشگەزبوونەوە'));
    await t.pumpAndSettle();
    expect(f.log, isEmpty);
    expect(card(h), findsOneWidget);

    await t.tap(decideButton(h));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('held-all-came')));
    await t.pump();
    await t.tap(find.byKey(const Key('held-save')));
    await t.pumpAndSettle();
    expect(f.log.single.$2, isEmpty);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('someone else decided it, or the month is closed', (t) async {
    final h = shift();
    final f = await open(t, [h]);
    f.answer = 'done';
    await t.tap(decideButton(h));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('held-all-came')));
    await t.pump();
    await t.tap(find.byKey(const Key('held-save')));
    await t.pumpAndSettle();
    expect(find.textContaining('پێشتر بڕیاری لەسەر دراوە'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    await t.pumpWidget(const SizedBox());

    final c = shift(closed: true);
    await open(t, [c]);
    expect(find.textContaining('مانگەکە داخراوە'), findsOneWidget);
    expect(t.widget<FilledButton>(decideButton(c)).onPressed, isNull);
  });

  testWidgets('everyone got a record in the meantime: only the notice is closed', (t) async {
    final h = shift(people: const []);
    final f = await open(t, [h]);
    await t.tap(find.text('داخستن'));
    await t.pumpAndSettle();
    expect(f.log.single.$2, isEmpty);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('no answer about held shifts does not break the page', (t) async {
    await open(t, const [], error: Exception('offline'));
    expect(find.text('هیچ هاتنێک چاوەڕێی بڕیار نییە'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('the empty page mentions lateness only while the 30-minute rule is off', (t) async {
    await open(t, const []);
    expect(find.textContaining('درەنگ هات'), findsNothing);
    await t.pumpWidget(const SizedBox());
    FeatureService.current.value = const Features({'late_is_absent': false});
    addTearDown(() => FeatureService.current.value = const Features());
    await open(t, const []);
    expect(find.textContaining('درەنگ هات'), findsOneWidget);
  });

  testWidgets('fits a small phone with large text, and a computer', (t) async {
    final h = shift(people: [
      for (var i = 0; i < 14; i++) (id: 20 + i, name: 'کرێکارێکی ناو زۆر درێژ بۆ تاقیکردنەوە $i', driver: i == 0),
    ]);
    for (final (size, text) in [(const Size(320, 640), 1.6), (const Size(1366, 768), 1.0)]) {
      await open(t, [h], size: size, text: text);
      await t.ensureVisible(decideButton(h));
      await t.pumpAndSettle();
      await t.tap(decideButton(h));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('held-save')), findsOneWidget);
      await t.scrollUntilVisible(find.byKey(const Key('held-absent-33')), 200,
          scrollable: find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable)).evaluate().isEmpty
              ? find.byType(Scrollable).last
              : find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable)).first);
      expect(t.takeException(), isNull, reason: '$size');
      await t.pumpWidget(const SizedBox());
    }
  });

  test('held shifts are counted on the alerts page and ring the phone', () {
    final a = AdminAlerts.fromJson({'holds': 2, 'review': 1})!;
    final asks = adminAlertBoard(a)[2];
    expect((asks.title, asks.n), ('داواکاری و پەسەندکردن', 3));
    expect(asks.keys.first, 'holds', reason: 'a whole shift waits: first in the list');
    final rings = AdminAlerts.diff(({'holds': 0, 'review': 0}, <String>{}), a);
    expect([for (final r in rings) r.$1], ['holds']);
    expect(rings.single.$2, 'کەم کەس دەستیان بە کار کردووە');
    expect(AlertSwitches.icon('holds'), isNotNull);
  });
}
