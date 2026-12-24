import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/store/store_screen.dart';
import 'package:kalar_waste_attendance/screens/workshop/repair_requests_screen.dart';
import 'package:kalar_waste_attendance/screens/workshop/workshop_screen.dart';
import 'package:kalar_waste_attendance/services/app_settings.dart';
import 'package:kalar_waste_attendance/services/repair_request_service.dart';
import 'package:kalar_waste_attendance/services/store_service.dart';
import 'package:kalar_waste_attendance/services/workshop_service.dart';
import 'package:kalar_waste_attendance/theme.dart';
import 'package:kalar_waste_attendance/widgets/att_alert.dart';

Future<void> _pump(WidgetTester t, Widget home, {Size size = const Size(1536, 1400)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(theme: AppTheme.light(), home: home));
  await t.pumpAndSettle();
}

RepairRequest _req(String state, {String status = 'open'}) => RepairRequest(
      id: 1,
      vehicleId: 1,
      vehicle: '215',
      date: DateTime(2026, 12, 21),
      status: status,
      reqState: state,
      description: 'تایە',
      createdAt: DateTime(2026, 12, 21, 8),
      rejectReason: state == 'rejected' ? 'no_parts' : null,
    );

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
}

void main() {
  tearDown(() {
    AppSettings.font.value = AppFont.goran;
    AppColors.dark = false;
  });

  testWidgets('dialog buttons keep the chosen Kurdish font behind the number font', (t) async {
    for (final f in [AppFont.goran, AppFont.rabar]) {
      AppSettings.font.value = f;
      await _pump(
        t,
        AttAlert(
          key: UniqueKey(),
          title: const Text('دڵنیایت؟'),
          actions: [TextButton(onPressed: () {}, child: const Text('نەخێر')), FilledButton(onPressed: () {}, child: const Text('بەڵێ'))],
        ),
      );
      for (final label in ['نەخێر', 'بەڵێ']) {
        final s = DefaultTextStyle.of(t.element(find.text(label))).style;
        expect(s.fontFamily, AppTheme.latin);
        expect(s.fontFamilyFallback?.first, f.family, reason: 'the number font has no Kurdish letters');
      }
    }
  });

  test('tag text stays readable on its own tint', () {
    for (final c in [AppColors.present, AppColors.absent, AppColors.leave, AppColors.warn, AppColors.fuel, AppColors.brand]) {
      final bg = Color.alphaBlend(c.withValues(alpha: .11), AppColors.surface);
      expect(_contrast(AppColors.onTint(c), bg), greaterThanOrEqualTo(4.5), reason: '$c');
    }
  });

  testWidgets('gas page: tiles and search narrow the vehicles', (t) async {
    const gas = StoreItem(id: 1, name: 'گاز', unit: 'لیتر', kind: 'fuel', onHand: 420, inQty: 500);
    const vehicles = [
      StoreVehicle(id: 1, name: '201', driver: 'ئازاد', odometer: 1000, fuelMonth: 50, fuelQuota: 40),
      StoreVehicle(id: 2, name: '202', driver: 'دلێر', odometer: 2000, fuelMonth: 10, fuelQuota: 40),
      StoreVehicle(id: 3, name: '203', driver: 'سەلام'),
    ];
    await _pump(t, const StoreScreen(fuelOnly: true, preview: ([gas], vehicles, [])));
    expect(find.text('60 لە 80 لیتر دراوە • 2 ئۆتۆمبێل'), findsOneWidget);

    await t.tap(find.byKey(const Key('gas-filter-over')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('gas-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('gas-2')), findsNothing);

    await t.tap(find.byKey(const Key('gas-filter-nokm')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('gas-3')), findsOneWidget);
    expect(find.byKey(const ValueKey('gas-1')), findsNothing);

    await t.tap(find.byKey(const Key('gas-filter-all')));
    await t.enterText(find.byKey(const Key('gas-search')), 'دلێر');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('gas-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('gas-3')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('gas page on a phone: only gas buttons at the bottom', (t) async {
    const gas = StoreItem(id: 1, name: 'گاز', unit: 'لیتر', kind: 'fuel', onHand: 420, inQty: 500);
    await _pump(t, const StoreScreen(fuelOnly: true, preview: ([gas], [StoreVehicle(id: 1, name: '201')], [])),
        size: const Size(400, 860));
    expect(find.byKey(const Key('store-give')), findsOneWidget);
    expect(find.byKey(const Key('store-lots-mobile')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('workshop: vehicles that need attention come first, in their own section', (t) async {
    final list = [
      const WorkshopVehicle(id: 1, name: '201', driver: 'ئازاد'),
      WorkshopVehicle(id: 2, name: '222', driver: 'دلێر', shopSince: DateTime.now(), shopNote: 'بزوێنەر'),
      const WorkshopVehicle(id: 3, name: '215', driver: 'سەلام', openCount: 2),
    ];
    await _pump(t, WorkshopScreen(preview: (list, const [])));
    double y(String s) => t.getCenter(find.text(s)).dy;
    expect(find.text('سەرنجیان دەوێت'), findsOneWidget);
    expect(y('222'), y('215'));
    expect(y('201'), greaterThan(y('222')));
    expect(find.text('هۆکار: بزوێنەر'), findsOneWidget);

    await _pump(t, WorkshopScreen(key: UniqueKey(), preview: ([list.first], const [])));
    expect(find.text('سەرنجیان دەوێت'), findsNothing, reason: 'nothing needs attention');
  });

  testWidgets('repair steps: a rejected request ends there, a done one reaches the last step', (t) async {
    await _pump(t, Scaffold(body: RepairSteps(_req('rejected', status: 'rejected'))));
    expect(find.text('ڕەتکرایەوە'), findsOneWidget);
    expect(find.text('چاککرایەوە'), findsNothing);
    await _pump(t, Scaffold(body: RepairSteps(_req('accepted', status: 'done'))));
    expect(find.text('قبوڵکرا'), findsOneWidget);
    expect(find.text('چاککرایەوە'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
