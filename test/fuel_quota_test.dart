import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/store/fuel_quota_screen.dart';
import 'package:kalar_waste_attendance/services/store_service.dart';

void main() {
  testWidgets('fuel quota: sorted by code, fill all, change one, save only changes', (t) async {
    t.view.physicalSize = const Size(430, 1400);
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
        StoreVehicle(id: 3, name: '220', driver: 'ئاراس', fuelMonth: 50),
        StoreVehicle(id: 1, name: '201', fuelQuota: 300),
        StoreVehicle(id: 2, name: '219', driver: 'هێرێم'),
      ]),
    ));
    await t.pumpAndSettle();

    // ڕیزبەندی ژمارەیی: 201 ← 219 ← 220
    final y = [for (final n in ['201', '219', '220']) t.getTopLeft(find.text(n)).dy];
    expect(y[0] < y[1] && y[1] < y[2], isTrue);
    expect(find.text('هیچ گۆڕانێک نییە'), findsOneWidget);

    await t.enterText(find.byKey(const Key('quota-all')), '450');
    await t.tap(find.byKey(const Key('quota-fill')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('quota-3')), '500');
    await t.pumpAndSettle();
    expect(find.text('1,400 لیتر'), findsOneWidget); // 450 + 450 + 500

    await t.tap(find.byKey(const Key('quota-save')));
    await t.pumpAndSettle();
    expect(sent, {1: 450, 2: 450, 3: 500});
  });
}
