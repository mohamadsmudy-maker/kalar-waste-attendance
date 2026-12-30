import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/readiness_screen.dart';

void main() {
  final items = [
    const ReadyItem('workers_no_account', 3, ['ئەحمەد', 'سارا', 'کاوە'], ['11', '12']),
    const ReadyItem('staff_no_account', 0, []),
    const ReadyItem('no_store_keeper', 1, []),
    const ReadyItem('unknown_future_key', 5, []),
  ];

  setUp(() => ReadinessApi.load = () async => items);

  test('parses rows', () {
    final r = ReadyItem.fromJson({'key': 'bad_phone', 'count': 2, 'names': ['a', 'b']});
    expect(r.count, 2);
    expect(r.names, ['a', 'b']);
    expect(r.ok, isFalse);
    expect(r.openFor(0), isNull, reason: 'an older server sends no ids');
    final v = ReadyItem.fromJson({'key': 'vehicles_no_zone', 'count': 1, 'names': ['235'], 'ids': [7]});
    expect(v.openFor(0), 'ready:vehicles_no_zone:7');
  });

  testWidgets('a name opens that person, not the whole section', (t) async {
    t.view.physicalSize = const Size(1200, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    String? popped;
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () async => popped = await Navigator.of(c)
              .push<String>(MaterialPageRoute(builder: (_) => const ReadinessScreen())),
          child: const Text('go'),
        ),
      ),
    ));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('ready-go-ready:workers_no_account:13')), findsNothing, reason: 'no id: not a link');
    await t.tap(find.text('سارا'));
    await t.pumpAndSettle();
    expect(popped, 'ready:workers_no_account:12');
  });

  testWidgets('open and done items, fix pops the section key', (t) async {
    t.view.physicalSize = const Size(1200, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    String? popped;
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () async => popped = await Navigator.of(c)
              .push<String>(MaterialPageRoute(builder: (_) => const ReadinessScreen())),
          child: const Text('go'),
        ),
      ),
    ));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.text('1 لە 3 ئامادەیە'), findsOneWidget);
    expect(find.byKey(const Key('ready-workers_no_account')), findsOneWidget);
    expect(find.byKey(const Key('ready-no_store_keeper')), findsOneWidget);
    expect(find.byKey(const Key('ready-ok-staff_no_account')), findsOneWidget);
    expect(find.text('هەموو ستافێک ئەکاونتی هەیە'), findsOneWidget, reason: 'a finished item says what is right');
    expect(find.text('سارا'), findsOneWidget);
    await t.tap(find.byKey(const Key('ready-fix-workers_no_account')));
    await t.pumpAndSettle();
    expect(popped, 'tab_accounts');
  });

  testWidgets('who cannot start by phone, shifts without hours, teams without an area: each opens its page', (t) async {
    ReadinessApi.load = () async => const [
          ReadyItem('workers_no_login', 9, ['ئەحمەد']),
          ReadyItem('workers_no_photo', 150, ['سارا']),
          ReadyItem('shifts_no_hours', 1, ['کابیسە — ئێواران']),
          ReadyItem('shifts_long', 1, ['ناوبازاڕ — بەیانیان (05:30 تا 23:30)']),
          ReadyItem('teams_no_area', 3, ['سەر جادە']),
        ];
    t.view.physicalSize = const Size(1200, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final opened = <String?>[];
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () async => opened.add(await Navigator.of(c).push<String>(MaterialPageRoute(builder: (_) => const ReadinessScreen()))),
          child: const Text('go'),
        ),
      ),
    ));
    for (final k in ['workers_no_login', 'workers_no_photo', 'shifts_no_hours', 'shifts_long', 'teams_no_area']) {
      await t.tap(find.text('go'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(Key('ready-fix-$k')));
      await t.pumpAndSettle();
    }
    expect(opened, ['tab_accounts', 'faces', 'hours', 'hours', 'places']);
    expect(t.takeException(), isNull);
  });

  testWidgets('card summarises what is left', (t) async {
    String? opened;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: ReadinessCard(onOpen: (k) => opened = k))));
    await t.pumpAndSettle();
    expect(find.textContaining('2 خاڵ ماوە'), findsOneWidget);
    await t.tap(find.byKey(const Key('readiness-card')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('ready-fix-no_store_keeper')));
    await t.pumpAndSettle();
    expect(opened, 'store');
  });

  testWidgets('nothing left: the card is gone from the home page', (t) async {
    ReadinessApi.load = () async => const [ReadyItem('staff_no_account', 0, [])];
    await t.pumpWidget(MaterialApp(home: Scaffold(body: ReadinessCard(onOpen: (_) {}))));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('readiness-card')), findsNothing);
  });
}
