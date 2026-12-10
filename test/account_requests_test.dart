import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/account_requests_screen.dart';
import 'package:kalar_waste_attendance/services/account_requests.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';

void main() {
  setUp(() => DeviceRequest.debugLoader = () async => const []);
  tearDown(() {
    AccountRequest.debugLoader = null;
    DeviceRequest.debugLoader = null;
  });

  Future<void> pump(WidgetTester t, List<AccountRequest> l) async {
    AccountRequest.debugLoader = () async => l;
    t.view.physicalSize = const Size(1000, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: AccountRequestsScreen(
          teams: [AttTeam(key: 'street', name: 'جادە')],
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('matched request offers one-tap approval', (t) async {
    await pump(t, [
      AccountRequest(
        id: 'a',
        name: 'ئەحمەد',
        phone: '07701112233',
        createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
        workerId: 7,
        workerName: 'ئەحمەد کەریم',
        workerTeam: 'جادە',
        workerJob: 'worker',
      ),
      AccountRequest(id: 'b', name: 'نەناسراو', phone: '07709990000', createdAt: DateTime.now()),
      AccountRequest(
        id: 'c',
        name: 'دووبارە',
        phone: '07500000000',
        createdAt: DateTime.now(),
        workerId: 8,
        workerName: 'سەلام',
        workerTaken: true,
      ),
    ]);
    expect(find.text('داواکاریی ئەکاونت'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.byKey(const ValueKey('approve-a')), findsOneWidget);
    expect(find.byKey(const ValueKey('approve-b')), findsNothing);
    expect(find.byKey(const ValueKey('approve-c')), findsNothing);
    expect(find.text('ژمارەکە هی ئەم کرێکارەیە'), findsOneWidget);
    expect(find.text('هیچ کرێکارێک بەم ژمارە مۆبایلە نییە'), findsOneWidget);
    expect(find.textContaining('پێشتر ئەکاونتی هەیە'), findsOneWidget);
    expect(find.text('5 خولەک لەمەوبەر'), findsOneWidget);
  });

  testWidgets('empty state', (t) async {
    await pump(t, const []);
    expect(find.text('هیچ داواکارییەک نییە'), findsOneWidget);
  });

  testWidgets('device requests get their own section', (t) async {
    DeviceRequest.debugLoader = () async => [
      DeviceRequest(
        id: 'd',
        name: 'کاوە',
        phone: '0750',
        requestedAt: DateTime.now(),
        boundAt: DateTime(2026, 11, 2),
        workerName: 'کاوە ئەحمەد',
        workerTeam: 'جادە',
      ),
    ];
    await pump(t, const []);
    expect(find.text('مۆبایلی نوێ'), findsOneWidget);
    expect(find.text('کاوە ئەحمەد'), findsOneWidget);
    expect(find.byKey(const ValueKey('allow-d')), findsOneWidget);
    expect(find.byKey(const ValueKey('deny-d')), findsOneWidget);
    expect(find.text('هیچ داواکارییەک نییە'), findsNothing);
  });

  test('fromMap', () {
    final r = AccountRequest.fromMap({
      'id': 'x',
      'name': ' ناو ',
      'phone': '0770',
      'created_at': '2026-12-10T09:00:00Z',
      'worker_id': 5,
      'worker_name': 'و',
      'worker_team': 'جادە',
      'worker_job': 'driver',
      'worker_taken': false,
    });
    expect(r.name, 'ناو');
    expect(r.matched, isTrue);
    expect(r.workerId, 5);
  });
}
