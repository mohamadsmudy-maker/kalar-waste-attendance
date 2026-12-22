import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:kalar_waste_attendance/screens/attendance_points_screen.dart';
import 'package:kalar_waste_attendance/screens/places/place_editor.dart';
import 'package:kalar_waste_attendance/services/attendance_point_service.dart';
import 'package:kalar_waste_attendance/services/features.dart';

Position _pos(double lat, double lng, {double acc = 5}) => Position(
      latitude: lat,
      longitude: lng,
      timestamp: DateTime(2026, 12, 14),
      accuracy: acc,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

void main() {
  const point = AttendancePoint(lat: 34.63, lng: 45.32, radius: 100, label: 'بنکەی جادە');

  test('inside / outside the circle, with GPS accuracy tolerance like the server', () {
    expect(point.contains(34.6305, 45.3205), isTrue); // ~70 م
    expect(point.contains(34.6312, 45.32), isFalse); // ~133 م
    expect(point.contains(34.6312, 45.32, accuracy: 40), isTrue); // 100 + 40
    expect(point.contains(34.6312, 45.32, accuracy: 500), isTrue); // تا ٥٠ م
    expect(point.contains(34.6320, 45.32, accuracy: 500), isFalse); // ~222 م > 150
  });

  test('outside message names the place and the distance', () {
    expect(AttendancePointService.outsideMessage(point, 34.6302, 45.3201), isNull);
    final m = AttendancePointService.outsideMessage(point, 34.6312, 45.32)!;
    expect(m, contains('«بنکەی جادە»'));
    expect(m, contains('100 مەتری'));
    expect(m, contains('مەتر لە'));
    expect(AttendancePointService.outsideMessage(point, 34.70, 45.32)!, contains('کم'));
  });

  testWidgets('blocked sheet appears when outside, nothing when inside or without a point', (tester) async {
    addTearDown(() => AttendancePointService.debugMine = null);
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      ctx = c;
      return const Scaffold();
    })));

    AttendancePointService.debugMine = () async => null;
    expect(await ensureInsideAttendancePoint(ctx, null), isTrue);

    AttendancePointService.debugMine = () async => point;
    expect(await ensureInsideAttendancePoint(ctx, _pos(34.6301, 45.3201)), isTrue);

    const off = AttendancePoint(lat: 34.63, lng: 45.32, radius: 100, on: false);
    AttendancePointService.debugMine = () async => off;
    expect(await ensureInsideAttendancePoint(ctx, _pos(34.70, 45.40)), isTrue);

    AttendancePointService.debugMine = () async => point;
    final f = ensureInsideAttendancePoint(ctx, _pos(34.64, 45.32));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('point-blocked')), findsOneWidget);
    expect(find.textContaining('«بنکەی جادە»'), findsOneWidget);
    await tester.tap(find.text('تێگەیشتم'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(await f, isFalse);

    AttendancePointService.debugMine = () async => point;
    final g = ensureInsideAttendancePoint(ctx, null);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('GPS هەڵبکە'), findsOneWidget);
    await tester.tap(find.text('تێگەیشتم'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(await g, isFalse);
  });

  testWidgets('picker: tap the map to place, radius chips, save enabled only after a change', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FeatureService.current.value = const Features({'attendance_point': true});
    addTearDown(() => FeatureService.current.value = const Features());

    await tester.pumpWidget(const MaterialApp(home: PlaceEditorScreen(people: [PlacePerson(id: 1, name: 'ئەحمەد', job: 'supervisor')])));
    await tester.pump();
    expect(find.text('ئەحمەد'), findsOneWidget);
    expect(find.textContaining('دەست لە نەخشە بدە'), findsOneWidget);
    FilledButton save() => tester.widget<FilledButton>(find.ancestor(
        of: find.text('دانانی شوێن'), matching: find.byWidgetPredicate((w) => w is FilledButton)));
    expect(save().onPressed, isNull);

    await tester.tapAt(const Offset(200, 300));
    await tester.pump(const Duration(milliseconds: 600)); // نەخشە چاوەڕێی دوو-دەستلێدان دەکات
    await tester.pump();
    expect(find.textContaining('دەست لە نەخشە بدە'), findsNothing);
    expect(save().onPressed, isNotNull);

    await tester.tap(find.text('300 م'));
    await tester.pump();
    expect(find.text('300 مەتر'), findsOneWidget);
    expect(find.byKey(const Key('point-clear')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('picker: editing an existing point shows remove and warns when the switch is off', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
        home: PlaceEditorScreen(people: [PlacePerson(id: 1, name: 'ئەحمەد')], initial: point)));
    await tester.pump();
    expect(find.text('100 مەتر'), findsOneWidget);
    expect(find.byKey(const Key('point-clear')), findsOneWidget);
    expect(find.textContaining('سنووردارکردن بە شوێنی کارکردن کوژاوەیە'), findsOneWidget);
    FilledButton save() => tester.widget<FilledButton>(find.ancestor(
        of: find.text('پاشەکەوتکردن'), matching: find.byWidgetPredicate((w) => w is FilledButton)));
    expect(save().onPressed, isNull, reason: 'nothing changed yet');
    await tester.tap(find.text('200 م'));
    await tester.pump();
    expect(save().onPressed, isNotNull);
  });
}
