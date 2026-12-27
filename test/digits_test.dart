// 🔢 ژمارەی کوردی «٦٠٠٠٠»، «60,000» و «49.99»: نابێت هیچیان بە بێدەنگی ببنە ژمارەیەکی تر.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kalar_waste_attendance/screens/store/fuel_quota_screen.dart';
import 'package:kalar_waste_attendance/screens/worker_profile_screen.dart';
import 'package:kalar_waste_attendance/screens/workshop/repair_form_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/auth_service.dart';
import 'package:kalar_waste_attendance/services/digits.dart';
import 'package:kalar_waste_attendance/services/ops_service.dart';
import 'package:kalar_waste_attendance/services/store_service.dart';
import 'package:kalar_waste_attendance/services/workshop_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> _server(WidgetTester? t, Future<http.Response> Function(http.Request) answer) async {
  SharedPreferences.setMockInitialValues({});
  Future<void> open() => Supabase.initialize(
        url: 'https://x.supabase.co',
        publishableKey: 'anon',
        httpClient: MockClient(answer),
        authOptions: const FlutterAuthClientOptions(
            localStorage: EmptyLocalStorage(), autoRefreshToken: false, detectSessionInUri: false),
      );
  t == null ? await open() : await t.runAsync(open);
  addTearDown(Supabase.instance.dispose);
}

http.Response _json(http.Request r, Object body, [int status = 200]) => http.Response(jsonEncode(body), status,
    headers: {'content-type': 'application/json; charset=utf-8'}, request: r);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('typed text to number', () {
    expect(latinDigits('کۆدی ٢٠١ و ۲۰۲'), 'کۆدی 201 و 202');
    expect([for (final s in ['60000', '60,000', '٦٠٠٠٠', '۶۰٬۰۰۰', ' 60 000 ', '\u200f٦٠,٠٠٠\u200e']) parseNum(s)],
        everyElement(60000));
    expect(parseNum('٢٫٥'), 2.5);
    expect(parseNum('1,250.5'), 1250.5);
    expect(parseNum('-3'), -3);
    // ژمارە نییە ← null (هەڵە پیشان دەدرێت)، نەک ژمارەیەکی هەڵە
    for (final s in ['', '  ', 'abc', '1.2.3', '2,5', '60,00', '12-5', '1e5', '0x10', 'NaN', 'Infinity', '.']) {
      expect(parseNum(s), isNull, reason: '«$s»');
    }
    expect(parseWhole('٢٠٢٤'), 2024);
    expect(parseWhole('12.0'), 12);
    expect(parseWhole('12.5'), isNull);
    // دینار وردەی نییە: خاڵ جیاکەرەوەی هەزارە
    expect(parseDinar('60.000'), 60000);
    expect(parseDinar('١.٢٥٠.٠٠٠'), 1250000);
    expect(parseDinar('1510.5'), 1510.5);
    expect([for (final v in <num>[12, 12.0, 49.99, 0.1 + 0.2, 1200]) numText(v)], ['12', '12', '49.99', '0.3', '1200']);
  });

  test('a shown quantity is never further than half a tenth from the real one', () {
    expect([for (final v in <num>[49.99, 0.97, 999.96, 1.95, -3.98, -0.01, 12.5, 1200]) storeQty(v)],
        ['50', '1', '1,000', '2', '-4', '0', '12.5', '1,200']);
    for (var i = 0; i <= 100000; i++) {
      final v = i / 100;
      expect((num.parse(storeQty(v).replaceAll(',', '')) - v).abs(), lessThan(.0501), reason: '$v');
    }
  });

  test('vehicle list from Excel: Kurdish year, date and phone', () {
    const driver = AttWorker(id: 7, team: 'street', name: 'ئازاد', phone: '07701234567', job: 'driver', shifts: []);
    final v = parseVehicleLines('لۆری 1\t123\tلۆری\t٠٧٧٠١٢٣٤٥٦٧\tهینۆ\t٢٠١٨\t٢٠٢٧-٠٣-١٥', workers: [driver]).single;
    expect((v.driverId, v.year, v.annual, v.error), (7, 2018, DateTime(2027, 3, 15), null));
    expect(parseVehicleLines('لۆری 1\t123\tلۆری\t\t\tنازانم').single.error, 'ساڵ هەڵەیە');
    expect(vehicleIdFromQr('KV-٠٠٠٥'), 5);
  });

  testWidgets('fields turn Kurdish digits into Latin while typing', (t) async {
    final whole = TextEditingController(), dec = TextEditingController();
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          TextField(key: const Key('w'), controller: whole, inputFormatters: wholeInput),
          TextField(key: const Key('d'), controller: dec, inputFormatters: decimalInput),
        ]),
      ),
    ));
    await t.enterText(find.byKey(const Key('w')), '٦٠٬٠٠٠');
    await t.enterText(find.byKey(const Key('d')), '٤٩٫٩٩');
    expect((whole.text, dec.text), ('60000', '49.99'));
    // نیشاندەر لە شوێنی خۆی دەمێنێت
    t.testTextInput.updateEditingValue(
        const TextEditingValue(text: '٤49.99', selection: TextSelection.collapsed(offset: 1)));
    await t.pump();
    expect((dec.text, dec.selection.baseOffset), ('449.99', 1));
  });

  testWidgets('repair form: Kurdish digits are money, not zero', (t) async {
    RepairDraft? got;
    await t.binding.setSurfaceSize(const Size(1300, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MaterialApp(
      home: RepairFormScreen(
        vehicle: const WorkshopVehicle(id: 1, name: 'کابیسە 1'),
        partNames: const {},
        storeItems: const [],
        scanned: true,
        onSave: (d) async {
          got = d;
          return const SaveResult('ok');
        },
      ),
    ));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('repair-work')), 'گۆڕینی برێک');
    await t.enterText(find.byKey(const Key('part-name-0')), 'پاتی برێک');
    await t.enterText(find.byKey(const Key('part-qty-0')), '٢');
    await t.enterText(find.byKey(const Key('part-price-0')), '١٠,٠٠٠');
    await t.enterText(find.byKey(const Key('repair-labor')), '٢٥٠٠٠');
    await t.pump();
    expect((t.widget(find.byKey(const Key('repair-total'))) as Text).data, contains('45,000'));
    await t.tap(find.byKey(const Key('repair-save')));
    await t.pumpAndSettle();
    expect((got?.labor, got?.parts.single.qty, got?.parts.single.price, got?.total), (25000, 2, 10000, 45000));
  });

  testWidgets('fuel quota: opened and saved untouched, nothing changes; broken text is not a deletion', (t) async {
    t.view.physicalSize = const Size(430, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    Map<int, num?>? sent;
    final old = StoreService.setFuelQuotas;
    StoreService.setFuelQuotas = (q) async {
      sent = q;
      return '${q.length}';
    };
    addTearDown(() => StoreService.setFuelQuotas = old);
    await t.pumpWidget(MaterialApp(
      home: FuelQuotaScreen(vehicles: const [
        StoreVehicle(id: 1, name: '201', fuelQuota: 49.99),
        StoreVehicle(id: 2, name: '202', fuelQuota: 33.333),
      ]),
    ));
    await t.pumpAndSettle();
    expect(find.text('49.99'), findsOneWidget);
    expect(find.text('هیچ گۆڕانێک نییە'), findsOneWidget);
    await t.enterText(find.byKey(const Key('quota-2')), '12.5.0');
    await t.tap(find.byKey(const Key('quota-save')));
    await t.pump();
    expect(find.text('بڕی 202 ژمارە نییە'), findsOneWidget);
    expect(sent, isNull);
    await t.enterText(find.byKey(const Key('quota-2')), '٣٥٫٥');
    await t.tap(find.byKey(const Key('quota-save')));
    await t.pumpAndSettle();
    expect(sent, {2: 35.5});
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('worker profile: food allowance «٦٠٬٠٠٠» is saved as 60000', (t) async {
    final saved = <Map<String, dynamic>>[];
    await _server(t, (r) async {
      if (r.method == 'PATCH' && r.url.path.endsWith('/workers')) saved.add(jsonDecode(r.body) as Map<String, dynamic>);
      return _json(r, <Object>[]);
    });
    t.view.physicalSize = const Size(1080, 9000);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    const worker = AttWorker(
        id: 1, team: 'street', name: 'ئەحمەد', phone: '07501234567', job: 'worker', shifts: [AttShiftSalary('morning', 330000)]);
    await t.pumpWidget(MaterialApp(
      home: WorkerProfileScreen(
        workerId: 1,
        mode: ProfileMode.admin,
        teams: const [AttTeam(key: 'street', name: 'سەر جادە')],
        shifts: const [AttShift(key: 'morning', name: 'بەیانیان')],
        loader: () async => (worker, WorkerPrivate(), const <WorkerDocument>[]),
        payLoader: () async => const [],
      ),
    ));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'دەرماڵەی خواردنی مانگانە (دینار)'), '٦٠٬٠٠٠');
    await t.pumpAndSettle(); // دوگمەی پاشەکەوت لە خوارەوە دێتە سەرەوە
    await t.tap(find.text('پاشەکەوتکردن'));
    for (var i = 0; i < 5; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(saved.single['food_allowance'], 60000);
    await t.pump(const Duration(seconds: 5));
  });

  test('sign in: the password of the card typed with a Kurdish keyboard', () async {
    final tried = <String>[];
    await _server(null, (r) async {
      final p = (jsonDecode(r.body) as Map)['password'] as String;
      tried.add(p);
      if (p != '123456') {
        return _json(r, {'code': 'invalid_credentials', 'message': 'Invalid login credentials'}, 400);
      }
      String b(Map m) => base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
      final exp = DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000;
      return _json(r, {
        'access_token': '${b({'alg': 'HS256', 'typ': 'JWT'})}.${b({'sub': 'u1', 'exp': exp})}.c2ln',
        'expires_in': 3600,
        'refresh_token': 'r1',
        'token_type': 'bearer',
        'user': {'id': 'u1', 'aud': 'authenticated', 'app_metadata': {}, 'user_metadata': {}, 'created_at': '2026-01-01T00:00:00Z'},
      });
    });
    await AuthService.signIn('07701234567', '١٢٣٤٥٦');
    expect(tried, ['١٢٣٤٥٦', '123456']);
    expect(AuthService.signedIn, isTrue);
    // پاسۆردێکی هەڵەی ئاسایی دوو جار تاقی ناکرێتەوە
    tried.clear();
    await expectLater(AuthService.signIn('07701234567', '654321'), throwsA(isA<AuthException>()));
    expect(tried, ['654321']);
  });
}
