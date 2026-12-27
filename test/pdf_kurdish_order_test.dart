// test/pdf_kurdish_order_test.dart
//
// 📄 ڕیزبەندی پیتەکان لە PDF: شێوە پەیوەستەکانی ڕ، ڵ، ێ و ە کۆدی تایبەتیان هەیە (third_party/bidi)،
// و دەبێت وەک هەر پیتێکی کوردی لە ڕاستەوە بۆ چەپ بنووسرێن.
// ignore: depend_on_referenced_packages
import 'package:bidi/bidi.dart' as bidi;
import 'package:flutter_test/flutter_test.dart';

// ئەو کۆدانەی لە فۆنتی PDF ـدان (tool/kurdish_pdf_font.py)
const _lInitial = '\uE003', _lMedial = '\uE004', _eMedial = '\uE007', _aeFinal = '\uE008';

/// پیتەکان بەو ڕیزەی لەسەر کاغەز دەردەکەون: لە چەپەوە بۆ ڕاست
String _onPaper(String s) => String.fromCharCodes(bidi.logicalToVisual(s));

void main() {
  test('two Kurdish letters side by side keep their order', () {
    expect(_onPaper('هەڵگرتن'), contains('$_lInitial$_aeFinal'), reason: 'not هڵەگرتن');
    expect(_onPaper('پێڵاو'), contains('$_lMedial$_eMedial'), reason: 'not پڵێاو');
    expect(_onPaper('ساڵێک'), contains('$_eMedial$_lInitial'), reason: 'not ساێڵک');
  });

  test('a number after a word that ends with ە stays outside the word', () {
    expect(_onPaper('مووچە: 250,000'), startsWith('250,000 :$_aeFinal'));
    expect(_onPaper('مانگانە ÷ 30'), startsWith('30 ÷ $_aeFinal'));
    expect(_onPaper('جزمە 43'), startsWith('43 $_aeFinal'));
  });

  test('Latin words and numbers are still written left to right', () {
    expect(_onPaper('فایلی Excel 2026'), startsWith('Excel 2026 '));
    expect(_onPaper('KIA 12-345'), 'KIA 12-345');
  });
}
