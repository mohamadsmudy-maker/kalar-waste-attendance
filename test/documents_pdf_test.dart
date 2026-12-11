// test/documents_pdf_test.dart
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/badge_pdf.dart';
import 'package:kalar_waste_attendance/services/documents_pdf.dart';

Uint8List _jpg(int w, int h, int r, int g, int b) {
  final im = img.Image(width: w, height: h);
  img.fill(im, color: img.ColorRgb8(r, g, b));
  img.drawRect(im, x1: 10, y1: 10, x2: w - 10, y2: h - 10, color: img.ColorRgb8(255, 255, 255), thickness: 6);
  return Uint8List.fromList(img.encodeJpg(im));
}

WorkerDocument _d(String id, String title, {String rel = '', String person = ''}) =>
    WorkerDocument(id: id, title: title, path: id, relation: rel, person: person);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('documents are grouped by owner, front and back paired', () {
    final docs = [
      _d('c1', 'کارتی نیشتمانی - پێشەوە', rel: 'child', person: 'سارا'),
      _d('w2', 'کارتی نیشتمانی - پشتەوە'),
      _d('s1', 'کارتی نیشتمانی - پێشەوە', rel: 'spouse', person: 'فاطمە'),
      _d('w1', 'کارتی نیشتمانی - پێشەوە'),
      _d('w3', 'گرێبەستی کار'),
      _d('w4', 'پسوولەی خۆراک'),
      _d('c2', 'کارتی نیشتمانی - پشتەوە', rel: 'child', person: 'سارا'),
      _d('x', 'بێ وێنە'),
    ];
    final bytes = {
      for (final d in docs)
        if (d.id != 'x') d.path: Uint8List(1),
    };
    final g = DocumentsPdf.group(docs, bytes);
    expect([for (final o in g) o.label], ['خۆی', 'هاوسەر: فاطمە', 'منداڵ: سارا']);
    final self = g.first.docs;
    expect(self.first.title, 'کارتی نیشتمانی');
    expect(self.first.back, isNotNull);
    expect([for (final d in self.skip(1)) d.title], ['پسوولەی خۆراک', 'گرێبەستی کار'], reason: 'cards before pages');
    expect(self.last.card, isFalse);
    expect(g[1].docs.single.back, isNull, reason: 'spouse has only the front');
  });

  test('card-shaped photos sit with the cards, page-shaped ones go last', () {
    final docs = [
      _d('a', 'کارتی نیشتمانی - پێشەوە'),
      _d('b', 'کارتی نیشتمانی - پشتەوە'),
      _d('c', 'ساڵانەی ئۆتۆمبێل'),
      _d('d', 'ناسنامەی کۆمپانیا'), // ناوێکی نەناسراو، بەڵام شێوەی کارتە
      _d('e', 'بڕوانامە'), // شێوەی A4
    ];
    final bytes = {
      'a': _jpg(856, 540, 30, 110, 80),
      'b': _jpg(856, 540, 60, 90, 160),
      'c': _jpg(900, 600, 230, 210, 60),
      'd': _jpg(800, 500, 90, 90, 200),
      'e': _jpg(1240, 1754, 230, 230, 230),
    };
    final self = DocumentsPdf.group(docs, bytes).single.docs;
    expect([for (final d in self) (d.title, d.card)], [
      ('کارتی نیشتمانی', true),
      ('ساڵانەی ئۆتۆمبێل', true),
      ('ناسنامەی کۆمپانیا', true),
      ('بڕوانامە', false),
    ]);
  });

  test('small documents are packed together on one page', () async {
    final card = _jpg(856, 540, 30, 110, 80), wide = _jpg(1000, 700, 200, 120, 40);
    final a4 = _jpg(1240, 1754, 230, 230, 230);
    expect(DocumentsPdf.isSmall(PrintDoc('x', front: wide, card: false)), isTrue);
    expect(DocumentsPdf.isSmall(PrintDoc('x', front: a4, card: false)), isFalse);
    final pdf = await DocumentsPdf.build(
      name: 'تاقی',
      owners: [
        PrintOwner('خۆی', [
          PrintDoc('کارتی نیشتمانی', front: card, back: card),
          PrintDoc('ساڵانەی ئۆتۆمبێل', front: card),
          PrintDoc('بڕوانامە', front: wide, card: false),
        ]),
        PrintOwner('هاوسەر: فاطمە', [PrintDoc('کارتی نیشتمانی', front: card, back: card)]),
      ],
    );
    final pages = RegExp(r'/Type\s*/Page(?![s\w])').allMatches(String.fromCharCodes(pdf)).length;
    expect(pages, 1);
  });

  test('printable A4 with real-size cards', () async {
    final owners = [
      PrintOwner('خۆی', [
        PrintDoc('کارتی نیشتمانی', front: _jpg(856, 540, 30, 110, 80), back: _jpg(856, 540, 60, 90, 160)),
        PrintDoc('پسوولەی خۆراک', front: _jpg(700, 500, 200, 150, 60)),
        PrintDoc('مۆڵەتی شۆفێری', front: _jpg(856, 540, 120, 60, 60)),
        PrintDoc('گرێبەستی کار', front: _jpg(1200, 1600, 230, 230, 230), card: false),
      ]),
      PrintOwner('هاوسەر: فاطمە', [
        PrintDoc('کارتی نیشتمانی', front: _jpg(856, 540, 140, 60, 130), back: _jpg(856, 540, 90, 60, 130)),
      ]),
      PrintOwner('منداڵ: سارا', [
        PrintDoc('کارتی نیشتمانی', front: _jpg(856, 540, 40, 140, 160), back: _jpg(856, 540, 40, 100, 160)),
      ]),
      PrintOwner('منداڵ: ئاراس', [PrintDoc('کارتی نیشتمانی', front: _jpg(856, 540, 160, 140, 40))]),
    ];
    final pdf = await DocumentsPdf.build(
      name: 'ئەحمەد کەریم محمود',
      subtitle: 'کرێکار • سەر جادە',
      photo: _jpg(300, 300, 90, 90, 90),
      owners: owners,
    );
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    final out = Platform.environment['SHOT_DIR'];
    if (out != null) File('$out/documents.pdf').writeAsBytesSync(pdf);
  });

  test('badges: 9 fronts per page, then backs', () async {
    final badges = [
      for (var i = 0; i < 11; i++)
        BadgeData(
          id: 120 + i,
          name: i == 1 ? 'عبدالرحمن محمد عبدالله ئەحمەد کەریم' : 'کرێکاری ژمارە $i',
          job: i == 0 ? 'شۆفێر' : 'کرێکار',
          team: 'کرێکارانی سەر جادە',
          photo: i.isEven ? _jpg(300, 360, 90, 90, 90) : null,
        ),
    ];
    expect(badges.first.number, 'KW-00120');
    final pdf = await BadgePdf.build(badges, year: 2026);
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    final out = Platform.environment['SHOT_DIR'];
    if (out != null) File('$out/badges.pdf').writeAsBytesSync(pdf);
  });
}
