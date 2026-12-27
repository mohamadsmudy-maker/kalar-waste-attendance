// test/team_fridays_test.dart — 🕌 تیمێک کە هەینیش کار دەکات (ناوبازاڕ)، و شوێنی ناردنی چاودێران
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/admin_screen.dart';
import 'package:kalar_waste_attendance/screens/attendance_screen.dart';
import 'package:kalar_waste_attendance/screens/places/work_places_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_point_service.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/supervisor_reminders.dart';

final _friday = DateTime(2026, 12, 25);
final _market = AttTeam(key: 'market', name: 'ناوبازاڕ', fridayFrom: DateTime(2026, 12, 20));
const _street = AttTeam(key: 'street', name: 'سەر جادە');

Future<void> _list(WidgetTester t, AttTeam team, {DateTime? date, String? rest = 'هەینی'}) async {
  t.view.physicalSize = const Size(1080, 4000);
  t.view.devicePixelRatio = 2.6;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    home: AttendanceScreen(
      key: ValueKey('${team.key}$date'),
      testRestDay: rest,
      testStatus: AttStatus(date: date ?? _friday),
      testData: (
        [team],
        const [AttShift(key: 'morning', name: 'شەفتی بەیانیان')],
        const [AttRosterEntry(workerId: 1, name: 'ئەحمەد', hasPhone: false), AttRosterEntry(workerId: 2, name: 'کەریم', hasPhone: false)],
      ),
    ),
  ));
  await t.pump();
}

void main() {
  test('which Fridays count: the same rule as the server', () {
    expect(_market.worksFridays, isTrue);
    expect(_market.fridayWork(_friday), isTrue);
    expect(_market.fridayWork(DateTime(2026, 12, 4)), isTrue, reason: 'earlier Friday of the month it was turned on');
    expect(_market.fridayWork(DateTime(2026, 11, 27)), isFalse);
    expect(_market.fridayWork(DateTime(2026, 12, 26)), isFalse, reason: 'Saturday');
    expect(_street.fridayWork(_friday), isFalse);
    final off = AttTeam.fromMap(const {'key': 'market', 'name': 'x', 'friday_from': '2026-10-01', 'friday_to': '2026-12-18'});
    expect(off.worksFridays, isFalse);
    expect(off.fridayWork(DateTime(2026, 12, 18)), isTrue);
    expect(off.fridayWork(_friday), isFalse);
  });

  test('Friday reminders only for a team that works on Friday', () {
    const slots = [
      ReminderSlot(teamName: 'سەر جادە', shiftName: 'بەیانیان', deadline: '11:30'),
      ReminderSlot(teamName: 'ناوبازاڕ', shiftName: 'بەیانیان', deadline: '16:40', fridays: true),
    ];
    final now = DateTime.utc(2026, 12, 23, 1);
    final fri = SupervisorReminders.plan(slots, nowUtc: now).where((p) => p.atUtc.day == 25).toList();
    expect(fri.length, 1);
    expect(fri.single.title, contains('ناوبازاڕ'));
    expect(SupervisorReminders.plan(slots, nowUtc: now, holidays: {_friday}).where((p) => p.atUtc.day == 25), isEmpty);
  });

  testWidgets('market on Friday: a normal list, and whoever came gets one extra', (tester) async {
    await _list(tester, _market);
    expect(find.byKey(const Key('friday-work')), findsOneWidget);
    expect(find.textContaining('ئەمڕۆ پشووە'), findsNothing);
    expect(find.text('هات — ئیزافی'), findsNWidgets(2));
    await tester.tap(find.text('کەریم'));
    await tester.pump();
    expect(find.text('هات — ئیزافی'), findsOneWidget);
    expect(find.text('نەهات (تەنها هەینی)'), findsOneWidget);
    await tester.tap(find.text('ناردن  •  1 ئامادەنەبوون لە 2'));
    await tester.pumpAndSettle();
    expect(find.text('هەینی: 1 کەس یەک ئیزافی وەردەگرن'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('other teams, and other days, are as before', (tester) async {
    await _list(tester, _street);
    expect(find.byKey(const Key('friday-work')), findsNothing);
    expect(find.textContaining('ئەمڕۆ پشووە (هەینی)'), findsOneWidget);
    expect(find.text('هات — ئیزافی'), findsNothing);
    await _list(tester, _market, date: DateTime(2026, 12, 24), rest: null);
    expect(find.byKey(const Key('friday-work')), findsNothing);
    expect(find.text('هات — ئیزافی'), findsNothing);
  });

  testWidgets('daily page on Friday: only the working team is waited for', (tester) async {
    tester.view.physicalSize = const Size(430, 1700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const one = [AttRosterEntry(workerId: 1, name: 'ئەحمەد', hasPhone: false)];
    debugDailyLoader = (_) async => (<AttSubmission>[], {'market/morning': one, 'street/morning': one});
    addTearDown(() {
      debugDailyLoader = null;
      debugDailyDate = null;
    });
    for (final (day, waiting, resting) in [(_friday, 1, true), (DateTime(2026, 12, 24), 2, false)]) {
      debugDailyDate = day;
      await tester.pumpWidget(MaterialApp(
          home: AdminAttendanceScreen(
              key: ValueKey(day), initialTab: 4, preview: ([_street, _market], const [AttShift(key: 'morning', name: 'بەیانیان')]))));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('چاوەڕێ'), findsNWidgets(waiting));
      expect(find.text('هەینی پشوون'), resting ? findsOneWidget : findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('places: every supervisor with his team and his own sending place, above everyone else', (tester) async {
    tester.view.physicalSize = const Size(430, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        home: WorkPlacesScreen(
            loader: () async => const WorkPlacesData(
                  people: [
                    AttWorker(id: 1, team: 'market', name: 'کرێکاری بازاڕ'),
                    AttWorker(id: 2, team: 'supervisors', name: 'ئاراز', job: 'supervisor', shifts: [AttShiftSalary('morning', 0)]),
                    AttWorker(id: 3, team: 'supervisors', name: 'سەردار', job: 'supervisor'),
                  ],
                  places: [AttendancePoint(workerId: 2, lat: 34.63, lng: 45.32, radius: 300, label: 'بازاڕی سەرەکی')],
                  teams: [AttTeam(key: 'supervisors', name: 'چاودێران'), AttTeam(key: 'market', name: 'ناوبازاڕ')],
                  shifts: [AttShift(key: 'morning', name: 'بەیانیان')],
                  supervises: {2: ['market'], 3: []},
                ))));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('places-supervisors')), findsOneWidget);
    expect(find.text('تیمی ناوبازاڕ • بەیانیان • بازاڕی سەرەکی'), findsOneWidget);
    expect(find.text('هیچ تیمێکی بۆ دیاری نەکراوە'), findsOneWidget);
    expect(find.text('دیاری بکە'), findsOneWidget);
    expect(find.byKey(const ValueKey('place-row-2')), findsOneWidget, reason: 'not listed twice');
    // گەڕان و فلتەر لە سەرەوەی لیستەکەن، پێش چاودێرەکان
    expect(
        tester.getTopLeft(find.byKey(const Key('places-search'))).dy < tester.getTopLeft(find.byKey(const ValueKey('place-row-3'))).dy, isTrue);
    // گەڕان: یەک لیست
    await tester.enterText(find.byKey(const Key('places-search')), 'ئاراز');
    await tester.pump();
    expect(find.byKey(const Key('places-supervisors')), findsNothing);
    expect(find.byKey(const ValueKey('place-row-2')), findsOneWidget);
    expect(find.text('1 کەس'), findsOneWidget);
    // لابردنی فلتەر ← هەمووان دەگەڕێنەوە
    await tester.tap(find.byKey(const Key('places-clear')));
    await tester.pump();
    expect(find.byKey(const Key('places-supervisors')), findsOneWidget);
    // «بێ شوێن»: ئەوانەی شوێنیان نییە (١ و ٣)
    await tester.ensureVisible(find.byKey(const Key('places-f-none')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('places-f-none')));
    await tester.pump();
    expect(find.byKey(const ValueKey('place-row-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('place-row-3')), findsOneWidget);
    expect(find.byKey(const ValueKey('place-row-2')), findsNothing);
    // + «چاودێر»: تەنها سەردار
    await tester.ensureVisible(find.byKey(const Key('places-f-supervisor')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('places-f-supervisor')));
    await tester.pump();
    expect(find.byKey(const ValueKey('place-row-3')), findsOneWidget);
    expect(find.byKey(const ValueKey('place-row-1')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
