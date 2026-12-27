// test/hood_sheet_test.dart
//
// 🏘️ پەڕەی گەڕەک: ژمارەکان لە یەک کارتدان، لە مۆبایل و کۆمپیوتەر بێ تێکچوون.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/tracking_screen.dart';
import 'package:kalar_waste_attendance/services/neighborhood_service.dart';
import 'package:latlong2/latlong.dart';

void main() {
  // کەمتر لە ٣ خاڵ: نەخشە بار نابێت (بێ ئینتەرنێت لە تێست)
  const hood = Neighborhood('سەرکەوتن', [LatLng(34.62, 45.32), LatLng(34.629, 45.32)]);

  Future<void> open(WidgetTester t, Size size, {List<(String, LatLng)>? people}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(onPressed: () => showHoodSheet(context, hood, people: people), child: const Text('open')),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
  }

  for (final (name, size) in [('phone', Size(360, 800)), ('computer', Size(1600, 1000))]) {
    testWidgets('$name: three numbers in one card, no overflow', (t) async {
      await open(t, size, people: const []);
      expect(find.text('ڕووبەر'), findsOneWidget);
      expect(find.text('دەوری سنوور'), findsOneWidget);
      expect(find.text('ئێستا لێرەن'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
      expect(find.byKey(const Key('hood-empty')), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('without people: only area and perimeter', (t) async {
    await open(t, const Size(360, 800));
    expect(find.text('ڕووبەر'), findsOneWidget);
    expect(find.text('ئێستا لێرەن'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
