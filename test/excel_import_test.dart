// test/excel_import_test.dart
//
// 📥 نوێکردنەوەی لیستەکان بە Excel: ئۆتۆمبێل، مەخزەن، زانیاری تایبەتی.
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/excel_import_screen.dart';
import 'package:kalar_waste_attendance/services/excel_import.dart';
import 'package:kalar_waste_attendance/services/import_lists.dart';
import 'package:kalar_waste_attendance/services/xlsx_writer.dart';

final drivers = <Map<String, Object?>>[
  {'id': 7, 'name': 'هێمن عومەر'},
  {'id': 8, 'name': 'دلێر کەریم'},
  {'id': 9, 'name': 'دلێر کەریم'},
];
final vehicles = vehiclesSpec([
  {'id': 1, 'name': 'کابیسە 1', 'plate': '12345', 'kind': 'compactor', 'driver_id': 7, 'active': true, 'year': 2015},
  {'id': 2, 'name': 'لۆری 2', 'plate': '67890', 'kind': 'truck', 'driver_id': null, 'active': true, 'fuel_quota': 400},
], drivers);
final store = storeItemsSpec([
  {'id': 5, 'name': 'جزمە', 'unit': 'جووت', 'kind': 'item', 'min_qty': 10, 'life_days': 180, 'on_hand': 40, 'active': true},
  {'id': 6, 'name': 'گازی ئۆتۆمبێل', 'unit': 'لیتر', 'kind': 'fuel', 'min_qty': 500, 'life_days': null, 'on_hand': 1200, 'active': true},
]);
final private = privateSpec([
  {'id': 11, 'name': 'ئارام کەریم', 'national_id': '123', 'birth_date': '1990-05-21', 'address': null, 'emergency_name': null, 'emergency_phone': null},
  {'id': 12, 'name': 'سامان ئەحمەد', 'national_id': null, 'birth_date': null, 'address': null, 'emergency_name': null, 'emergency_phone': null},
]);

/// فایلێک وەک ئەوەی بەکارهێنەر دەیگۆڕێت: ستوونەکان هەمان ڕیزی دابەزاندنن
Uint8List file(ImportSpec spec, List<List<Object?>> rows) {
  final s = XSheet('x')
    ..add([XCell(spec.title)])
    ..add([const XCell('ڕێنمایی')])
    ..add([for (final h in ['ژ', importIdHeader, for (final f in spec.fields) f.header, if (spec.allowState) importStateHeader]) XCell(h)]);
  for (final (i, r) in rows.indexed) {
    s.add([XCell(i + 1), for (final v in r) XCell(v)]);
  }
  return buildXlsx([s]);
}

void main() {
  test('download and read back unchanged: nothing to do, for all three lists', () {
    for (final spec in [vehicles, store, private]) {
      final p = planImport(spec, buildImportTemplate(spec));
      expect(p.errors, isEmpty, reason: spec.job);
      expect(p.changes, isEmpty, reason: spec.job);
      expect(p.same, spec.rows.length, reason: spec.job);
    }
  });

  test('vehicles: new, changed, driver by name, mistakes by row', () {
    final p = planImport(vehicles, file(vehicles, [
      [1, 'کابیسە 1', '12345', 'کابیسە', 'هێمن عومەر', null, '٢٠١٧', null, null, null, null, 'چالاک'],
      [2, 'لۆری 2', '67890', 'لۆری', '', null, null, null, null, 450, null, 'ناچالاک'],
      [null, 'تانکەری ئاو', '55555', 'تانکەر', 'دلێر کەریم (9)', 'Volvo', 2020, 'سپی', null, null, null, ''],
    ]));
    expect(p.errors, isEmpty);
    expect(p.of(ImportChangeKind.changed).single.what, ['ساڵ: 2015 بۆ 2017']);
    final off = p.of(ImportChangeKind.deactivated).single;
    expect(off.what, ['گازی مانگانە (لیتر): 400 بۆ 450']);
    final added = p.of(ImportChangeKind.added).single;
    expect(added.values['driver_id'], 9, reason: 'two drivers share a name: the number picks one');
    expect(added.values['kind'], 'tanker');

    final bad = planImport(vehicles, file(vehicles, [
      [null, 'نوێ', '12345', 'کابیسە', null, null, null, null, null, null, null, ''],
      [1, 'کابیسە 1', '12345', 'فڕۆکە', null, null, null, null, null, null, null, ''],
      [2, 'لۆری 2', null, 'لۆری', 'کەسێکی نەناسراو', null, null, null, null, null, null, ''],
      [99, 'x', null, 'لۆری', null, null, null, null, null, null, null, ''],
      [null, 'y', null, 'لۆری', null, null, 1800, null, null, null, null, ''],
    ]));
    expect([for (final (l, _) in bad.errors) l], [4, 5, 6, 7, 8]);
    final msgs = [for (final (_, m) in bad.errors) m].join('\n');
    for (final m in ['«تابلۆ»: «12345» پێشتر هەیە (ژمارە 1)', '«جۆر»: «فڕۆکە» نەناسراوە (کابیسە', '«شۆفێر»: «کەسێکی نەناسراو» نەناسراوە',
        'ژمارە 99 لە سیستەمدا نییە', '«ساڵ» ژمارەیەکی دروست نییە']) {
      expect(msgs, contains(m));
    }
  });

  test('store: the count is sent only when it was changed', () {
    final p = planImport(store, file(store, [
      [5, 'جزمە', 'جووت', 'کەرەستە', 12, 180, 40, 'چالاک'],
      [6, 'گازی ئۆتۆمبێل', 'لیتر', 'گاز', 500, null, 1150, 'چالاک'],
      [null, 'دەستکێش', 'جووت', 'کەرەستە', 20, 90, 100, ''],
      [null, 'جزمە', 'جووت', 'کەرەستە', null, null, null, ''],
    ]));
    expect([for (final (_, m) in p.errors) m], ['«ناو»: «جزمە» پێشتر هەیە (ژمارە 5)']);
    final ok = planImport(store, file(store, [
      [5, 'جزمە', 'جووت', 'کەرەستە', 12, 180, 40, 'چالاک'],
      [6, 'گازی ئۆتۆمبێل', 'لیتر', 'گاز', 500, null, 1150, 'چالاک'],
      [null, 'دەستکێش', 'جووت', 'کەرەستە', 20, 90, 100, ''],
    ]));
    expect(ok.errors, isEmpty);
    final rows = ExcelImport.payload(store, ok);
    final boots = rows.firstWhere((r) => r['id'] == 5);
    expect(boots.containsKey('on_hand'), isFalse, reason: 'an old count must not overwrite today\'s stock');
    expect(boots['min_qty'], 12);
    expect(rows.firstWhere((r) => r['id'] == 6)['on_hand'], 1150);
    expect(rows.firstWhere((r) => r['id'] == null)['on_hand'], 100);
  });

  test('private: only existing people, dates in every common form', () {
    final p = planImport(private, file(private, [
      [11, 'ناوی گۆڕاو', '123', 33014, 'کەلار، گەڕەکی شەهیدان', 'باوکی', '0750 123 4567'],
      [12, 'سامان ئەحمەد', '٤٥٦', '21/5/1992', null, null, null],
      [null, 'کەسی نوێ', '789', null, null, null, null],
      [11, 'ئارام کەریم', null, '31/2/1990', null, null, null],
    ]));
    expect(p.errors.map((e) => e.$1), [6, 7]);
    expect(p.errors.first.$2, contains('تەنها ڕیزە هەبووەکان'));
    final arm = planImport(private, file(private, [
      [11, 'ناوی گۆڕاو', '123', 33014, 'کەلار', 'باوکی', '0750 123 4567'],
      [12, 'سامان ئەحمەد', '٤٥٦', '21/5/1992', null, null, null],
    ]));
    expect(arm.errors, isEmpty);
    final a = arm.changes.firstWhere((c) => c.id == 11);
    expect(a.title, 'ئارام کەریم', reason: 'the name column is only for reading');
    expect(a.values['birth_date'], '1990-05-21', reason: 'Excel date number');
    expect(a.values['emergency_phone'], '07501234567');
    expect(a.values.containsKey('name'), isFalse);
    expect(arm.changes.firstWhere((c) => c.id == 12).values, containsPair('birth_date', '1992-05-21'));
    expect(arm.changes.firstWhere((c) => c.id == 12).values, containsPair('national_id', '456'));
  });

  testWidgets('the shared page lists the changes and saves after asking', (t) async {
    t.view.physicalSize = const Size(420, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    (String, List<Map<String, dynamic>>)? sent;
    ExcelImport.debugApply = (job, rows) async {
      sent = (job, rows);
      return {'status': 'ok', 'added': 1, 'changed': 0};
    };
    addTearDown(() => ExcelImport.debugApply = null);
    await t.pumpWidget(MaterialApp(
      home: ExcelImportScreen(
        title: 'کەرەستەکانی مەخزەن بە Excel',
        file: 'x',
        load: () async => store,
        picker: () async => ('x.xlsx', file(store, [[null, 'دەستکێش', 'جووت', 'کەرەستە', 20, 90, 100, '']])),
      ),
    ));
    await t.tap(find.byKey(const Key('import-pick')));
    await t.pumpAndSettle();
    expect(find.text('دەستکێش'), findsOneWidget);
    await t.tap(find.byKey(const Key('import-apply')));
    await t.pumpAndSettle();
    await t.tap(find.text('تۆمارکردن').last);
    await t.pumpAndSettle();
    expect(sent?.$1, 'store_items_import');
    expect(sent?.$2.single['name'], 'دەستکێش');
  });
}
