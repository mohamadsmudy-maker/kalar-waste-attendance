// lib/services/import_lists.dart
//
// 📥 ئەو لیستانەی بە Excel نوێ دەکرێنەوە (بزوێنەرەکە: excel_import.dart):
//   ئۆتۆمبێل و ئامێر • کەرەستەی مەخزەن (لەگەڵ بڕی ئێستا) • زانیاری تایبەتی کارمەندان
// بۆ لیستێکی نوێ: ImportSpec ـێکی تر + فەنکشنێکی سێرڤەر + case ـێک لە once().
import 'package:supabase_flutter/supabase_flutter.dart';

import 'excel_import.dart';
import 'ops_service.dart' show vehicleKinds;

SupabaseClient get _db => Supabase.instance.client;

const storeKindNames = {'item': 'کەرەستە', 'fuel': 'گاز'};

/// شۆفێرەکان: ژمارە ← ناو (دوو ناوی وەک یەک ژمارەکەیان لەگەڵ دەنووسرێت)
Map<Object, String> driverChoices(List<Map<String, Object?>> drivers) {
  final count = <String, int>{};
  for (final d in drivers) {
    final n = '${d['name']}'.trim();
    count[n] = (count[n] ?? 0) + 1;
  }
  return {
    for (final d in drivers)
      d['id']!: count['${d['name']}'.trim()]! > 1 ? '${'${d['name']}'.trim()} (${d['id']})' : '${d['name']}'.trim(),
  };
}

ImportSpec vehiclesSpec(List<Map<String, Object?>> vehicles, List<Map<String, Object?>> drivers) => ImportSpec(
      job: 'vehicles_import',
      title: 'نوێکردنەوەی ئۆتۆمبێل و ئامێرەکان',
      sheet: 'ئۆتۆمبێلەکان',
      rows: vehicles,
      duplicateKeys: const ['name', 'plate'],
      note: 'شۆفێر: ناوی شۆفێر وەک لە ئەپەکەدایە',
      fields: [
        const ImportField('name', 'ناو', required: true, max: 60, width: 20),
        const ImportField('plate', 'تابلۆ', max: 30, width: 16),
        ImportField('kind', 'جۆر',
            type: ImportType.choice, required: true, choices: vehicleKinds, hint: vehicleKinds.values.join('، '), width: 12),
        ImportField('driver_id', 'شۆفێر', type: ImportType.choice, choices: driverChoices(drivers), width: 26),
        const ImportField('model', 'مۆدێل', max: 60, width: 16),
        const ImportField('year', 'ساڵ', type: ImportType.integer, min: 1950, max: 2100, width: 9),
        const ImportField('color', 'ڕەنگ', max: 30, width: 11),
        const ImportField('chassis', 'ژمارەی شاسی', max: 40, width: 22),
        const ImportField('fuel_quota', 'گازی مانگانە (لیتر)', type: ImportType.number, min: 0, max: 100000, width: 16),
        const ImportField('note', 'تێبینی', max: 300, width: 26),
      ],
    );

ImportSpec storeItemsSpec(List<Map<String, Object?>> items) => ImportSpec(
      job: 'store_items_import',
      title: 'نوێکردنەوەی کەرەستەکانی مەخزەن',
      sheet: 'کەرەستەکان',
      rows: items,
      duplicateKeys: const ['name'],
      note: 'بڕی ئێستا: ئەوەی بەڕاستی لە مەخزەندایە؛ ئەگەر بیگۆڕیت وەک ژماردن تۆمار دەکرێت',
      fields: [
        const ImportField('name', 'ناو', required: true, max: 60, width: 26),
        const ImportField('unit', 'یەکە', required: true, max: 20, width: 10),
        ImportField('kind', 'جۆر',
            type: ImportType.choice, required: true, choices: storeKindNames, hint: storeKindNames.values.join('، '), width: 10),
        const ImportField('min_qty', 'کەمترین بڕ', type: ImportType.number, min: 0, max: 1000000, width: 12),
        const ImportField('life_days', 'ماوەی بەکارهێنان (ڕۆژ)', type: ImportType.integer, min: 1, max: 3650, width: 18),
        const ImportField('on_hand', 'بڕی ئێستا (ژماردن)',
            type: ImportType.number, min: 0, max: 1000000, width: 16, onlyIfChanged: true),
      ],
    );

ImportSpec privateSpec(List<Map<String, Object?>> rows) => ImportSpec(
      job: 'private_import',
      title: 'زانیاری تایبەتی کارمەندان',
      sheet: 'زانیاری تایبەتی',
      rows: rows,
      allowNew: false,
      allowState: false,
      note: 'ئەم فایلە زانیاری هەستیاری تێدایە؛ دوای بەکارهێنان بیسڕەوە',
      fields: const [
        ImportField('name', 'ناوی سیانی', readOnly: true, width: 30),
        ImportField('national_id', 'ژمارەی ناسنامە', max: 40, width: 18),
        ImportField('birth_date', 'لەدایکبوون', type: ImportType.date, width: 13),
        ImportField('address', 'ناونیشان', max: 300, width: 28),
        ImportField('emergency_name', 'کەسی پەیوەندی (کاتی پێویست)', max: 120, width: 24),
        ImportField('emergency_phone', 'مۆبایلی کەسی پەیوەندی', type: ImportType.phone, max: 30, width: 18),
      ],
    );

class ImportLists {
  ImportLists._();

  static Future<ImportSpec> vehicles() async {
    final v = await _db
        .from('vehicles')
        .select('id, name, plate, kind, driver_id, active, model, year, color, chassis, fuel_quota, note')
        .order('name') as List;
    final d = await _db.from('workers').select('id, name').eq('job', 'driver').eq('active', true).order('name') as List;
    return vehiclesSpec([for (final r in v) Map<String, Object?>.from(r as Map)],
        [for (final r in d) Map<String, Object?>.from(r as Map)]);
  }

  static Future<ImportSpec> storeItems() async {
    final r = await _db.rpc('store_stock') as List;
    return storeItemsSpec([
      for (final m in r.cast<Map>())
        {
          'id': m['item_id'],
          'name': m['name'],
          'unit': m['unit'],
          'kind': m['kind'],
          'min_qty': m['min_qty'],
          'life_days': m['life_days'],
          'on_hand': m['on_hand'],
          'active': m['active'] != false,
        },
    ]);
  }

  static Future<ImportSpec> private() async {
    final w = await _db.from('workers').select('id, name').eq('active', true).order('name') as List;
    final p = await _db
        .from('worker_private')
        .select('worker_id, national_id, birth_date, address, emergency_name, emergency_phone') as List;
    final by = {for (final r in p.cast<Map>()) r['worker_id']: r};
    return privateSpec([
      for (final r in w.cast<Map>())
        {
          'id': r['id'],
          'name': r['name'],
          for (final k in ['national_id', 'birth_date', 'address', 'emergency_name', 'emergency_phone']) k: by[r['id']]?[k],
        },
    ]);
  }
}
