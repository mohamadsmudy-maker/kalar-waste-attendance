// lib/services/digits.dart
//
// 🔢 ژمارەی نووسراو بە دەست.
// کیبۆردی کوردی و عەرەبی «٦٠٠٠٠» یان «۶۰۰۰۰» دەنووسێت، و زۆر کەس «60,000» دەنووسن. Dart تەنها «60000» دەناسێت.
// هەر خانەیەکی ژمارە بە [wholeInput] یان [decimalInput] دەنووسرێت و لێرەوە دەخوێنرێتەوە.
// دەقێک کە ژمارە نەبێت دەبێتە null: هەڵە پیشان بدە، بە بێدەنگی مەیکە بە 0.
import 'package:flutter/services.dart';

final _eastern = RegExp('[٠-٩۰-۹٫٬]');

/// «٦٠» و «۶۰» ← «60»، «٫» ← «.» و «٬» ← «,»؛ پیتەکانی تر وەک خۆیان. درێژیی دەقەکە ناگۆڕێت.
String latinDigits(String s) => s.replaceAllMapped(_eastern, (m) {
      final c = m[0]!.codeUnitAt(0);
      if (c == 0x066B) return '.';
      if (c == 0x066C) return ',';
      return '${c - (c >= 0x06F0 ? 0x06F0 : 0x0660)}';
    });

final _plain = RegExp(r'^-?(\d+\.?\d*|\.\d+)$');
final _grouped = RegExp(r'^-?\d{1,3}([, ]\d{3})+(\.\d*)?$');
final _dotted = RegExp(r'^\d{1,3}(\.\d{3})+$');

/// بۆشاییەکان دەبنە یەک، و نیشانە شاراوەکانی ڕاست بۆ چەپ (لە کۆپیکردنەوە دێن) لادەبرێن
String _clean(String s) =>
    latinDigits(s).replaceAll(RegExp('[\u200e\u200f\u202a-\u202e\u2066-\u2069]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

/// «60,000»، «٦٠٬٠٠٠»، «1 500» و «٢٫٥» هەموویان دەناسرێن. null = بەتاڵە یان ژمارە نییە.
num? parseNum(String s) {
  var t = _clean(s);
  if (_grouped.hasMatch(t)) t = t.replaceAll(RegExp('[, ]'), '');
  return _plain.hasMatch(t) ? num.parse(t) : null;
}

/// ژمارەی تەواو (ڕۆژ، کیلۆمەتر، ساڵ). «12.5» ← null
int? parseWhole(String s) {
  final n = parseNum(s);
  return n == null || n != n.roundToDouble() ? null : n.round();
}

/// بڕی پارە بە دینار: «60.000» یش 60 هەزارە، چونکە دینار وردەی نییە
num? parseDinar(String s) {
  final t = _clean(s);
  return parseNum(_dotted.hasMatch(t) ? t.replaceAll('.', '') : t);
}

/// ژمارە بۆ ناو خانەی نووسین: وەک خۆی، بێ فاریزە و بێ سفری زیادە (12.0 ← 12، 49.99 ← 49.99)
String numText(num v) {
  final r = (v * 100).round() / 100;
  return r == r.roundToDouble() ? r.toStringAsFixed(0) : '$r';
}

/// لە کاتی نووسیندا ژمارەی کوردی و عەرەبی یەکسەر دەبنە لاتینی
class LatinDigitsFormatter extends TextInputFormatter {
  const LatinDigitsFormatter();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final t = latinDigits(newValue.text);
    return t == newValue.text ? newValue : newValue.copyWith(text: t);
  }
}

/// خانەی ژمارەی تەواو و دینار: جگە لە ژمارە هیچ نانووسرێت («60,000» دەبێتە 60000)
final wholeInput = <TextInputFormatter>[const LatinDigitsFormatter(), FilteringTextInputFormatter.digitsOnly];

/// خانەی بڕ (لیتر، کیلۆ): ژمارە و خاڵ
final decimalInput = <TextInputFormatter>[
  const LatinDigitsFormatter(),
  FilteringTextInputFormatter.allow(RegExp('[0-9.]')),
];
