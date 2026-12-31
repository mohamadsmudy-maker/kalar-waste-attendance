// test/accessibility_test.dart
//
// ♿ شاشە سەرەکییەکانی مەیدان: دوگمە ≥ 48 (بە دەستکێشیش)، هەموو دوگمەیەک ناوی هەیە،
// و بە نووسینی ٢ ئەوەندە گەورە (ڕێکخستنی مۆبایل) هیچ شتێک تێک ناچێت.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kalar_waste_attendance/screens/attendance_screen.dart';
import 'package:kalar_waste_attendance/screens/help_screen.dart';
import 'package:kalar_waste_attendance/screens/login_screen.dart';
import 'package:kalar_waste_attendance/screens/store/store_home.dart';
import 'package:kalar_waste_attendance/screens/worker/driver_card.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/duty_service.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:kalar_waste_attendance/services/ops_service.dart';
import 'package:kalar_waste_attendance/services/store_service.dart';
import 'package:kalar_waste_attendance/theme.dart';

const me = AppUser(
  id: 'u',
  role: 'worker',
  workerId: 1,
  workerName: 'ئەحمەد',
  workerShifts: [WorkerShift(key: 'morning', name: 'شەفتی بەیانیان', start: '05:00', end: '13:00')],
  workerFaceStatus: 'approved',
);

Widget supervisor({bool home = false}) => AttendanceScreen(
      home: home,
      staffId: 5,
      me: home ? const AppUser(id: 'u', role: 'supervisor', workerId: 5, workerName: 'چاودێر', teams: ['street']) : null,
      testData: (
        const [AttTeam(key: 'street', name: 'سەر جادە')],
        const [AttShift(key: 'morning', name: 'شەفتی بەیانیان')],
        [
          AttRosterEntry(workerId: 1, name: 'ئەحمەد', startedAt: DateTime(2026, 11, 23, 5, 31)),
          const AttRosterEntry(workerId: 2, name: 'کەریم'),
          const AttRosterEntry(workerId: 3, name: 'سەلام', onLeave: true),
          const AttRosterEntry(workerId: 4, name: 'مام ڕەسوڵ', hasPhone: false),
        ],
      ),
    );

AppUser person(String job) => AppUser.fromMap({
      'id': 'u', 'role': 'worker', 'name': 'دانا',
      'worker': {
        'id': 1, 'name': 'دانا', 'team': 'street', 'job': job, 'team_name': 'سەر جادە', 'face_status': 'approved',
        'shifts': [
          {'key': 'morning', 'name': 'شەفتی بەیانیان', 'start': '05:00', 'end': '13:00'},
        ],
      },
    });

/// فۆنتە ڕاستەقینەکانی ئەپ (فۆنتی بنەڕەتی تاقیکردنەوە هەر پیتێک وەک چوارگۆشەیەکی پان دەکێشێت)
Future<void> loadFonts() async {
  Future<void> font(String fam, String path) async {
    if (!File(path).existsSync()) return;
    final l = FontLoader(fam)..addFont(Future.value(ByteData.sublistView(File(path).readAsBytesSync())));
    await l.load();
  }

  await font('KGoran', 'assets/fonts/KGoran.ttf');
  await font('Rabar', 'assets/fonts/Rabar.ttf');
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) await font('MaterialIcons', '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
}

Future<void> pump(WidgetTester t, Widget w, {double scale = 1}) async {
  t.view.physicalSize = const Size(412 * 2.6, 900 * 2.6);
  t.view.devicePixelRatio = 2.6;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    builder: (c, child) =>
        MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
    home: w,
  ));
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(loadFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FeatureService.current.value = const Features({'self_attendance': true});
    WorkerHome.storeKeeperCheck = () async => true;
    WorkerHome.vehicleLoader = () async => const [Vehicle(id: 11, name: '911', driverId: 1)];
    DriverCard.loader = (_, _) async => const DriverStreets(shift: 'morning', hoods: ['شێروانە'], total: 52, left: 18);
    StoreHomeCards.loader = () async => (
          const [StoreItem(id: 1, name: 'گسک', unit: 'دانە', kind: 'item', minQty: 20, inQty: 100, onHand: 6)],
          const <StoreVehicle>[],
          const <StoreMove>[],
        );
  });
  tearDown(() {
    FeatureService.current.value = const Features();
    WorkerHome.storeKeeperCheck = null;
    WorkerHome.vehicleLoader = null;
    DriverCard.loader = DriverStreets.load;
  });

  final screens = <String, Widget Function()>{
    'worker': () => const WorkerHome(me: me),
    'login': () => const LoginScreen(),
    'help': () => const HelpScreen(),
    'supervisor': supervisor,
    'supervisor home': () => supervisor(home: true),
    'driver': () => WorkerHome(me: person('driver')),
    'store keeper': () => WorkerHome(me: person('staff')),
  };

  screens.forEach((name, w) {
    testWidgets('$name: tap targets and labels', (t) async {
      final h = t.ensureSemantics();
      await pump(t, w());
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      h.dispose();
    });
    testWidgets('$name: works with 200% text', (t) async {
      await pump(t, w(), scale: 2);
      expect(t.takeException(), isNull);
    });
  });
}
