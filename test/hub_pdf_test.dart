import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/hub_pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('manager PDF builds with KPIs, attention and long tables', () async {
    final bytes = await HubPdf.build(
      period: 'تشرینی دووەم 2026',
      kpis: const [HubPdfKpi('ئامادەبوون', '90٪', 'زیاتر'), HubPdfKpi('مووچە', '5,700,000')],
      attention: const ['٢ بەڵگەنامە بەسەرچووە'],
      tables: [
        HubPdfTable('تیمەکان', const ['تیم', 'ڕێژە'], [for (var i = 0; i < 120; i++) ['تیم $i', '${i % 100}٪']]),
      ],
    );
    final text = latin1.decode(bytes, allowInvalid: true);
    expect(text.startsWith('%PDF'), isTrue);
    expect(RegExp(r'/Type\s*/Page[^s]').allMatches(text).length, greaterThan(1));
  });
}
