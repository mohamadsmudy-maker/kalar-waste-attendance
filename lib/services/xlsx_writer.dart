// lib/services/xlsx_writer.dart
//
// 📗 نووسەرێکی بچووکی فایلی Excel (.xlsx) — بێ پاکێجی دەرەکی (تەنها zip).
// چەند پەڕە، ڕاست-بۆ-چەپ، پانی ستوون، یەکخستنی خانە و چەند شێوازێکی ئامادە.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// شێوازە ئامادەکان
enum XStyle {
  /// خانەی ئاسایی بە چوارچێوە
  cell,

  /// سەردێڕی خشتە: تۆخ، پاشبنەمای سەوز، نووسینی سپی
  header,

  /// ناونیشانی گەورە (بێ چوارچێوە)
  title,

  /// ناونیشانی بچووک (بێ چوارچێوە)
  subtitle,

  /// ژمارەی پارە: 400,000
  money,

  /// کۆی گشتی: تۆخ + چوارچێوە
  totalLabel,
  totalMoney,

  /// تێبینی: نووسین دەشکێتەوە
  wrap,

  /// سەردێڕی شین (لیستی ئامادەبوون) و سەردێڕی هەینی (پرتەقاڵی)
  blueHeader,
  fridayHeader,

  /// خانەی بەتاڵی ڕۆژی هەینی
  friday,

  /// نیشانەکانی ئامادەبوون: سەوز / سوور / شین — و هەمانیان لە ڕۆژی هەینیدا
  present,
  absent,
  leave,
  presentFri,
  absentFri,
  leaveFri,

  /// ناو: ڕاست، بە چوارچێوە، تۆخ نییە
  name,

  /// نووسینی ئاسایی، ناوەڕاست، بێ چوارچێوە
  plain,

  /// لە تیمێکی تر کاری کردووە (شین)، و هەمان لە ڕۆژی هەینیدا
  moved,
  movedFri,

  /// لیستی مووچە، وەک لیستی کۆمپانیا: نووسینی تۆخ، هێڵی ڕەش، و هەمیشە لە ڕاستەوە بۆ چەپ (دەقێک کە بە ژمارە
  /// دەست پێدەکات، وەک «21 ڕۆژ»، ئەگەر نا پێچەوانە دەبێتەوە). ناونیشان و سەردێڕی سەوزی کاڵ
  payBand,
  payHeader,

  /// خانەی ئاسایی کە دەقی درێژ دەشکێنێتەوە، و هەمان بە خۆڵەمێشی، شین و پرتەقاڵی
  pay,
  payGrey,
  payBlue,
  payOrange,
  payMoney,

  /// ✓ی سەوز
  payDone,

  /// کۆی گشتی بە سوور
  payTotal,
  payTotalMoney,
}

/// فۆرمولا («SUM(M6:M20)») لەگەڵ ئەنجامەکەی، بۆ ئەو بەرنامانەی کە فۆرمولا ناژمێرن. null = خانەی بەتاڵ
class XFormula {
  const XFormula(this.text, this.result);

  final String text;
  final num? result;
}

class XCell {
  const XCell(this.value, [this.style = XStyle.cell]);

  /// String، num، [XFormula] یان null
  final Object? value;
  final XStyle style;
}

class XSheet {
  XSheet(this.name, {this.rtl = true});

  final String name;
  final bool rtl;
  final List<List<XCell?>> rows = [];
  final Map<int, double> widths = {};
  final Map<int, double> heights = {};
  final List<String> merges = [];

  /// ئەم ڕیزانە (لە ١ەوە) لە سەرەوەی هەموو لاپەڕەیەکی چاپدا دووبارە دەبنەوە
  (int, int)? repeat;

  /// لە چاپدا لە ناوەڕاستی لاپەڕە
  bool centered = false;

  /// ڕیزێک زیاد دەکات و ژمارەی ڕیزەکە (لە ١ەوە) دەگەڕێنێتەوە
  int add(List<XCell?> row, {double? height}) {
    rows.add(row);
    if (height != null) heights[rows.length] = height;
    return rows.length;
  }

  /// یەکخستنی خانەکان لە ستوونی [c1] تا [c2] (لە ٠ەوە) لە ڕیزی [row] (لە ١ەوە)
  void merge(int row, int c1, int c2) => merges.add('${col(c1)}$row:${col(c2)}$row');
}

/// ناوی ستوون: 0 → A ، 27 → AB
String col(int i) {
  var s = '';
  var n = i + 1;
  while (n > 0) {
    final r = (n - 1) % 26;
    s = String.fromCharCode(65 + r) + s;
    n = (n - 1) ~/ 26;
  }
  return s;
}

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    // پیتە کۆنترۆڵییەکان لە XML دا ڕێگەپێنەدراون
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

/// ناوی پەڕە لە فۆرمولادا: «'شۆفێر ئێواران'»
String sheetRef(String name) => "'${_sheetName(name).replaceAll("'", "''")}'";

/// ناوی پەڕە: زۆرترین ٣١ پیت، بێ []:*?/\
String _sheetName(String s) {
  final c = s.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ').trim();
  return c.length > 31 ? c.substring(0, 31) : (c.isEmpty ? 'Sheet' : c);
}

Uint8List buildXlsx(List<XSheet> sheets) {
  final a = Archive();
  void put(String name, String content) => a.addFile(ArchiveFile.string(name, content));

  put('[Content_Types].xml', '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
<Default Extension="xml" ContentType="application/xml"/>
<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
${[for (var i = 1; i <= sheets.length; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join('\n')}
</Types>''');

  put('_rels/.rels', '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>''');

  final used = <String>{};
  final names = [
    for (final s in sheets)
      () {
        var n = _sheetName(s.name);
        var k = 2;
        while (used.contains(n)) {
          n = '${_sheetName(s.name).substring(0, _sheetName(s.name).length.clamp(0, 28))} ${k++}';
        }
        used.add(n);
        return n;
      }(),
  ];

  final titles = [
    for (final (i, s) in sheets.indexed)
      if (s.repeat case (final a, final b))
        '<definedName name="_xlnm.Print_Titles" localSheetId="$i">${_esc('${sheetRef(names[i])}!\$$a:\$$b')}</definedName>',
  ];
  final repeats = titles.isEmpty ? '' : '\n<definedNames>${titles.join()}</definedNames>';

  put('xl/workbook.xml', '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
<sheets>
${[for (var i = 0; i < sheets.length; i++) '<sheet name="${_esc(names[i])}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join('\n')}
</sheets>$repeats
</workbook>''');

  put('xl/_rels/workbook.xml.rels', '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
${[for (var i = 1; i <= sheets.length; i++) '<Relationship Id="rId$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet$i.xml"/>'].join('\n')}
<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
</Relationships>''');

  // ڕیزبەندی xf ەکان هەمان ڕیزبەندی XStyle ە (+١ چونکە 0 ی بنەڕەتییە)
  put('xl/styles.xml', '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
<numFmts count="1"><numFmt numFmtId="164" formatCode="#,##0"/></numFmts>
<fonts count="11">
<font><sz val="11"/><name val="Calibri"/></font>
<font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font>
<font><b/><sz val="15"/><name val="Calibri"/></font>
<font><b/><sz val="12"/><name val="Calibri"/></font>
<font><b/><sz val="11"/><name val="Calibri"/></font>
<font><b/><sz val="12"/><color rgb="FF0F9D7A"/><name val="Calibri"/></font>
<font><b/><sz val="12"/><color rgb="FFD32F2F"/><name val="Calibri"/></font>
<font><b/><sz val="12"/><color rgb="FF1565C0"/><name val="Calibri"/></font>
<font><b/><sz val="12"/><name val="Calibri"/></font>
<font><b/><sz val="13"/><color rgb="FFE8710A"/><name val="Calibri"/></font>
<font><b/><sz val="13"/><color rgb="FFFF0000"/><name val="Calibri"/></font>
</fonts>
<fills count="10">
<fill><patternFill patternType="none"/></fill>
<fill><patternFill patternType="gray125"/></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FF0F9D7A"/><bgColor indexed="64"/></patternFill></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FFE8F5E9"/><bgColor indexed="64"/></patternFill></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FFBDD7EE"/><bgColor indexed="64"/></patternFill></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FFF4B183"/><bgColor indexed="64"/></patternFill></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FFFCE4D6"/><bgColor indexed="64"/></patternFill></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FFA9D08E"/><bgColor indexed="64"/></patternFill></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FFF2F2F2"/><bgColor indexed="64"/></patternFill></fill>
<fill><patternFill patternType="solid"><fgColor rgb="FFDDEBF7"/><bgColor indexed="64"/></patternFill></fill>
</fills>
<borders count="3">
<border><left/><right/><top/><bottom/><diagonal/></border>
<border><left style="thin"><color rgb="FF999999"/></left><right style="thin"><color rgb="FF999999"/></right><top style="thin"><color rgb="FF999999"/></top><bottom style="thin"><color rgb="FF999999"/></bottom><diagonal/></border>
<border><left style="thin"><color rgb="FF000000"/></left><right style="thin"><color rgb="FF000000"/></right><top style="thin"><color rgb="FF000000"/></top><bottom style="thin"><color rgb="FF000000"/></bottom><diagonal/></border>
</borders>
<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
<cellXfs count="32">
<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
<xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf>
<xf numFmtId="0" fontId="2" fillId="0" borderId="0" xfId="0" applyFont="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf>
<xf numFmtId="0" fontId="3" fillId="0" borderId="0" xfId="0" applyFont="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
<xf numFmtId="164" fontId="0" fillId="0" borderId="1" xfId="0" applyNumberFormat="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
<xf numFmtId="0" fontId="4" fillId="3" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
<xf numFmtId="164" fontId="4" fillId="3" borderId="1" xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center" wrapText="1"/></xf>
<xf numFmtId="0" fontId="8" fillId="4" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" wrapText="1"/></xf>
<xf numFmtId="0" fontId="8" fillId="5" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
<xf numFmtId="0" fontId="0" fillId="6" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
<xf numFmtId="0" fontId="5" fillId="0" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
<xf numFmtId="0" fontId="6" fillId="0" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
<xf numFmtId="0" fontId="9" fillId="0" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
<xf numFmtId="0" fontId="5" fillId="6" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
<xf numFmtId="0" fontId="6" fillId="6" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
<xf numFmtId="0" fontId="9" fillId="6" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
<xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment horizontal="right" vertical="center" wrapText="1"/></xf>
<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
<xf numFmtId="0" fontId="7" fillId="0" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
<xf numFmtId="0" fontId="7" fillId="6" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center"/></xf>
<xf numFmtId="0" fontId="2" fillId="7" borderId="2" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" readingOrder="2"/></xf>
<xf numFmtId="0" fontId="4" fillId="7" borderId="2" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" readingOrder="2" wrapText="1"/></xf>
<xf numFmtId="0" fontId="4" fillId="0" borderId="2" xfId="0" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" readingOrder="2" wrapText="1"/></xf>
<xf numFmtId="0" fontId="4" fillId="8" borderId="2" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" readingOrder="2" wrapText="1"/></xf>
<xf numFmtId="0" fontId="4" fillId="9" borderId="2" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" readingOrder="2" wrapText="1"/></xf>
<xf numFmtId="0" fontId="4" fillId="6" borderId="2" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" readingOrder="2" wrapText="1"/></xf>
<xf numFmtId="164" fontId="4" fillId="0" borderId="2" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" readingOrder="2"/></xf>
<xf numFmtId="0" fontId="5" fillId="0" borderId="2" xfId="0" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" readingOrder="2"/></xf>
<xf numFmtId="0" fontId="10" fillId="0" borderId="2" xfId="0" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" readingOrder="2"/></xf>
<xf numFmtId="164" fontId="10" fillId="0" borderId="2" xfId="0" applyNumberFormat="1" applyFont="1" applyBorder="1" applyAlignment="1"><alignment horizontal="center" vertical="center" readingOrder="2"/></xf>
</cellXfs>
<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>
</styleSheet>''');

  for (var i = 0; i < sheets.length; i++) {
    final s = sheets[i];
    final b = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n')
      ..write('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
          'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">')
      // چاپ: هەموو ستوونەکان لە پانی یەک پەڕەدا
      ..write('<sheetPr><pageSetUpPr fitToPage="1"/></sheetPr>')
      // dimension + topLeftCell: Excel ڕاستەوخۆ لە خانەی A1 دەیکاتەوە (بێ ئەوەی بچێتە ستوونە دوورەکان)
      ..write('<dimension ref="A1:${col(math.max(0, s.rows.fold<int>(1, (m, r) => math.max(m, r.length)) - 1))}${math.max(1, s.rows.length)}"/>')
      ..write('<sheetViews><sheetView workbookViewId="0"${s.rtl ? ' rightToLeft="1"' : ''}${i == 0 ? ' tabSelected="1"' : ''} topLeftCell="A1">'
          '<selection activeCell="A1" sqref="A1"/></sheetView></sheetViews>')
      ..write('<sheetFormatPr defaultRowHeight="18"/>');
    if (s.widths.isNotEmpty) {
      b.write('<cols>');
      for (final e in (s.widths.entries.toList()..sort((x, y) => x.key.compareTo(y.key)))) {
        b.write('<col min="${e.key + 1}" max="${e.key + 1}" width="${e.value}" customWidth="1"/>');
      }
      b.write('</cols>');
    }
    b.write('<sheetData>');
    for (var r = 0; r < s.rows.length; r++) {
      final h = s.heights[r + 1];
      b.write('<row r="${r + 1}"${h == null ? '' : ' ht="$h" customHeight="1"'}>');
      final row = s.rows[r];
      for (var c = 0; c < row.length; c++) {
        final cell = row[c];
        if (cell == null) continue;
        final ref = '${col(c)}${r + 1}';
        final st = cell.style.index + 1;
        final v = cell.value;
        num plain(num v) => v is double && v == v.roundToDouble() ? v.toInt() : v;
        if (v == null || (v is String && v.isEmpty)) {
          b.write('<c r="$ref" s="$st"/>');
        } else if (v is num) {
          b.write('<c r="$ref" s="$st"><v>${plain(v)}</v></c>');
        } else if (v is XFormula) {
          final r = v.result;
          b.write('<c r="$ref" s="$st"${r == null ? ' t="str"' : ''}><f>${_esc(v.text)}</f><v>${r == null ? '' : plain(r)}</v></c>');
        } else {
          b.write('<c r="$ref" s="$st" t="inlineStr"><is><t xml:space="preserve">${_esc('$v')}</t></is></c>');
        }
      }
      b.write('</row>');
    }
    b.write('</sheetData>');
    if (s.merges.isNotEmpty) {
      b.write('<mergeCells count="${s.merges.length}">');
      for (final m in s.merges) {
        b.write('<mergeCell ref="$m"/>');
      }
      b.write('</mergeCells>');
    }
    if (s.centered) b.write('<printOptions horizontalCentered="1"/>');
    b.write('<pageMargins left="0.3" right="0.3" top="0.4" bottom="0.4" header="0.2" footer="0.2"/>');
    b.write('<pageSetup paperSize="9" orientation="landscape" fitToWidth="1" fitToHeight="0"/>');
    b.write('</worksheet>');
    put('xl/worksheets/sheet${i + 1}.xml', b.toString());
  }
  return ZipEncoder().encodeBytes(a);
}
