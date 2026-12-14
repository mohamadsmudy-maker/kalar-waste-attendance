import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kalar_waste_attendance/screens/tracking_screen.dart';

void main() {
  testWidgets('map style button toggles satellite and back', (t) async {
    SharedPreferences.setMockInitialValues({});
    mapSatellite.value = false;
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: Center(child: MapStyleButton()))));
    expect(find.byIcon(Icons.satellite_alt_rounded), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('map-style')));
    await t.pump();
    expect(mapSatellite.value, isTrue);
    expect(find.byIcon(Icons.map_rounded), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getBool('map_satellite'), isTrue);
    await t.tap(find.byKey(const ValueKey('map-style')));
    await t.pump();
    expect(mapSatellite.value, isFalse);
  });
}
