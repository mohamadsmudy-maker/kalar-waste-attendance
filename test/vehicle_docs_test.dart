// test/vehicle_docs_test.dart
//
// 🚛 ئۆتۆمبێلەکان: خوێندنەوەی لیست، فلتەری دۆخ، پرۆفایل و بەڵگەنامەکان
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/vehicle_profile_screen.dart';
import 'package:kalar_waste_attendance/screens/admin/vehicles_tab.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/ops_service.dart';

Widget _wrap(Widget w) => MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: w)));

void main() {
  final today = DateTime.now();
  DateTime inDays(int n) => DateTime(today.year, today.month, today.day + n);
  const drivers = [
    AttWorker(id: 5, team: 'compactor', name: 'محمد محمود محمد', phone: '07501234567', job: 'driver'),
    AttWorker(id: 6, team: 'compactor', name: 'کاروان ئەحمەد', job: 'driver'),
    AttWorker(id: 7, team: 'street', name: 'کاروان ئەحمەد', job: 'worker'),
  ];

  test('parse a list copied from Excel', () {
    final d = parseVehicleLines(
      'ناو\tتابلۆ\tجۆر\tشۆفێر\tمۆدێل\tساڵ\tساڵانە\n'
      'کابیسە ١\t12345\tکابیسە\tمحمد محمود محمد\tMercedes\t2015\t2027-03-15\n'
      'لۆری ٢\t67890\tلۆری\t0750 123 4567\tVolvo\t2018\t15/3/2027\n'
      'شۆفڵ ١\t\t\tکاروان ئەحمەد\n'
      'دووبارە\t12345\n'
      '\tبێ ناو\n',
      workers: drivers,
      existingPlates: const ['99999'],
    );
    expect(d.length, 5);
    expect(d[0].name, 'کابیسە ١');
    expect(d[0].kind, 'compactor');
    expect(d[0].driverId, 5);
    expect(d[0].year, 2015);
    expect(d[0].annual, DateTime(2027, 3, 15));
    expect(d[1].kind, 'truck');
    expect(d[1].driverId, 5, reason: 'matched by phone');
    expect(d[1].annual, DateTime(2027, 3, 15), reason: 'dd/mm/yyyy');
    expect(d[2].kind, 'loader', reason: 'kind guessed from the name');
    expect(d[2].driverId, isNull, reason: 'two people with that name');
    expect(d[2].warning, isNotNull);
    expect(d[2].ok, isTrue);
    expect(d[3].ok, isFalse, reason: 'same plate twice');
    expect(d[4].ok, isFalse, reason: 'no name');
  });

  test('expiry levels', () {
    expect(expiryLevel(null), -1);
    expect(expiryLevel(inDays(-1)), 2);
    expect(expiryLevel(inDays(10)), 1);
    expect(expiryLevel(inDays(60)), 0);
  });

  testWidgets('vehicles tab: status tiles filter the list', (t) async {
    t.view.physicalSize = const Size(1300, 2200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_wrap(VehiclesTab(
      preview: const [
        VehicleMonth(vehicleId: 1, name: 'کابیسە ١', plate: '12345', kind: 'compactor', driver: 'محمد', days: 2, trips: 3,
            fuelLiters: 10, fuelCost: 1000, repairs: 0, repairCost: 0, openRepairs: 0),
        VehicleMonth(vehicleId: 2, name: 'لۆری ٢', kind: 'truck', days: 0, trips: 0,
            fuelLiters: 0, fuelCost: 0, repairs: 0, repairCost: 0, openRepairs: 0),
      ],
      previewInfo: [
        VehicleInfo(id: 1, name: 'کابیسە ١', plate: '12345', driverId: 5, driverName: 'محمد', annualUntil: inDays(200),
            licenseDocs: 1, licenseUntil: inDays(300), model: 'Mercedes', year: 2015),
        VehicleInfo(id: 2, name: 'لۆری ٢', kind: 'truck', annualUntil: inDays(5)),
      ],
    )));
    await t.pump();
    expect(find.text('KV-0001'), findsOneWidget);
    expect(find.text('KV-0002'), findsOneWidget);
    expect(find.text('5 ڕۆژ ماوە'), findsOneWidget);
    await t.tap(find.byKey(const Key('vstat-docs')));
    await t.pump();
    expect(find.text('KV-0001'), findsNothing);
    expect(find.text('KV-0002'), findsOneWidget);
    await t.tap(find.byKey(const Key('vstat-docs')));
    await t.pump();
    await t.enterText(find.byKey(const Key('vehicle-search')), 'Mercedes');
    await t.pump();
    expect(find.text('KV-0001'), findsOneWidget);
    expect(find.text('KV-0002'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('vehicle profile: docs, missing kinds and driver licence (phone)', (t) async {
    t.view.physicalSize = const Size(412, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: VehicleProfileScreen(
        info: VehicleInfo(id: 3, name: 'کابیسە ٣', plate: '225 کەلار', driverId: 5, driverName: 'محمد محمود محمد',
            driverPhone: '07501234567', annualUntil: inDays(-3), model: 'Mercedes', year: 2015, chassis: 'WDB123'),
        previewDocs: [
          VehicleDoc(id: 'a', kind: 'annual', title: 'ساڵانە (سەنەوییە)', expiresOn: inDays(-3)),
          VehicleDoc(id: 'b', kind: 'annual', title: 'ساڵانە (سەنەوییە)', expiresOn: inDays(-368)),
          VehicleDoc(id: 'c', kind: 'insurance', title: 'بیمە', expiresOn: inDays(90)),
        ],
      ),
    ));
    await t.pump();
    expect(find.text('KV-0003'), findsOneWidget);
    expect(find.text('بەسەرچووە (3 ڕۆژ)'), findsWidgets);
    expect(find.byKey(const ValueKey('vdoc-missing-ownership')), findsOneWidget);
    expect(find.byKey(const ValueKey('vdoc-missing-annual')), findsNothing);
    expect(find.text('مێژوو (1 بەڵگەنامەی کۆن)'), findsOneWidget);
    expect(find.text('تۆمار نەکراوە'), findsWidgets, reason: 'no licence on file');
    expect(t.takeException(), isNull);
  });

  testWidgets('bulk add: check shows ready and rejected rows', (t) async {
    t.view.physicalSize = const Size(412, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: VehicleBulkAddScreen(workers: drivers, existingPlates: ['12345'])));
    await t.enterText(find.byKey(const Key('bulk-text')), 'کابیسە ٩\t555\nکۆن\t12345');
    await t.tap(find.byKey(const Key('bulk-check')));
    await t.pump();
    expect(find.text('1 لە 2 ئامادەن • 1 هەڵەیان تێدایە و زیاد ناکرێن'), findsOneWidget);
    expect(find.text('زیادکردنی 1 ئۆتۆمبێل'), findsOneWidget);
    expect(find.text('ئەم تابلۆیە پێشتر هەیە'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
