import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/badge_pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // pw.Column ئەوەی جێی نەبێتەوە بێدەنگ لای دەبات: جارێک QR ـەکە بەم شێوەیە لە باجەکە ون بوو
  test('the QR code really is drawn, even with the longest name and team', () async {
    Future<int> squares(BadgeData b) async {
      final pdf = latin1.decode(await BadgePdf.build([b], compress: false));
      return RegExp(r' re\b').allMatches(pdf).length;
    }

    expect(await squares(const BadgeData(id: 12, name: 'ئاراز', job: 'چاودێر')), greaterThan(100));
    expect(
      await squares(const BadgeData(
          id: 123456,
          name: 'عبدالرحمن محمدمعروف عبدالکریم حەمەساڵح',
          job: 'ژینگەپارێز',
          team: 'تیمی گەڕەکی شەهیدان و بازاڕی گەورە')),
      greaterThan(100),
    );
  });
}
