import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kalar_waste_attendance/screens/tracking_screen.dart';
import 'package:kalar_waste_attendance/services/neighborhood_service.dart';
import 'package:latlong2/latlong.dart';

void main() {
  testWidgets('map style button opens picker and saves the choice', (t) async {
    SharedPreferences.setMockInitialValues({});
    mapStyle.value = MapStyle.dark;
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: Center(child: MapStyleButton()))));
    expect(find.byIcon(Icons.dark_mode_rounded), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('map-style')));
    await t.pumpAndSettle();
    await t.tap(find.text('وێنەی ئاسمانی'));
    await t.pumpAndSettle();
    expect(mapStyle.value, MapStyle.satellite);
    expect(find.byIcon(Icons.satellite_alt_rounded), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getString('map_style'), 'satellite');
  });

  test('neighborhood area is computed in km²', () {
    // چوارگۆشەیەکی نزیکەی 1km × 1km لە کەلار
    const h = Neighborhood('x', [LatLng(34.62, 45.32), LatLng(34.629, 45.32), LatLng(34.629, 45.331), LatLng(34.62, 45.331)]);
    expect(h.areaKm2, closeTo(1.0, 0.1));
  });
}
