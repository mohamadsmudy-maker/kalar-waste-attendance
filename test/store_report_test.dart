import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/store/store_report_screen.dart';
import 'package:kalar_waste_attendance/services/store_lot_service.dart';
import 'package:kalar_waste_attendance/services/store_report.dart';
import 'package:kalar_waste_attendance/services/store_service.dart';
import 'package:kalar_waste_attendance/services/xlsx_writer.dart';

StoreReport sample(ReportRange r) => StoreReport.fromMap({
  'from': ReportRange.iso(r.from),
  'to': ReportRange.iso(r.to),
  'bucket': r.span == ReportSpan.year ? 'month' : 'day',
  'totals': {'value': 180000, 'moves': 6, 'fuel': 120, 'items': 7, 'people': 2, 'vehicles': 1, 'workshop': 30000},
  'prev': {'value': 150000, 'fuel': 90, 'items': 5},
  'items': [
    {'id': 1, 'name': 'گاز (گازۆیل)', 'unit': 'لیتر', 'kind': 'fuel', 'given': 120, 'value': 120000, 'vehicles': 1, 'on_hand': 380},
    {'id': 2, 'name': 'گسک', 'unit': 'دانە', 'kind': 'item', 'given': 4, 'returned': 1, 'value': 20000, 'people': 2, 'on_hand': 196},
    {'id': 3, 'name': 'هێلەک', 'unit': 'دانە', 'kind': 'item', 'given': 3, 'value': 10000, 'people': 1, 'on_hand': 197},
  ],
  'series': [
    {'b': ReportRange.iso(r.from), 'item': 2, 'qty': 4, 'value': 20000},
    {'b': ReportRange.iso(r.from), 'item': 1, 'qty': 120, 'value': 120000},
  ],
  'workers': [
    {
      'id': 26, 'name': 'ئەسماعیل حسێن', 'team': 'بازاڕ', 'qty': 6, 'value': 25000, 'moves': 3,
      'items': [
        {'item': 'هێلەک', 'unit': 'دانە', 'qty': 3, 'returned': 0},
        {'item': 'گسک', 'unit': 'دانە', 'qty': 3, 'returned': 1},
      ],
    },
    {
      'id': 7, 'name': 'کاروان', 'team': 'جادە', 'qty': 1, 'value': 5000, 'moves': 1,
      'items': [{'item': 'گسک', 'unit': 'دانە', 'qty': 1, 'returned': 0}],
    },
  ],
  'vehicles': [
    {'id': 1, 'name': 'کابیسە ١ (12345)', 'driver': 'هەڵۆ', 'fuel': 120, 'fuel_value': 120000, 'workshop': 30000, 'value': 150000, 'km': 600},
  ],
  'drivers': [
    {'id': 9, 'name': 'هەڵۆ', 'fuel': 120, 'fuel_value': 120000, 'km': 600, 'vehicles': ['کابیسە ١ (12345)']},
  ],
  'workshop': [
    {'item': 'فلتەر', 'unit': 'دانە', 'qty': 2, 'value': 30000, 'vehicles': 1},
  ],
});

void main() {
  // ReceiptsCard.loader ی static ـە: لە هەر تاقیکردنەوەیەکدا دادەنرێت و دواتر لادەبرێت
  setUp(() => ReceiptsCard.loader = (f, t) async => const []);
  tearDown(() => ReceiptsCard.loader = null);

  testWidgets('receipts card groups lines of one receipt and shows totals', (t) async {
    ReceiptsCard.loader = (f, to) async => [
          StoreReceipt(id: 1, item: 'گاز', unit: 'لیتر', qty: 1000, cost: 900000, receiptNo: '55', supplier: 'کۆمپانیای نەوت', photo: 'receipts/2026/1.jpg', by: 'رشید', at: DateTime(2026, 12, 3)),
          StoreReceipt(id: 2, item: 'یەلەک', unit: 'دانە', qty: 40, cost: 200000, receiptNo: '55', supplier: 'کۆمپانیای نەوت', photo: 'receipts/2026/1.jpg', at: DateTime(2026, 12, 3)),
          StoreReceipt(id: 3, item: 'گسک', unit: 'دانە', qty: 20, at: DateTime(2026, 12, 5)),
        ];
    await t.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: ReceiptsCard(from: DateTime(2026, 12), to: DateTime(2026, 12, 31)))),
    ));
    await t.pumpAndSettle();
    expect(find.text('2 جار هاتن'), findsOneWidget);
    expect(find.text('1 بە وەسڵ'), findsOneWidget);
    expect(find.text('1,100,000 دینار'), findsOneWidget);
    expect(find.text('وەسڵ 55 • کۆمپانیای نەوت'), findsOneWidget);
    expect(find.text('1,000 لیتر گاز، 40 دانە یەلەک'), findsOneWidget);
    expect(find.byKey(const Key('receipt-photo-1')), findsOneWidget);
    expect(find.text('بێ ژمارەی وەسڵ'), findsOneWidget);
  });

  test('periods: week starts Saturday, month and year bounds, stepping', () {
    final w = ReportRange.of(ReportSpan.week, DateTime(2026, 12, 11)); // هەینی
    expect(w.from, DateTime(2026, 12, 5)); // شەممە
    expect(w.to, DateTime(2026, 12, 11));
    final m = ReportRange.of(ReportSpan.month, DateTime(2026, 2, 14));
    expect((m.from, m.to), (DateTime(2026, 2), DateTime(2026, 2, 28)));
    expect(m.shift(-1).label, 'کانوونی دووەم 2026');
    expect(ReportRange.of(ReportSpan.year, DateTime(2026, 6)).shift(1).label, 'ساڵی 2027');
  });

  test('chart buckets cover the whole range', () {
    final r = sample(ReportRange.of(ReportSpan.month, DateTime(2026, 12, 3)));
    expect(r.buckets.length, 31);
    final y = sample(ReportRange.of(ReportSpan.year, DateTime(2026, 3)));
    expect(y.buckets.length, 12);
    expect(y.bucketLabel(y.buckets.last), 'کانوونی یەکەم');
  });

  test('excel has a sheet per section', () {
    final bytes = StoreReportService.excel(sample(ReportRange.of(ReportSpan.month, DateTime(2026, 12))), 'کانوونی یەکەم 2026');
    expect(bytes.length, greaterThan(1000));
    expect(col(0), 'A');
  });

  testWidgets('report: totals, who took what, filter by item, vehicles', (t) async {
    t.view.physicalSize = const Size(430, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final asked = <ReportRange>[];
    StoreReportScreen.loader = (r) async {
      asked.add(r);
      return sample(r);
    };
    addTearDown(() => StoreReportScreen.loader = null);
    StoreReportScreen.lotsLoader = () async => [
          StoreLot(id: 1, itemId: 3, item: 'هێلەک', holder: 2, holderName: 'دلێر', qty: 10, given: 1, remaining: 9, at: DateTime.now()),
        ];
    addTearDown(() => StoreReportScreen.lotsLoader = null);

    await t.pumpWidget(const MaterialApp(home: StoreReportScreen()));
    await t.pumpAndSettle();

    // چاودێر: ١٠ وەرگرت، ١ دابەش کرد، ٩ لای ماوە
    await t.ensureVisible(find.byKey(const Key('list-supervisors')));
    await t.tap(find.byKey(const Key('list-supervisors')));
    await t.pumpAndSettle();
    expect(find.text('دلێر'), findsOneWidget);
    expect(find.text('دابەشی کرد: 1 • لای ماوە: 9'), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('list-workers')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('list-workers')));
    await t.pumpAndSettle();

    // کەرەستەکان: هێلەک ٣ بە کرێکار + ٩ لای چاودێر = ١٢
    expect(find.text('12 دانە'), findsOneWidget);
    expect(find.textContaining('لای 1 چاودێر بۆ دابەشکردن: 9'), findsOneWidget);
    expect(find.text('180,000'), findsOneWidget);
    expect(find.text('20٪ زیاتر لە مانگی پێشوو'), findsOneWidget); // 180k لە بەرامبەر 150k
    expect(find.byKey(const Key('report-chart')), findsOneWidget);
    expect(find.text('ئەسماعیل حسێن'), findsOneWidget);
    expect(find.text('گسک ×3 (گەڕاوە 1)'), findsOneWidget);

    // تەنها هێلەک ← کاروان دەرناکەوێت
    await t.ensureVisible(find.byKey(const Key('item-chip-3')));
    await t.tap(find.byKey(const Key('item-chip-3')));
    await t.pumpAndSettle();
    expect(find.text('کاروان'), findsNothing);
    expect(find.text('3 دانە'), findsWidgets);

    await t.ensureVisible(find.byKey(const Key('list-teams')));
    await t.tap(find.byKey(const Key('list-teams')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('team-بازاڕ')), findsOneWidget);
    expect(find.byKey(const Key('team-جادە')), findsNothing); // پاڵێوراوە بە هێلەک

    await t.ensureVisible(find.byKey(const Key('list-vehicles')));
    await t.tap(find.byKey(const Key('list-vehicles')));
    await t.pumpAndSettle();
    expect(find.text('کابیسە ١ (12345)'), findsOneWidget);
    expect(find.text('20.0 لیتر بۆ هەر 100 کم'), findsOneWidget);

    // ساڵ
    await t.tap(find.byKey(const Key('span-year')));
    await t.pumpAndSettle();
    expect(asked.last.span, ReportSpan.year);
    expect(find.text('ساڵی ${DateTime.now().year}'), findsOneWidget);
    await t.tap(find.byKey(const Key('period-prev')));
    await t.pumpAndSettle();
    expect(find.text('ساڵی ${DateTime.now().year - 1}'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
