// test/control_phase_test.dart
//
// ⚙️ کۆنترۆڵ ← قۆناغی 2: ئامادەبوونی خۆکار بۆ هەموو تیمەکان یان یەک یەک، و بەشی «دەستپێکردن و ئامادەنەبوون».
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/control_tab.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/duty_review.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:shared_preferences/shared_preferences.dart';

const market = AttTeam(key: 'market', name: 'ناوبازاڕ', selfAttendance: true);
const street = AttTeam(key: 'street', name: 'سەر جادە');
const supervisors = AttTeam(key: 'supervisors', name: 'چاودێران', selfAttendance: true);

Future<List<(String, bool)>> open(WidgetTester t, Map<String, dynamic> features,
    {List<AttTeam> teams = const [market, street, supervisors], Object? error}) async {
  final saved = <(String, bool)>[];
  t.view.physicalSize = const Size(1080, 20000);
  t.view.devicePixelRatio = 2.6;
  final ready = DutyReviewApi.ready;
  addTearDown(() {
    t.view.reset();
    DutyReviewApi.ready = ready;
    FeatureService.current.value = const Features();
  });
  FeatureService.current.value = Features(features);
  DutyReviewApi.ready = ([_]) async => const PhoneReady(people: 10, ready: 7, noPhone: 1, newPhone: 2);
  await t.pumpWidget(MaterialApp(
    home: Scaffold(
      body: ControlTab(
        teams: () async => teams,
        setTeamAuto: (key, on) async => error == null ? saved.add((key, on)) : throw error,
      ),
    ),
  ));
  await t.pumpAndSettle();
  return saved;
}

Finder auto(AttTeam x) => find.byKey(Key('team-auto-${x.key}'));
const all = Key('phone-auto-switch');

/// پەڕەی «دەستپێکردن و ئامادەنەبوون» دەکاتەوە
Future<void> openGroup(WidgetTester t) async {
  final tile = find.text('دەستپێکردن و ئامادەنەبوون');
  await t.ensureVisible(tile);
  await t.tap(tile);
  await t.pumpAndSettle();
}

bool on(WidgetTester t, String title) => t
    .widget<SwitchListTile>(find.ancestor(of: find.text(title), matching: find.byType(SwitchListTile)))
    .value;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('phase 2 for everyone: automatic attendance can start with one team', (t) async {
    final saved = await open(t, {'self_attendance': true});
    expect(find.byKey(all), findsOneWidget);
    expect(auto(market), findsOneWidget);
    expect(auto(street), findsOneWidget);
    expect(auto(supervisors), findsNothing, reason: 'supervisors are not on anybody\'s list');

    await t.tap(auto(street));
    await t.pumpAndSettle();
    expect(find.text('ئامادەبوونی «سەر جادە» خۆکار بێت؟'), findsOneWidget);
    expect(find.textContaining('30 خولەک دوای سەرەتای کار دایینەگرێت'), findsOneWidget, reason: 'says when it closes');
    expect(find.textContaining('مووچەی ئەو ڕۆژەی پێ نادرێت'), findsOneWidget, reason: '…and what it costs');
    expect(find.text('ئێستا 7 لە 10 کەس ئامادەن'), findsOneWidget);
    expect(find.textContaining('1 بێ مۆبایل، 2 چاوەڕێی ڕێگەپێدانی مۆبایلی نوێ'), findsOneWidget);
    await t.tap(find.text('نا'));
    await t.pumpAndSettle();
    expect(saved, isEmpty);

    await t.tap(auto(street));
    await t.pumpAndSettle();
    await t.tap(find.text('هەڵکردن'));
    await t.pumpAndSettle();
    expect(saved, [('street', true)]);
    await t.pump(const Duration(seconds: 6));
    expect(t.takeException(), isNull);
  });

  testWidgets('turning a team off needs no question; a failed save is said', (t) async {
    const autoOn = AttTeam(key: 'market', name: 'ناوبازاڕ', selfAttendance: true, phoneAuto: true);
    final saved = await open(t, {'self_attendance': true}, teams: const [autoOn]);
    await t.tap(auto(autoOn));
    await t.pumpAndSettle();
    expect(saved, [('market', false)]);
    await t.pump(const Duration(seconds: 6));
    await t.pumpWidget(const SizedBox());

    await open(t, {'self_attendance': true}, teams: const [autoOn], error: Exception('x'));
    await t.tap(auto(autoOn));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('پاشەکەوت نەکرا'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('on for everyone: no switch per team is left to confuse', (t) async {
    await open(t, {'self_attendance': true, 'phone_auto_attendance': true});
    expect(find.byKey(all), findsOneWidget);
    expect(auto(market), findsNothing);
  });

  testWidgets('phase 1: only the pilot teams can be automatic', (t) async {
    await open(t, const {});
    expect(auto(market), findsOneWidget);
    expect(auto(street), findsNothing);
    await t.pumpWidget(const SizedBox());
    await open(t, const {}, teams: const [street]);
    expect(find.byKey(all), findsNothing, reason: 'nobody starts by himself: nothing to make automatic');
  });

  testWidgets('without the 30-minute rule the question names the end of the shift', (t) async {
    await open(t, {'self_attendance': true, 'late_is_absent': false});
    await t.tap(auto(market));
    await t.pumpAndSettle();
    expect(find.textContaining('تا کۆتایی شەفت دایینەگرێت'), findsOneWidget);
    await t.tap(find.text('نا'));
    await t.pumpAndSettle();
  });

  testWidgets('every part has its own switch, and the numbers belong to theirs', (t) async {
    await open(t, {'self_attendance': true});
    await openGroup(t);
    const titles = [
      'دوای کاتی خۆی = ئامادەنەبوو',
      'تەنها یەک جار دەستپێکردن لە ڕۆژێکدا',
      'پاراستن لە وەستانی ئینتەرنێت یان سێرڤەر',
      'چاوەڕوانی بۆ مۆبایلی نوێ',
      'داخستنی خۆکاری دەوام',
      'بیرخستنەوەی کرێکار',
      'دەستپێکردن بە مۆبایلی چاودێر',
    ];
    for (final x in titles) {
      expect(on(t, x), isTrue, reason: x);
    }
    // ⏰ یاساکە: دەقەکە دەگۆڕێت، ژمارەکە هەر دەمێنێت
    expect(find.textContaining('نەک درەنگ'), findsOneWidget);
    await t.tap(find.text(titles.first));
    await t.pumpAndSettle();
    expect(find.textContaining('تەنها وەک «درەنگ»'), findsOneWidget);
    await t.tap(find.text(titles.first));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('زیادکردن').first);
    await t.pumpAndSettle();
    expect(find.text('35 خولەک'), findsOneWidget);
    // 🛟 ڕێژەکە تەنها لەگەڵ پاراستنەکەدا کار دەکات
    IconButton plus() => t.widget(find.ancestor(of: find.byTooltip('زیادکردن').last, matching: find.byType(IconButton)));
    expect(plus().onPressed, isNotNull);
    await t.tap(find.text('پاراستن لە وەستانی ئینتەرنێت یان سێرڤەر'));
    await t.pumpAndSettle();
    expect(plus().onPressed, isNull);
    expect(find.text('پاشەکەوتکردن'), findsWidgets);
    expect(t.takeException(), isNull);
  });
}
