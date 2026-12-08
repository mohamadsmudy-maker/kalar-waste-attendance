"""فۆنتی Vazirmatn بۆ PDF: شێوە پەیوەستەکانی پیتە کوردییەکان بە کۆدی PUA دەگەیەنێت.

پاکێجی pdf تەنها بە «presentation forms»ی یونیکۆد پیتەکان پێکەوە دەلکێنێت؛ ێ، ڕ، ڵ و ە
ئەو کۆدانەیان نییە. third_party/pdf ئەم کۆدانە بەکاردەهێنێت:
  E001 ڕ کۆتایی | E002 ڵ کۆتایی | E003 ڵ سەرەتا | E004 ڵ ناوەڕاست
  E005 ێ کۆتایی | E006 ێ سەرەتا | E007 ێ ناوەڕاست | E008 ە کۆتایی
بەکارهێنان: python3 tool/kurdish_pdf_font.py assets/fonts/Vazirmatn-Regular.ttf ...
(چەند جار ڕەن بکرێت هیچ ناگۆڕێت)
"""
import sys
from fontTools.ttLib import TTFont

MAP = {0xE001: 'uni0695.fina', 0xE002: 'uni06B5.fina', 0xE003: 'uni06B5.init', 0xE004: 'uni06B5.medi',
       0xE005: 'uni06CE.fina', 0xE006: 'uni06CE.init', 0xE007: 'uni06CE.medi', 0xE008: 'uni06D5.fina'}

for path in sys.argv[1:]:
    f = TTFont(path)
    names = set(f.getGlyphOrder())
    for table in f['cmap'].tables:
        if table.isUnicode():
            for code, glyph in MAP.items():
                assert glyph in names, (path, glyph)
                table.cmap[code] = glyph
    f.save(path)
    print('ok', path)
