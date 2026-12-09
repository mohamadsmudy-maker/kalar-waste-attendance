// lib/services/xlsx_reader.dart
//
// 📖 خوێنەرێکی سادەی Excel (.xlsx) — تەنها نرخەکان (نەک شێوە):
// پەڕەکان بە ناو و ڕیزبەندییان، هەر خانەیەک: ژمارە (num)، دەق (String)، یان null.
// بۆ فۆرمولا نرخی ژمێردراوی هەڵگیراو دەخوێنرێتەوە (وەک Excel نیشانی دەدات).
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

class XlsxSheet {
  XlsxSheet(this.name, this.rows);

  final String name;

  /// ڕیزەکان بە ڕیزبەندی (ڕیزی بەتاڵ وەک لیستی بەتاڵ)؛ هەر ڕیزێک بە ئیندێکسی ستوون (0 = A)
  final List<List<Object?>> rows;

  Object? cell(int r, int c) => r < rows.length && c < rows[r].length ? rows[r][c] : null;
}

class XlsxFormatException implements Exception {
  const XlsxFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

String _unesc(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (m) => String.fromCharCode(int.parse(m[1]!, radix: 16)))
    .replaceAllMapped(RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m[1]!)))
    .replaceAll('&amp;', '&');

/// هەموو دەقەکانی `<t>…</t>` لە پارچەیەکدا (rich text چەند `<r><t>` ی هەیە)
String _texts(String xml) =>
    RegExp(r'<t(?:\s[^>]*)?>([\s\S]*?)</t>').allMatches(xml).map((m) => _unesc(m[1]!)).join();

String? _attr(String tag, String name) => RegExp('\\b$name="([^"]*)"').firstMatch(tag)?.group(1);

/// "AB12" → 27 (ئیندێکسی ستوون)
int _col(String ref) {
  var n = 0;
  for (final ch in ref.codeUnits) {
    if (ch < 65 || ch > 90) break;
    n = n * 26 + (ch - 64);
  }
  return n - 1;
}

List<XlsxSheet> readXlsx(Uint8List bytes) {
  final Archive zip;
  try {
    zip = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw XlsxFormatException('ئەمە فایلی Excel (.xlsx) نییە');
  }
  String? file(String path) {
    final f = zip.findFile(path);
    return f == null ? null : utf8.decode(f.content, allowMalformed: true);
  }

  final workbook = file('xl/workbook.xml');
  if (workbook == null) throw XlsxFormatException('ئەمە فایلی Excel (.xlsx) نییە');

  // rId → ڕێڕەوی پەڕە
  final rels = <String, String>{};
  for (final m in RegExp(r'<Relationship\b[^>]*>').allMatches(file('xl/_rels/workbook.xml.rels') ?? '')) {
    final id = _attr(m[0]!, 'Id'), target = _attr(m[0]!, 'Target');
    if (id == null || target == null) continue;
    rels[id] = target.startsWith('/') ? target.substring(1) : 'xl/$target';
  }

  final shared = [
    for (final m in RegExp(r'<si(?:\s[^>]*)?>([\s\S]*?)</si>').allMatches(file('xl/sharedStrings.xml') ?? '')) _texts(m[1]!),
  ];

  final sheets = <XlsxSheet>[];
  for (final m in RegExp(r'<sheet\b[^>]*/?>').allMatches(workbook)) {
    final tag = m[0]!;
    final name = _unesc(_attr(tag, 'name') ?? '');
    final rid = _attr(tag, 'r:id');
    final xml = rid == null ? null : file(rels[rid] ?? '');
    if (xml == null) continue;
    final rows = <List<Object?>>[];
    var nextRow = 0;
    for (final rm in RegExp(r'<row\b([^>]*?)(?:/>|>([\s\S]*?)</row>)').allMatches(xml)) {
      final r = int.tryParse(_attr(rm[1]!, 'r') ?? '');
      final ri = r == null ? nextRow : r - 1;
      nextRow = ri + 1;
      while (rows.length <= ri) {
        rows.add(<Object?>[]);
      }
      final cells = rows[ri];
      var nextCol = 0;
      for (final cm in RegExp(r'<c\b([^>]*?)(?:/>|>([\s\S]*?)</c>)').allMatches(rm[2] ?? '')) {
        final attrs = cm[1]!, body = cm[2] ?? '';
        final ref = _attr(attrs, 'r');
        final ci = ref == null ? nextCol : _col(ref);
        nextCol = ci + 1;
        final t = _attr(attrs, 't');
        final v = RegExp(r'<v(?:\s[^>]*)?>([\s\S]*?)</v>').firstMatch(body)?.group(1);
        Object? value;
        switch (t) {
          case 's':
            final i = int.tryParse(v ?? '');
            value = i != null && i < shared.length ? shared[i] : null;
          case 'inlineStr':
            value = _texts(body);
          case 'str':
          case 'e':
            value = v == null ? null : _unesc(v);
          case 'b':
            value = v == '1';
          default:
            value = v == null ? null : num.tryParse(v) ?? _unesc(v);
        }
        if (value is String && value.trim().isEmpty) value = null;
        if (value == null) continue;
        while (cells.length <= ci) {
          cells.add(null);
        }
        cells[ci] = value;
      }
    }
    sheets.add(XlsxSheet(name, rows));
  }
  return sheets;
}
