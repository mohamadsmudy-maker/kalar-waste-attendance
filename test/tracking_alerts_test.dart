// test/tracking_alerts_test.dart — ⚠️ یەک کۆماند لەسەر شاشە، پەیجێک بۆ ناوەکان
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/tracking_alerts.dart';

final _many = [
  for (var i = 1; i <= 13; i++)
    TrackAlert(TrackAlertKind.presentNoButton, 'کەسی $i', workerId: i, team: i.isEven ? 'سەر جادە' : 'ناوبازاڕ'),
  const TrackAlert(TrackAlertKind.gpsOff, 'دلێر', workerId: 50, team: 'سەر جادە', detail: '7:10 تا ئێستا (40 خولەک)'),
  const TrackAlert(TrackAlertKind.together, 'هێمن و سامان', workerId: 60, other: (61, 'سامان'), team: 'ناوبازاڕ'),
];

void main() {
  test('short summary: most serious first', () {
    expect(trackAlertsSummary(_many), '1 دوو مۆبایل پێکەوە • 1 لۆکەیشن کوژاوە و 1 جۆری تر');
    expect(trackAlertsSummary(_many.take(13).toList()), 'ئامادە نووسراوە، بەڵام دوگمەی دانەگرتووە');
  });

  testWidgets('nothing to show: a calm line that does not open', (t) async {
    var opened = 0;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: TrackAlertsTile(alerts: const [], onTap: () => opened++))));
    expect(find.text('هیچ ئاگادارییەک نییە'), findsOneWidget);
    await t.tap(find.byKey(const Key('open-alerts')));
    expect(opened, 0);
  });

  for (final scale in [1.0, 1.8]) {
    testWidgets('page: grouped, searchable, opens a person (text ×$scale)', (t) async {
      t.view.physicalSize = const Size(400, 4200);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final opened = <int>[];
      var list = _many;
      final changes = ValueNotifier(0);
      await t.pumpWidget(MaterialApp(
        builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
        home: TrackAlertsScreen(
            alerts: () => list, subtitle: 'ئەمڕۆ', changes: changes, onOpen: (_, id) => opened.add(id)),
      ));
      // ڕوونکردنەوەکە یەک جار، نەک بۆ هەر کەسێک
      expect(find.textContaining('چاودێر نووسیویەتی ئامادە، بەڵام'), findsOneWidget);
      expect(find.textContaining('کەسی '), findsNWidgets(5), reason: 'long groups are shortened');
      await t.tap(find.byKey(const ValueKey('alerts-more-presentNoButton')));
      await t.pump();
      expect(find.textContaining('کەسی '), findsNWidgets(13));
      expect(find.text('دلێر'), findsNothing, reason: 'only the chosen kind');
      await t.tap(find.text('کەسی 7'));
      expect(opened, [7]);

      await t.enterText(find.byKey(const Key('alerts-search')), 'دلێر');
      await t.pump();
      expect(find.widgetWithText(InkWell, 'دلێر'), findsOneWidget);
      expect(find.textContaining('کەسی '), findsNothing);
      await t.enterText(find.byKey(const Key('alerts-search')), '');
      await t.pump();

      // دوو کەس: دەپرسێت کامیان
      await t.tap(find.byKey(const Key('alerts-all')));
      await t.pump();
      await t.tap(find.text('هێمن و سامان'));
      await t.pumpAndSettle();
      await t.tap(find.text('سامان').last);
      await t.pumpAndSettle();
      expect(opened, [7, 61]);

      list = const [];
      changes.value++;
      await t.pump();
      expect(find.text('هیچ ئاگادارییەک نییە'), findsOneWidget, reason: 'follows a refresh');
      expect(t.takeException(), isNull);
    });
  }
}
