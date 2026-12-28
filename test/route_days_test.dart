// test/route_days_test.dart
//
// 🗓️🛣️ ڕێڕەوی چەند ڕۆژ پێکەوە: هەر کۆڵانێک چەند جار و لە چەند ڕۆژدا پێیدا ڕۆیشتووە.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/route_days_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/route_passes.dart';
import 'package:kalar_waste_attendance/services/street_coverage.dart';
import 'package:latlong2/latlong.dart';

// شەقامێکی ڕۆژهەڵات-ڕۆژئاوا (~٤٥٠ م) و کۆڵانێکی باکوور-باشوور کە پێیدا دەپەڕێتەوە
const _main = Street('شەقامی تاقیکردنەوە', [LatLng(34.6300, 45.3200), LatLng(34.6300, 45.3250)], 1);
const _cross = Street('کۆڵانی پەڕینەوە', [LatLng(34.6280, 45.3225), LatLng(34.6320, 45.3225)], 2);

/// بە درێژایی شەقامەکەدا ڕۆیشتن، هەر ٢٠ چرکە خاڵێک
List<TrackPoint> _walk(DateTime start) => [
      for (var i = 0; i <= 20; i++)
        TrackPoint(at: start.add(Duration(seconds: 20 * i)), lat: 34.63001, lng: 45.3200 + 0.00025 * i, kind: 'trail'),
    ];

void main() {
  final d1 = DateTime(2026, 12, 20), d2 = DateTime(2026, 12, 21), d3 = DateTime(2026, 12, 22);
  final days = {
    // دوو جار لە یەک ڕۆژدا (بەیانی و نیوەڕۆ)، جارێک لە ڕۆژی دووەمدا، ڕۆژی سێیەم هیچ
    d1: [..._walk(d1.add(const Duration(hours: 6))), ..._walk(d1.add(const Duration(hours: 11)))],
    d2: _walk(d2.add(const Duration(hours: 7))),
    d3: <TrackPoint>[],
  };

  test('a street walked 3 times on 2 days', () {
    final r = computePasses(streets: const [_main, _cross], days: days);
    expect(r.days, 2);
    expect(r.streets.map((s) => (s.name, s.passes, s.days)), [('شەقامی تاقیکردنەوە', 3, 2)],
        reason: 'only crossing the other street does not count it');
    expect(r.maxPasses, 3);
    expect(r.meters, greaterThan(1200));
  });

  test('points close in time are one pass; a bad GPS point is ignored', () {
    final t = DateTime(2026, 12, 20, 6);
    final r = computePasses(streets: const [_main], days: {
      d1: [
        ..._walk(t),
        // ٨ خولەک دواتر هەمان شوێن: هێشتا هەمان جارە
        ..._walk(t.add(const Duration(minutes: 8))).map((p) => TrackPoint(at: p.at, lat: p.lat, lng: p.lng)),
        TrackPoint(at: t.add(const Duration(hours: 3)), lat: 34.6300, lng: 45.3210, accuracy: 120),
      ],
    });
    expect(r.streets.single.passes, 1);
  });

  testWidgets('the page loads the days and lists streets by passes', (t) async {
    await t.binding.setSurfaceSize(const Size(412, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    StreetService.debugStreets = const [_main, _cross];
    addTearDown(() => StreetService.debugStreets = null);
    final asked = <DateTime>[];
    RouteDaysScreen.debugLoader = (w, d) async {
      asked.add(d);
      return days[DateTime(d.year, d.month, d.day)] ?? const [];
    };
    addTearDown(() => RouteDaysScreen.debugLoader = null);
    await t.pumpWidget(MaterialApp(home: RouteDaysScreen(workerId: 1, name: 'دلێر', end: d3, days: 7)));
    await t.pumpAndSettle();
    expect(asked.length, 7);
    expect(find.textContaining('2 ڕۆژ ڕێڕەوی هەیە لە 7 ڕۆژ'), findsOneWidget);
    expect(find.text('شەقامی تاقیکردنەوە'), findsOneWidget);
    expect(find.textContaining('3 جار لە 2 ڕۆژدا'), findsOneWidget);
    expect(find.text('کۆڵانی پەڕینەوە'), findsNothing);
    await t.tap(find.byKey(const Key('route-days-20')));
    await t.pumpAndSettle();
    expect(asked.length, 27, reason: '20 more days asked');
    expect(t.takeException(), isNull);
  });

  test('pieces of one street with the same colour become one line', () {
    final r = computePasses(streets: const [_main], days: days);
    final lines = passLines(r.pieces);
    expect(lines.length, 1);
    expect(lines.single.$1.length, r.pieces.length + 1);
  });
}
