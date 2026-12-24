import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:kalar_waste_attendance/screens/admin/vehicle_coverage_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/neighborhood_service.dart';
import 'package:kalar_waste_attendance/services/ops_service.dart';
import 'package:kalar_waste_attendance/services/street_coverage.dart';
import 'package:kalar_waste_attendance/services/vehicle_zones.dart';
import 'package:kalar_waste_attendance/theme.dart';

// گەڕەکێکی چوارگۆشەی ~٥٠٠م و دوو کۆڵان تێیدا
const hood = Neighborhood('تاقی', [LatLng(34.630, 45.320), LatLng(34.6345, 45.320), LatLng(34.6345, 45.3255), LatLng(34.630, 45.3255)]);
const streetA = Street('شەقامی یەک', [LatLng(34.631, 45.3205), LatLng(34.631, 45.325)], 101);
const streetB = Street('شەقامی دوو', [LatLng(34.6335, 45.3205), LatLng(34.6335, 45.325)], 102);

void main() {
  test('a street the track followed is covered, the other is not', () {
    final track = [const LatLng(34.63105, 45.3204), const LatLng(34.63102, 45.3227), const LatLng(34.63098, 45.3251)];
    final r = computeCoverage(streets: const [streetA, streetB], track: track, hoods: const [hood]);
    expect(r.pieces, isNotEmpty);
    expect(r.pieces.where((p) => p.name == 'شەقامی یەک').every((p) => p.covered), isTrue);
    expect(r.pieces.where((p) => p.name == 'شەقامی دوو').any((p) => p.covered), isFalse);
    expect(r.percent, closeTo(50, 3));
    expect(r.missing.single.$1, 'شەقامی دوو');
  });

  test('a narrow street is skipped and a manual mark counts as covered', () {
    final track = [const LatLng(34.63105, 45.3204), const LatLng(34.63102, 45.3227), const LatLng(34.63098, 45.3251)];
    final skip = computeCoverage(streets: const [streetA, streetB], track: track, hoods: const [hood], rules: const {102: 'narrow'});
    expect(skip.percent, closeTo(100, 0.1));
    expect(skip.skipped, isNotEmpty);
    final hand = computeCoverage(streets: const [streetA, streetB], track: const [], hoods: const [hood], manual: const {102});
    expect(hand.percent, closeTo(50, 3));
    expect(hand.pieces.where((p) => p.name == 'شەقامی دوو').every((p) => p.manual && p.covered), isTrue);
  });

  test('a GPS jump longer than the gap limit does not paint streets', () {
    final track = [const LatLng(34.6335, 45.3190), const LatLng(34.6335, 45.3270)];
    final r = computeCoverage(streets: const [streetB], track: track, hoods: const [hood]);
    expect(r.coveredM, 0);
  });

  test('the street map ships with the app and covers the neighbourhoods', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final streets = await StreetService.load();
    expect(streets.length, greaterThan(3000));
    expect({for (final s in streets) s.id}.length, streets.length, reason: 'way id ـەکان دووبارە نابنەوە');
    expect(streets.every((s) => s.id > 0 && s.points.length > 1), isTrue);
    final hoods = await NeighborhoodService.load();
    final r = computeCoverage(streets: streets, track: const [], hoods: hoods);
    expect(r.byHood.length, greaterThan(40));
    expect(r.totalM, greaterThan(400000));
  });

  test('an unnamed street is described by the nearest named one', () {
    final names = StreetNames(const [streetA, Street(null, [LatLng(34.6312, 45.3205), LatLng(34.6312, 45.325)], 7)]);
    expect(names.near(const LatLng(34.6312, 45.3227)), streetA.name);
    expect(names.near(const LatLng(34.65, 45.3227)), isNull);
  });

  testWidgets('coverage screen shows percent and the missing street', (t) async {
    t.view.physicalSize = const Size(412 * 2, 900 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: VehicleCoverageScreen(
        vehicle: const Vehicle(id: 1, name: '255', driverId: 5),
        shifts: const [AttShift(key: 'morning', name: 'شەفتی بەیانیان')],
        zones: const [VehicleZone(1, 'morning', 'تاقی')],
        hoods: const [hood],
        streets: const [streetA, streetB],
        track: const [LatLng(34.63105, 45.3204), LatLng(34.63102, 45.3227), LatLng(34.63098, 45.3251)],
      ),
    ));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('cov-percent')), findsOneWidget);
    expect(find.text('شەقامی دوو'), findsOneWidget);
    expect((t.widget(find.byKey(const Key('cov-percent'))) as Text).data, '50%');

    // دەستلێدان لە کۆڵانی نەڕۆیشتوو ← «تەسکە» ← دەبێتە ١٠٠٪
    await t.tap(find.text('شەقامی دوو'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.byKey(const Key('street-rule-narrow')));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect((t.widget(find.byKey(const Key('cov-percent'))) as Text).data, '100%');
    expect(find.text('گەڕانەوە'), findsOneWidget);

    // گەڕانەوە (undo)
    await t.tap(find.text('گەڕانەوە'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect((t.widget(find.byKey(const Key('cov-percent'))) as Text).data, '50%');
  });
}
