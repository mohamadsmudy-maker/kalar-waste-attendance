import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:kalar_waste_attendance/screens/admin/coverage_history_screen.dart';
import 'package:kalar_waste_attendance/screens/admin/missing_streets_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/missing_streets.dart';
import 'package:kalar_waste_attendance/services/neighborhood_service.dart';
import 'package:kalar_waste_attendance/services/ops_service.dart';
import 'package:kalar_waste_attendance/services/street_coverage.dart';
import 'package:kalar_waste_attendance/services/vehicle_zones.dart';
import 'package:kalar_waste_attendance/theme.dart';

const hood = Neighborhood('تاقی', [LatLng(34.630, 45.320), LatLng(34.6345, 45.320), LatLng(34.6345, 45.3255), LatLng(34.630, 45.3255)]);
const hood2 = Neighborhood('دووەم', [LatLng(34.640, 45.320), LatLng(34.6445, 45.320), LatLng(34.6445, 45.3255), LatLng(34.640, 45.3255)]);
const streetA = Street('شەقامی یەک', [LatLng(34.631, 45.3205), LatLng(34.631, 45.325)], 101);
const streetB = Street('شەقامی دوو', [LatLng(34.6335, 45.3205), LatLng(34.6335, 45.325)], 102);
const streetC = Street('شەقامی سێ', [LatLng(34.641, 45.3205), LatLng(34.641, 45.325)], 103);
const trackA = [LatLng(34.63105, 45.3204), LatLng(34.63102, 45.3227), LatLng(34.63098, 45.3251)];
const trackB = [LatLng(34.63355, 45.3204), LatLng(34.63352, 45.3227), LatLng(34.63348, 45.3251)];

void main() {
  historyTests();

  test('one vehicle: the untouched street is missing, grouped by hood', () {
    final r = computeMissing(
      streets: const [streetA, streetB, streetC],
      hoods: const [hood, hood2],
      zones: const [VehicleZone(1, 'm', 'تاقی'), VehicleZone(2, 'm', 'دووەم')],
      tracks: const {1: trackA},
    );
    expect(r.hoods.map((h) => h.hood), containsAll(['تاقی', 'دووەم']));
    final t = r.hoods.firstWhere((h) => h.hood == 'تاقی');
    expect(t.streets.single.label, 'شەقامی دوو');
    expect(t.percent, closeTo(50, 3));
    expect(t.vehicleIds, [1]);
    // ئۆتۆمبێل ٢ ڕێڕەوی نییە ← هەموو گەڕەکەکەی هەڵنەگیراوە
    expect(r.hoods.firstWhere((h) => h.hood == 'دووەم').streets.single.label, 'شەقامی سێ');
    expect(r.streetCount, 2);
  });

  test('two vehicles sharing a hood: either one covering a street counts', () {
    final r = computeMissing(
      streets: const [streetA, streetB],
      hoods: const [hood],
      zones: const [VehicleZone(1, 'm', 'تاقی'), VehicleZone(2, 'm', 'تاقی')],
      tracks: const {1: trackA, 2: trackB},
    );
    expect(r.hoods.single.streets, isEmpty);
    expect(r.percent, closeTo(100, 0.5));
    expect(r.hoods.single.vehicleIds, [1, 2]);
  });

  test('rules and manual marks remove streets from the list', () {
    final r = computeMissing(
      streets: const [streetA, streetB],
      hoods: const [hood],
      zones: const [VehicleZone(1, 'm', 'تاقی')],
      tracks: const {},
      rules: const {101: 'narrow'},
      marks: const {1: {102}},
    );
    expect(r.hoods.single.streets, isEmpty);
    expect(r.hoods.single.skippedM, greaterThan(0));
  });

  test('copy text lists streets with lengths', () {
    final r = computeMissing(
      streets: const [streetA, streetB],
      hoods: const [hood],
      zones: const [VehicleZone(1, 'm', 'تاقی')],
      tracks: const {1: trackA},
    );
    final txt = missingReportText(r.hoods.single, '14/12/2026', '255');
    expect(txt, contains('گەڕەکی تاقی'));
    expect(txt, contains('1. شەقامی دوو'));

    final unnamed = computeMissing(
      streets: const [streetA, Street(null, [LatLng(34.6335, 45.3205), LatLng(34.6335, 45.325)], 109)],
      hoods: const [hood],
      zones: const [VehicleZone(1, 'm', 'تاقی')],
      tracks: const {1: trackA},
    );
    expect(missingReportText(unnamed.hoods.single, '14/12/2026', '255', near: (_) => 'شەقامی یەک'),
        contains('1. کۆڵانی بێ ناو، نزیک شەقامی یەک'));
  });

  testWidgets('screen: hood card → window → street on map → mark done', (t) async {
    t.view.physicalSize = const Size(412 * 2, 900 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: const MissingStreetsScreen(
        vehicles: [Vehicle(id: 1, name: '255', driverId: 5, driverName: 'کاروان')],
        shifts: [AttShift(key: 'm', name: 'شەفتی بەیانیان')],
        zones: [VehicleZone(1, 'm', 'تاقی')],
        hoods: [hood],
        streets: [streetA, streetB],
        tracks: {1: trackA},
      ),
    ));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect((t.widget(find.byKey(const Key('ms-count'))) as Text).data, '1 کۆڵان هەڵنەگیراوە');
    expect(find.textContaining('شۆفێر: کاروان'), findsWidgets);

    await t.tap(find.byKey(const Key('mhood-تاقی')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('hood-window')), findsOneWidget);
    expect(find.text('گەڕەکی تاقی'), findsOneWidget);

    await t.tap(find.byKey(const Key('mstreet-1')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('msm-card')), findsOneWidget);
    expect((t.widget(find.byKey(const Key('msm-pos'))) as Text).data, '1 لە 1');

    await t.tap(find.byKey(const Key('msm-done')));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('🎉 هیچ کۆڵانێکی هەڵنەگیراو نەماوە'), findsOneWidget);

    await t.tap(find.byType(BackButton).last);
    await t.pumpAndSettle();
    expect((t.widget(find.byKey(const Key('ms-count'))) as Text).data, '0 کۆڵان هەڵنەگیراوە');
  });

  testWidgets('search filters hoods', (t) async {
    t.view.physicalSize = const Size(412 * 2, 900 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: const MissingStreetsScreen(
        vehicles: [Vehicle(id: 1, name: '255'), Vehicle(id: 2, name: '300')],
        shifts: [AttShift(key: 'm', name: 'شەفتی بەیانیان')],
        zones: [VehicleZone(1, 'm', 'تاقی'), VehicleZone(2, 'm', 'دووەم')],
        hoods: [hood, hood2],
        streets: [streetA, streetB, streetC],
        tracks: {1: trackA},
      ),
    ));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('mhood-تاقی')), findsOneWidget);
    expect(find.byKey(const Key('mhood-دووەم')), findsOneWidget);
    await t.enterText(find.byKey(const Key('ms-search')), 'سێ');
    await t.pump();
    expect(find.byKey(const Key('mhood-تاقی')), findsNothing);
    expect(find.byKey(const Key('mhood-دووەم')), findsOneWidget);
    await t.enterText(find.byKey(const Key('ms-search')), '');
    await t.pump();
    await t.tap(find.byKey(const Key('ms-veh-1')));
    await t.pump();
    expect(find.byKey(const Key('mhood-دووەم')), findsNothing);
  });

  test('an assigned hood without streets on the map is reported, not counted', () {
    final r = computeMissing(
      streets: const [streetA],
      hoods: const [hood, hood2],
      zones: const [VehicleZone(1, 'm', 'تاقی'), VehicleZone(1, 'm', 'دووەم')],
      tracks: const {1: trackA},
    );
    expect(r.unmapped, ['دووەم']);
    expect(r.hoods.single.hood, 'تاقی');
    expect(r.hoods.single.doneLines, isNotEmpty);
  });

  testWidgets('computer: hood and street open beside the map, in the same page', (t) async {
    t.view.physicalSize = const Size(1536, 793);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: const MissingStreetsScreen(
        vehicles: [Vehicle(id: 1, name: '255', driverId: 5, driverName: 'کاروان')],
        shifts: [AttShift(key: 'm', name: 'شەفتی بەیانیان')],
        zones: [VehicleZone(1, 'm', 'تاقی')],
        hoods: [hood],
        streets: [streetA, streetB],
        tracks: {1: trackA},
      ),
    ));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.byKey(const Key('mhood-تاقی')));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('ms-hood-panel')), findsOneWidget);
    await t.tap(find.byKey(const Key('mstreet-1')));
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.byKey(const Key('ms-done')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('هەموو کۆڵانەکان هەڵگیراون'), findsOneWidget);
    await t.tap(find.byKey(const Key('ms-back')));
    await t.pump(const Duration(milliseconds: 400));
    expect((t.widget(find.byKey(const Key('ms-count'))) as Text).data, '0 کۆڵان هەڵنەگیراوە');
    await t.pump(const Duration(seconds: 5));
  });
}

void historyTests() {
  final d1 = DateTime(2026, 12, 1), d2 = DateTime(2026, 12, 2), d3 = DateTime(2026, 12, 3);
  final h = CoverageHistory([
    CoverageDay(d1, 'm', 'تاقی', const [1], 1000, 500, const [102, 103]),
    CoverageDay(d2, 'm', 'تاقی', const [1], 1000, 1000, const []),
    CoverageDay(d3, 'm', 'تاقی', const [1], 1000, 800, const [102]),
    CoverageDay(d1, 'm', 'دووەم', const [2], 1000, 1000, const []),
  ]);

  test('history: daily percent, weakest hood first, repeated streets', () {
    expect(h.daily.map((e) => e.$2.round()), [75, 100, 80]);
    expect(h.hoods.first.$1, 'تاقی');
    expect(h.hoods.first.$2.round(), 77);
    expect(h.repeat.single, (102, 'تاقی', 2));
    expect(h.percent.round(), 83);
  });

  testWidgets('history screen shows percent and the repeated street', (t) async {
    t.view.physicalSize = const Size(412 * 2, 900 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: CoverageHistoryScreen(
        shift: 'm',
        shiftName: 'شەفتی بەیانیان',
        vehicle: (id) => Vehicle(id: id, name: '$id'),
        streetName: (w) => w == 102 ? 'شەقامی دوو' : '?',
        preview: h,
      ),
    ));
    await t.pump();
    expect((t.widget(find.byKey(const Key('hist-percent'))) as Text).data, '83٪');
    await t.scrollUntilVisible(find.text('شەقامی دوو'), 200);
    expect(find.text('2 جار لە 3 ڕۆژ'), findsOneWidget);
  });
}
