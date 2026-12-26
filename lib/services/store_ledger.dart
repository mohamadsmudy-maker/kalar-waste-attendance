// lib/services/store_ledger.dart
//
// 📒 دەفتەری مەخزەن: هەموو هاتن و دانەکانی مانگێک (یان هەموو مێژوو) بە PDF،
// لەگەڵ بەراوردی هەر کاڵایەک: سەرەتا + هاتوو − دراو = کۆتایی،
// و پشکنینی ئەوەی کۆتایی لەگەڵ ئەوەی ئێستا لە مەخزەندایە وەکو یەک بێت.
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_tools.dart' show kurdishPdfTheme, pdfLogo;
import 'file_export.dart';
import 'pdf_palette.dart';
import 'store_report.dart' show kuMonths;
import 'store_service.dart' show storeQty;

num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;

/// بەراوردی کاڵایەک لە ماوەکەدا
class LedgerItem {
  const LedgerItem({
    required this.name,
    required this.unit,
    this.opening = 0,
    this.received = 0,
    this.returned = 0,
    this.adjusted = 0,
    this.given = 0,
    this.toLots = 0,
    this.lotGiven = 0,
    this.closing = 0,
    this.ledgerNow = 0,
    this.onHand = 0,
    this.held = 0,
    this.inCost = 0,
  });

  factory LedgerItem.fromMap(Map m) => LedgerItem(
    name: '${m['name'] ?? ''}',
    unit: '${m['unit'] ?? ''}',
    opening: _n(m['opening']),
    received: _n(m['received']),
    returned: _n(m['returned']),
    adjusted: _n(m['adjusted']),
    given: _n(m['given']),
    toLots: _n(m['to_lots']),
    lotGiven: _n(m['lot_given']),
    closing: _n(m['closing']),
    ledgerNow: _n(m['ledger_now']),
    onHand: _n(m['on_hand']),
    held: _n(m['held']),
    inCost: _n(m['in_cost']),
  );

  final String name, unit;
  final num opening,
      received,
      returned,
      adjusted,
      given,
      toLots,
      lotGiven,
      closing,
      ledgerNow,
      onHand,
      held,
      inCost;

  /// هەموو ئەوەی هاتە ناو مەخزەن
  num get inAll => received + returned + (adjusted > 0 ? adjusted : 0);

  /// هەموو ئەوەی لە مەخزەن دەرچوو
  num get outAll => given + toLots + (adjusted < 0 ? -adjusted : 0);

  /// سەرەتا + هاتوو − دراو
  num get expected => opening + inAll - outAll;

  /// ژمێریاری ماوەکە ڕێکە؟
  bool get periodOk => (expected - closing).abs() < .001;

  /// دەفتەر لەگەڵ ئەوەی ئێستا لە مەخزەندایە وەکو یەکە؟
  bool get stockOk => (ledgerNow - onHand).abs() < .001;

  bool get ok => periodOk && stockOk;
}

/// ڕیزێکی لیستەکە
class LedgerRow {
  const LedgerRow({
    required this.at,
    required this.kind,
    required this.item,
    required this.unit,
    required this.qty,
    required this.eff,
    this.who = '',
    this.by = '',
    this.note = '',
    this.cost,
  });

  factory LedgerRow.fromMap(Map m) => LedgerRow(
    at: DateTime.tryParse('${m['at']}')?.toLocal() ?? DateTime(2000),
    kind: '${m['k'] ?? ''}',
    item: '${m['item'] ?? ''}',
    unit: '${m['unit'] ?? ''}',
    qty: _n(m['qty']),
    eff: _n(m['eff']),
    who: '${m['who'] ?? ''}',
    by: '${m['by'] ?? ''}',
    note: '${m['note'] ?? ''}',
    cost: m['cost'] == null ? null : _n(m['cost']),
  );

  final DateTime at;
  final String kind, item, unit, who, by, note;
  final num qty, eff;
  final num? cost;

  /// ئایا هاتنە ناو مەخزەن (+)، دەرچوونە (−)، یان لە دەرەوەی مەخزەنە (چاودێر ← کرێکار)
  bool get isIn => eff > 0;
  bool get isOut => eff < 0;

  String get label => switch (kind) {
    'in' => 'هاتن',
    'out' => 'دان',
    'return' => 'گەڕانەوە',
    'adjust' => 'ڕاستکردنەوە',
    'lot' => 'دان بە چاودێر',
    'lot_back' => 'گەڕانەوە لە چاودێر',
    'lot_out' => 'چاودێر دای بە کرێکار',
    _ => kind,
  };
}

/// گازی ئۆتۆمبێلێک لە ماوەکەدا
class VehicleFuel {
  const VehicleFuel({
    required this.name,
    this.plate,
    this.driver,
    this.quota,
    this.months = 1,
    this.need,
    this.given = 0,
    this.times = 0,
    this.cost = 0,
  });

  factory VehicleFuel.fromMap(Map m) => VehicleFuel(
        name: '${m['name'] ?? ''}',
        plate: m['plate'] as String?,
        driver: m['driver'] as String?,
        quota: m['quota'] == null ? null : _n(m['quota']),
        months: _n(m['months']).toInt(),
        need: m['need'] == null ? null : _n(m['need']),
        given: _n(m['given']),
        times: _n(m['times']).toInt(),
        cost: _n(m['cost']),
      );

  final String name;
  final String? plate, driver;

  /// پێویستی مانگانە؛ need = quota × ژمارەی مانگەکانی ماوەکە
  final num? quota, need;
  final int months, times;
  final num given, cost;

  /// ماوە (نێگەتیڤ ← زیاتر دراوە)
  num? get left => need == null ? null : need! - given;
}

class StoreLedger {
  const StoreLedger({
    this.from,
    required this.to,
    this.items = const [],
    this.rows = const [],
    this.fuel = const [],
  });

  /// گازی هەر ئۆتۆمبێلێک (پێویست / دراو)
  final List<VehicleFuel> fuel;

  StoreLedger withFuel(List<VehicleFuel> f) => StoreLedger(from: from, to: to, items: items, rows: rows, fuel: f);

  factory StoreLedger.fromMap(Map m) => StoreLedger(
    from: m['from'] == null ? null : DateTime.tryParse('${m['from']}'),
    to: DateTime.tryParse('${m['to']}') ?? DateTime.now(),
    items: [
      for (final i in (m['items'] as List? ?? const []))
        LedgerItem.fromMap(i as Map),
    ],
    rows: [
      for (final r in (m['rows'] as List? ?? const []))
        LedgerRow.fromMap(r as Map),
    ],
    fuel: [
      for (final f in (m['fuel'] as List? ?? const []))
        VehicleFuel.fromMap(f as Map),
    ],
  );

  /// null ← هەموو مێژوو
  final DateTime? from;
  final DateTime to;
  final List<LedgerItem> items;
  final List<LedgerRow> rows;

  bool get allOk => items.every((i) => i.ok);

  /// ناوی ماوەکە بە کوردی
  String get period {
    final f = from;
    if (f == null) return 'هەموو مێژوو (تا ${to.day}/${to.month}/${to.year})';
    if (f.day == 1 &&
        f.year == to.year &&
        f.month == to.month &&
        DateTime(to.year, to.month + 1, 0).day == to.day) {
      return '${kuMonths[f.month - 1]} ${f.year}';
    }
    if (f.month == 1 &&
        f.day == 1 &&
        to.month == 12 &&
        to.day == 31 &&
        f.year == to.year) {
      return 'ساڵی ${f.year}';
    }
    return '${f.day}/${f.month}/${f.year} — ${to.day}/${to.month}/${to.year}';
  }

  /// بۆ تاقیکردنەوە دەگۆڕدرێت
  static Future<StoreLedger> Function(DateTime? from, DateTime? to)
  loader = (from, to) async {
    String? d(DateTime? x) => x == null
        ? null
        : '${x.year}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';
    final r = await Supabase.instance.client.rpc(
      'store_ledger',
      params: {'p_from': d(from), 'p_to': d(to)},
    );
    final m = r as Map;
    if (m['status'] != 'ok') throw Exception('${m['status']}');
    final f = await Supabase.instance.client.rpc(
      'store_fuel_by_vehicle',
      params: {'p_from': d(from), 'p_to': d(to)},
    ) as List;
    return StoreLedger.fromMap(m).withFuel([for (final x in f) VehicleFuel.fromMap(x as Map)]);
  };

  static Future<StoreLedger> load(DateTime? from, DateTime? to) =>
      loader(from, to);
}

class StoreLedgerPdf {
  StoreLedgerPdf._();

  static Future<Uint8List> build(StoreLedger l) async {
    final theme = await kurdishPdfTheme();
    final logo = await pdfLogo();
    final doc = pw.Document(
      theme: theme,
      title: 'دەفتەری مەخزەن — ${l.period}',
    );
    final now = DateTime.now();
    const deep = PdfPalette.deep,
        muted = PdfPalette.muted,
        line = PdfPalette.line;
    const mint = PdfColor.fromInt(0xFFE3F3E9);
    const okBg = PdfColor.fromInt(0xFFE3F3E9),
        okFg = PdfColor.fromInt(0xFF1B6B3A);
    const badBg = PdfColor.fromInt(0xFFFDE7E7),
        badFg = PdfColor.fromInt(0xFFB3261E);
    const inFg = PdfColor.fromInt(0xFF1B6B3A),
        outFg = PdfColor.fromInt(0xFFB3261E);

    String q(num v) => storeQty(v);
    String dt(DateTime d) =>
        '${d.day}/${d.month}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

    pw.Widget title(String t, [String note = '']) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            t,
            style: pw.TextStyle(
              fontSize: 12.5,
              fontWeight: pw.FontWeight.bold,
              color: deep,
            ),
          ),
          if (note.isNotEmpty)
            pw.Text(note, style: const pw.TextStyle(fontSize: 8, color: muted)),
        ],
      ),
    );

    pw.Widget cell(
      String s, {
      PdfColor? color,
      bool bold = false,
      PdfColor? bg,
    }) => pw.Container(
      color: bg,
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: pw.Text(
        s,
        style: pw.TextStyle(
          fontSize: 8.5,
          color: color,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
    pw.Widget head(String s) => pw.Container(
      color: mint,
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: pw.Text(
        s,
        style: pw.TextStyle(
          fontSize: 8.5,
          fontWeight: pw.FontWeight.bold,
          color: deep,
        ),
      ),
    );

    final bad = [
      for (final i in l.items)
        if (!i.ok) i,
    ];
    final inRows = [
      for (final r in l.rows)
        if (r.isIn) r,
    ];
    final outRows = [
      for (final r in l.rows)
        if (r.isOut) r,
    ];
    final lotOut = [
      for (final r in l.rows)
        if (r.kind == 'lot_out') r,
    ];

    // ── بەراوردی کاڵاکان ──
    final summary = pw.Table(
      border: pw.TableBorder.all(color: line, width: .5),
      columnWidths: const {0: pw.FlexColumnWidth(2.2)},
      children: [
        pw.TableRow(
          children: [
            head('کاڵا'),
            head('سەرەتا'),
            head('هاتن'),
            head('گەڕاوە'),
            head('دراو'),
            head('بە چاودێر'),
            head('کۆتایی'),
            head('ئێستا لە مەخزەن'),
            head('ئەنجام'),
          ],
        ),
        for (final i in l.items)
          pw.TableRow(
            children: [
              cell('${i.name} (${i.unit})', bold: true),
              cell(q(i.opening)),
              cell(
                q(i.received + (i.adjusted > 0 ? i.adjusted : 0)),
                color: inFg,
              ),
              cell(q(i.returned), color: inFg),
              cell(
                q(i.given + (i.adjusted < 0 ? -i.adjusted : 0)),
                color: outFg,
              ),
              cell(q(i.toLots), color: outFg),
              cell(q(i.closing), bold: true),
              cell(
                q(i.onHand) + (i.held > 0 ? ' (+${q(i.held)} لای چاودێر)' : ''),
              ),
              cell(
                i.ok
                    ? 'ڕێکە'
                    : 'جیاوازی ${q(i.stockOk ? i.expected - i.closing : i.ledgerNow - i.onHand)}',
                color: i.ok ? okFg : badFg,
                bold: true,
                bg: i.ok ? okBg : badBg,
              ),
            ],
          ),
      ],
    );

    pw.Widget movesTable(List<LedgerRow> rows, {bool showSign = true}) =>
        pw.Table(
          border: pw.TableBorder.all(color: line, width: .5),
          // خشتەی pdf هەمیشە چەپ بۆ ڕاست ڕیز دەکات؛ بۆیە ستوونەکان پێچەوانە دەکرێنەوە
          // تا «کات» لە لای ڕاست بێت
          columnWidths: const {
            6: pw.FlexColumnWidth(1.5),
            5: pw.FlexColumnWidth(1.3),
            4: pw.FlexColumnWidth(1.4),
            3: pw.FlexColumnWidth(.9),
            2: pw.FlexColumnWidth(2),
            1: pw.FlexColumnWidth(1.3),
            0: pw.FlexColumnWidth(1.8),
          },
          children: [
            pw.TableRow(
              repeat: true,
              children: [
                head('کات'),
                head('جۆر'),
                head('کاڵا'),
                head('بڕ'),
                head('لە / بۆ'),
                head('تۆمارکەر'),
                head('تێبینی'),
              ].reversed.toList(),
            ),
            for (final r in rows)
              pw.TableRow(
                children: [
                  cell(dt(r.at)),
                  cell(r.label),
                  cell(r.item),
                  cell(
                    showSign
                        ? '${r.isIn ? '+' : '−'}${q(r.qty)} ${r.unit}'
                        : '${q(r.qty)} ${r.unit}',
                    color: !showSign ? null : (r.isIn ? inFg : outFg),
                    bold: true,
                  ),
                  cell(r.who),
                  cell(r.by),
                  cell(
                    [
                      if (r.note.isNotEmpty) r.note,
                      if (r.cost != null && r.cost! > 0) '${q(r.cost!)} د.',
                    ].join(' • '),
                  ),
                ].reversed.toList(),
              ),
          ],
        );

    final fuelRows = [for (final f in l.fuel) if (f.quota != null || f.given > 0) f];
    final fuelNeed = fuelRows.fold<num>(0, (a, f) => a + (f.need ?? 0));
    final fuelGiven = fuelRows.fold<num>(0, (a, f) => a + f.given);
    final fuelTable = pw.Table(
      border: pw.TableBorder.all(color: line, width: .5),
      // خشتەی pdf چەپ بۆ ڕاستە؛ ستوونەکان پێچەوانە دەکرێنەوە تا «ئۆتۆمبێل» لە لای ڕاست بێت
      columnWidths: const {
        6: pw.FlexColumnWidth(1.1),
        5: pw.FlexColumnWidth(2.2),
        4: pw.FlexColumnWidth(1.2),
        3: pw.FlexColumnWidth(1.2),
        2: pw.FlexColumnWidth(.8),
        1: pw.FlexColumnWidth(1.3),
        0: pw.FlexColumnWidth(1.6),
      },
      children: [
        pw.TableRow(
          repeat: true,
          children: [
            head('ئۆتۆمبێل'),
            head('شۆفێر'),
            head('پێویست'),
            head('دراو'),
            head('جار'),
            head('ماوە'),
            head('ئەنجام'),
          ].reversed.toList(),
        ),
        for (final f in fuelRows)
          pw.TableRow(
            children: [
              cell(f.name, bold: true),
              cell(f.driver ?? '—'),
              cell(f.need == null ? 'دیاری نەکراوە' : q(f.need!), color: f.need == null ? muted : null),
              cell(q(f.given), bold: true),
              cell('${f.times}'),
              cell(f.left == null ? '—' : q(f.left! < 0 ? 0 : f.left!)),
              f.left == null
                  ? cell('—', color: muted)
                  : f.left! < 0
                      ? cell('${q(-f.left!)} زیاتر', color: badFg, bold: true, bg: badBg)
                      : cell('لە سنووردایە', color: okFg, bold: true, bg: okBg),
            ].reversed.toList(),
          ),
      ],
    );

    num sumIn = 0, sumOut = 0;
    for (final i in l.items) {
      sumIn += i.inAll;
      sumOut += i.outAll;
    }

    pw.Widget kpi(
      String label,
      String value, {
      PdfColor color = deep,
      PdfColor? bg,
    }) => pw.Container(
      width: 122,
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        color: bg,
        border: pw.Border.all(color: line),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            label,
            style: const pw.TextStyle(fontSize: 8.5, color: muted),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(24, 22, 24, 26),
        textDirection: pw.TextDirection.rtl,
        header: (_) => pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 8),
          margin: const pw.EdgeInsets.only(bottom: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: deep, width: 1.4)),
          ),
          child: pw.Row(
            children: [
              if (logo != null) pw.Image(logo, width: 36, height: 36),
              pw.SizedBox(width: 10),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'دەفتەری مەخزەن: هاتن و دان — ${l.period}',
                      style: pw.TextStyle(
                        fontSize: 15,
                        fontWeight: pw.FontWeight.bold,
                        color: deep,
                      ),
                    ),
                    pw.Text(
                      'پرۆژەی کۆکردنەوەی خۆڵ و خاشاکی کەلار',
                      style: const pw.TextStyle(fontSize: 9, color: muted),
                    ),
                  ],
                ),
              ),
              pw.Text(
                '${now.day}/${now.month}/${now.year}',
                style: const pw.TextStyle(fontSize: 9, color: muted),
              ),
            ],
          ),
        ),
        footer: (ctx) => pw.Align(
          alignment: pw.Alignment.center,
          child: pw.Text(
            'پەڕەی ${ctx.pageNumber} لە ${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: muted),
          ),
        ),
        build: (_) => [
          pw.Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              kpi('کاڵاکان', '${l.items.length}'),
              kpi('جووڵەکانی هاتن', '${inRows.length}', color: inFg),
              kpi('جووڵەکانی دان', '${outRows.length}', color: outFg),
              kpi(
                'بەراورد',
                l.allOk ? 'هەمووی ڕێکە' : '${bad.length} کاڵا جیاوازە',
                color: l.allOk ? okFg : badFg,
                bg: l.allOk ? okBg : badBg,
              ),
            ],
          ),
          title(
            'بەراوردی هاتن و دان بۆ هەر کاڵایەک',
            'سەرەتا + هاتن + گەڕاوە − دراو − درا بە چاودێر = کۆتایی. '
                'لە کۆتاییدا دەفتەرەکە لەگەڵ ئەوەی ئێستا لە مەخزەندایە بەراورد دەکرێت؛ دەبێت وەکو یەک بن.',
          ),
          if (l.items.isEmpty)
            pw.Text(
              'لەم ماوەیەدا هیچ جووڵەیەک نییە.',
              style: const pw.TextStyle(color: muted),
            )
          else
            summary,
          if (bad.isNotEmpty) ...[
            title('جیاوازییەکان'),
            for (final i in bad)
              pw.Bullet(
                text:
                    '${i.name}: '
                    '${!i.periodOk ? 'سەرەتا + هاتوو − دراو = ${q(i.expected)} بەڵام کۆتایی ${q(i.closing)}. ' : ''}'
                    '${!i.stockOk ? 'دەفتەر دەڵێت ${q(i.ledgerNow)} بەڵام لە مەخزەن ${q(i.onHand)} هەیە.' : ''}',
                style: const pw.TextStyle(fontSize: 9, color: badFg),
              ),
          ],
          if (sumIn > 0 || sumOut > 0)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 6),
              child: pw.Text(
                'کۆی گشتی ئەم ماوەیە (هەموو یەکەکان پێکەوە): هاتوو ${q(sumIn)} • دراو ${q(sumOut)}',
                style: const pw.TextStyle(fontSize: 8.5, color: muted),
              ),
            ),
          if (fuelRows.isNotEmpty) ...[
            title(
              'گازی ئۆتۆمبێلەکان (${fuelRows.length})',
              'پێویست = گازی پێویستی مانگانەی ئۆتۆمبێلەکە × ژمارەی مانگەکانی ئەم ماوەیە. '
                  'کۆی پێویست ${q(fuelNeed)} لیتر • کۆی دراو ${q(fuelGiven)} لیتر',
            ),
            fuelTable,
          ],
          title(
            'مێژووی هاتن (${inRows.length})',
            'هەموو ئەوەی هاتە ناو مەخزەن: کڕین، گەڕانەوە لە کرێکار و چاودێر',
          ),
          if (inRows.isEmpty)
            pw.Text('—', style: const pw.TextStyle(color: muted))
          else
            movesTable(inRows),
          title(
            'مێژووی دان (${outRows.length})',
            'هەموو ئەوەی لە مەخزەن دەرچوو: بە کرێکار، ئۆتۆمبێل، وەرشە، یان چاودێر',
          ),
          if (outRows.isEmpty)
            pw.Text('—', style: const pw.TextStyle(color: muted))
          else
            movesTable(outRows),
          if (lotOut.isNotEmpty) ...[
            title(
              'چاودێران دابەشیان کرد بەسەر کرێکاران (${lotOut.length})',
              'ئەمانە پێشتر وەک «دان بە چاودێر» لە مەخزەن کەم کراونەتەوە، بۆیە لە بەراوردەکەدا دووبارە ناژمێردرێن.',
            ),
            movesTable(lotOut, showSign: false),
          ],
        ],
      ),
    );
    return doc.save();
  }

  static Future<String?> share(StoreLedger l) async {
    final bytes = await build(l);
    final name = l.from == null ? 'هەموو' : '${l.from!.year}-${l.from!.month}';
    return exportFile(
      bytes,
      'دەفتەری_مەخزەن_$name.pdf',
      mime: 'application/pdf',
      subject: 'دەفتەری مەخزەن',
    );
  }
}
