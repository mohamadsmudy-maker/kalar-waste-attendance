// lib/services/documents_pdf.dart
//
// 🪪 بەڵگەنامەکانی کرێکارێک و خێزانەکەی بۆ چاپ: A4 ی درێژ (portrait).
// سەرەوە: لۆگۆ، وێنە و ناوی کرێکار. پاشان بۆ هەر کەسێک (خۆی، هاوسەر، منداڵەکان…):
// کارتی دوو ڕوو بە قەبارەی ڕاستەقینە (85.6×54 ملم) — پێشەوە و لە بەرامبەریدا پشتەوە — و لە ژێریدا کارتەکانی تر.
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'admin_tools.dart';
import 'attendance_service.dart';

const _green = PdfColor.fromInt(0xFF14563C);
const _mint = PdfColor.fromInt(0xFFE3F3E9);
const _muted = PdfColor.fromInt(0xFF5E7368);
const _line = PdfColor.fromInt(0xFFCBD8D0);

/// بەڵگەنامەیەک بۆ PDF: دوو ڕوو (front/back) یان یەک وێنە (front)
class PrintDoc {
  const PrintDoc(this.title, {this.front, this.back, this.card = true});

  final String title;
  final Uint8List? front;
  final Uint8List? back;

  /// قەبارەی کارت (85.6×54)؛ false = لاپەڕە (گرێبەست، بڕوانامە…) بە پانی تەواو
  final bool card;
}

/// هەموو بەڵگەنامەکانی کەسێک (خۆی یان ئەندامێکی خێزان)
class PrintPerson {
  const PrintPerson({required this.name, this.subtitle = '', this.photo, required this.owners});

  final String name;
  final String subtitle;
  final Uint8List? photo;
  final List<PrintOwner> owners;
}

class PrintOwner {
  const PrintOwner(this.label, this.docs);

  final String label;
  final List<PrintDoc> docs;
}

class DocumentsPdf {
  DocumentsPdf._();

  /// ناوی بەڵگەنامەکانی قەبارەی کارت (ئەوانی تر وەک لاپەڕە دادەنرێن)
  static const cardTitles = {
    'کارتی نیشتمانی',
    'کارتی زانیاری',
    'مۆڵەتی شۆفێری',
    'کارتی دەنگدان',
    'پسوولەی خۆراک',
    'کارتی نیشتەجێبوون',
    'ساڵانەی ئۆتۆمبێل',
  };

  /// قەبارەی وێنەکە (پان ÷ بەرز)؛ null = نەناسرایەوە
  static double? _ratio(Uint8List? b) {
    if (b == null) return null;
    try {
      final m = pw.MemoryImage(b);
      final w = m.width, h = m.height;
      if (w == null || h == null || w == 0 || h == 0) return null;
      return w / h;
    } catch (_) {
      return null;
    }
  }

  /// کارتە؟ بە ناو، یان بە شێوەی وێنەکە (کارتی ستاندارد ≈ 1.59؛ لاپەڕەی A4 ≈ 0.71 یان 1.41)
  static bool _isCard(String name, Uint8List? b) {
    if (cardTitles.contains(name)) return true;
    final r = _ratio(b);
    return r != null && r >= 1.45 && r <= 1.8;
  }

  /// بەڵگەنامەی بچووک: هەر شتێک کە پەڕەیەکی درێژ نییە (کارت، وێنەی پان یان چوارگۆشە)
  /// لە تەنیشت کارتەکان دادەنرێت، تا زۆرترین شت لە یەک پەڕەدا جێی ببێتەوە.
  static bool isSmall(PrintDoc d) => d.card || d.back != null || (_ratio(d.front) ?? 0) >= .9;

  static const _front = ' - پێشەوە', _back = ' - پشتەوە';

  /// بەڵگەنامەکان (لەگەڵ وێنەکانیان) ← خاوەنەکان بە ڕیز: خۆی، هاوسەر، منداڵ، باوک، دایک، تر
  static List<PrintOwner> group(List<WorkerDocument> docs, Map<String, Uint8List> bytes) {
    final order = WorkerDocument.relations.keys.toList();
    final owners = <String, (WorkerDocument, Map<String, List<Uint8List?>>, List<PrintDoc>)>{};
    for (final d in docs) {
      final b = bytes[d.path];
      if (b == null) continue;
      final o = owners.putIfAbsent(d.ownerKey, () => (d, {}, []));
      var name = d.title;
      int? side;
      if (name.endsWith(_front)) {
        name = name.substring(0, name.length - _front.length);
        side = 0;
      } else if (name.endsWith(_back)) {
        name = name.substring(0, name.length - _back.length);
        side = 1;
      }
      if (side == null) {
        o.$3.add(PrintDoc(name, front: b, card: _isCard(name, b)));
      } else {
        final p = o.$2.putIfAbsent(name, () => [null, null]);
        if (p[side] == null) {
          p[side] = b;
        } else {
          o.$3.add(PrintDoc(name, front: b, card: _isCard(name, b)));
        }
      }
    }
    final keys = owners.keys.toList()
      ..sort((a, b) {
        final ra = owners[a]!.$1.relation, rb = owners[b]!.$1.relation;
        final c = order.indexOf(ra).compareTo(order.indexOf(rb));
        return c != 0 ? c : a.compareTo(b);
      });
    return [
      for (final k in keys)
        PrintOwner(owners[k]!.$1.ownerLabel, [
          // پێشەوە/پشتەوە: کارتە، مەگەر لاپەڕەیەک بێت (بڕوانامە…) کە تەنها یەک ڕووی هەیە
          for (final e in owners[k]!.$2.entries)
            if (_isCard(e.key, e.value[0]) || e.value[1] != null) PrintDoc(e.key, front: e.value[0], back: e.value[1]),
          // کارتە تاکەکان پێش لاپەڕەکان
          ...owners[k]!.$3.where((d) => d.card),
          ...owners[k]!.$3.where((d) => !d.card),
          for (final e in owners[k]!.$2.entries)
            if (!_isCard(e.key, e.value[0]) && e.value[1] == null) PrintDoc(e.key, front: e.value[0], card: false),
        ]),
    ];
  }

  static Future<Uint8List> build({
    required String name,
    String subtitle = '',
    Uint8List? photo,
    required List<PrintOwner> owners,
  }) =>
      buildMany([PrintPerson(name: name, subtitle: subtitle, photo: photo, owners: owners)], title: 'بەڵگەنامەکانی $name');

  /// چەند کەسێک لە یەک PDF: هەر کەسێک لە پەڕەیەکی نوێوە دەست پێدەکات
  static Future<Uint8List> buildMany(List<PrintPerson> people, {String title = 'بەڵگەنامەکان'}) async {
    final theme = await kurdishPdfTheme();
    final logo = await pdfLogo();
    final doc = pw.Document(theme: theme, title: title);
    final now = DateTime.now();
    final date = '${now.day}/${now.month}/${now.year}';

    const cardW = 85.6 * PdfPageFormat.mm, cardH = 54 * PdfPageFormat.mm;

    pw.Widget image(Uint8List? b, double w, double h) => pw.Container(
      width: w,
      height: h,
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _line, width: .6),
        borderRadius: pw.BorderRadius.circular(3 * PdfPageFormat.mm),
      ),
      child: b == null
          ? pw.Center(
              child: pw.Text('وێنەی نییە', style: const pw.TextStyle(fontSize: 9, color: _muted)),
            )
          : pw.ClipRRect(
              horizontalRadius: 3 * PdfPageFormat.mm,
              verticalRadius: 3 * PdfPageFormat.mm,
              child: pw.Image(pw.MemoryImage(b), fit: pw.BoxFit.contain),
            ),
    );

    pw.Widget caption(String t) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 1.5, bottom: 5),
      child: pw.Text(t, style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
    );

    pw.Widget cardCell(String label, Uint8List? b, {double h = cardH}) =>
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [image(b, cardW, h), caption(label)]);

    // بەرزی بەڵگەنامەی بچووکی ناکارت بەپێی شێوەکەی، بە پانی کارتێک
    double smallH(PrintDoc d) =>
        d.card ? cardH : ((85.6 / (_ratio(d.front) ?? 1.586)).clamp(40, 95)) * PdfPageFormat.mm;

    // کارتەکان و بەڵگەنامە بچووکەکان دوو دوو لە هەر ڕیزێکدا. کارتی دوو ڕوو: پێشەوە و لە
    // بەرامبەریدا پشتەوە. تاکەکان پێکەوە جووت دەکرێن، تا لە ناوەڕاستدا نیوە ڕیزی بەتاڵ نەمێنێت.
    List<pw.Widget> ownerBody(PrintOwner o) {
      final gap = pw.SizedBox(width: 6 * PdfPageFormat.mm);
      final rows = <pw.Widget>[];
      final singles = <PrintDoc>[];
      for (final d in o.docs.where(isSmall)) {
        if (d.back != null) {
          rows.add(
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [cardCell('${d.title} — پێشەوە', d.front), gap, cardCell('${d.title} — پشتەوە', d.back)],
            ),
          );
        } else {
          singles.add(d);
        }
      }
      for (var i = 0; i < singles.length; i += 2) {
        final x = singles[i];
        final y = i + 1 < singles.length ? singles[i + 1] : null;
        rows.add(
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              cardCell(x.title, x.front, h: smallH(x)),
              if (y != null) ...[gap, cardCell(y.title, y.front, h: smallH(y))],
            ],
          ),
        );
      }
      return rows;
    }

    // لاپەڕەکان (گرێبەست، بڕوانامە…) لە کۆتایی، تا کارتەکان پێکەوە بمێننەوە
    List<pw.Widget> pages(PrintOwner o) => [
      for (final d in o.docs.where((d) => !isSmall(d)))
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            image(
              d.front,
              177.2 * PdfPageFormat.mm,
              // بەرزی بەپێی شێوەی وێنەکە (بێ بۆشایی زیادە)، زۆرترین نزیکەی پەڕەیەک
              ((177.2 / (_ratio(d.front) ?? 1.48)).clamp(60, 230)) * PdfPageFormat.mm,
            ),
            caption(d.title),
          ],
        ),
    ];

    pw.Widget ownerTitle(String t) => pw.Container(
      margin: const pw.EdgeInsets.only(top: 2, bottom: 4),
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: pw.BoxDecoration(color: _mint, borderRadius: pw.BorderRadius.circular(5)),
      child: pw.Row(
        children: [
          pw.Container(width: 3, height: 12, color: _green),
          pw.SizedBox(width: 6),
          pw.Text(
            t,
            style: pw.TextStyle(fontSize: 11.5, fontWeight: pw.FontWeight.bold, color: _green),
          ),
        ],
      ),
    );

    // ناونیشان لەگەڵ یەکەم ڕیز: هەرگیز بە تەنها لە خوارەوەی پەڕەیەک نامێنێتەوە
    List<pw.Widget> section(String title, List<pw.Widget> body) => body.isEmpty
        ? const []
        : [
            pw.Inseparable(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [ownerTitle(title), body.first]),
            ),
            ...body.skip(1),
          ];

    for (final person in people) {
    final name = person.name, subtitle = person.subtitle, owners = person.owners;
    final face = person.photo == null ? null : pw.MemoryImage(person.photo!);
    final header = pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 8),
      margin: const pw.EdgeInsets.only(bottom: 8),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: _green, width: 1.4)),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          if (logo != null) pw.Image(logo, width: 46, height: 46),
          if (logo != null) pw.SizedBox(width: 10),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('ژینگەپارێزی کەلار', style: const pw.TextStyle(fontSize: 9, color: _muted)),
                pw.Text(name, style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold)),
                if (subtitle.isNotEmpty) pw.Text(subtitle, style: const pw.TextStyle(fontSize: 10, color: _muted)),
                pw.Text('بەڵگەنامەکان • $date', style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
              ],
            ),
          ),
          if (face != null)
            pw.Container(
              width: 62,
              height: 62,
              decoration: pw.BoxDecoration(
                borderRadius: pw.BorderRadius.circular(8),
                border: pw.Border.all(color: _green, width: 1.2),
              ),
              child: pw.ClipRRect(horizontalRadius: 7, verticalRadius: 7, child: pw.Image(face, fit: pw.BoxFit.cover)),
            ),
        ],
      ),
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 16 * PdfPageFormat.mm, vertical: 12 * PdfPageFormat.mm),
        textDirection: pw.TextDirection.rtl,
        header: (c) => c.pageNumber == 1
            ? header
            : pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 8),
                child: pw.Text('$name — بەڵگەنامەکان', style: const pw.TextStyle(fontSize: 9, color: _muted)),
              ),
        footer: (c) => pw.Align(
          alignment: pw.Alignment.centerLeft,
          child: pw.Text('${c.pageNumber} / ${c.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: _muted)),
        ),
        build: (_) => [
          if (owners.isEmpty) pw.Text('هیچ بەڵگەنامەیەک نییە', style: const pw.TextStyle(color: _muted)),
          for (final o in owners) ...section(o.label, ownerBody(o)),
          for (final o in owners) ...section('${o.label} — بەڵگەنامەکانی تر', pages(o)),
        ],
      ),
    );
    }
    return doc.save();
  }
}
