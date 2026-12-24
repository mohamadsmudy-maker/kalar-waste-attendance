#!/usr/bin/env python3
"""ژمارە و پیتی لاتینی ئەپەکە: assets/fonts/KalarLatin-*.ttf

فۆنتە کوردییەکان (گۆران، ڕەبەر) یەک ئەستووریان هەیە و ژمارە و پیتە لاتینەکانیان لە پیتە کوردییەکان زۆر گەورەترن،
بۆیە ژمارەی تۆخ دەستکرد و ناڕێک دەردەکەوت. ئەم فۆنتە تەنها ژمارە، پیتی لاتین و نیشانەکانی ناویانی تێدایە
(لە Vazirmatn، مۆڵەتی OFL): کەمێک بچووکتر، بە هەمان پێوەری دێڕی فۆنتە کوردییەکان (بەرزیی دێڕ ناگۆڕێت)،
بە چوار ئەستووری ڕاستەقینە. کەوانە و نیشانەی پرسیار نەخراونەتە ناوی، چونکە هی دەقە کوردییەکەن.

    pip install fonttools
    python3 tool/latin_font.py
"""
import os
import string

from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.subset import Options, Subsetter
from fontTools.ttLib import TTFont

FONTS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'assets', 'fonts')
FAMILY = 'KalarLatin'
# 1,234.5 • 12:30 • 24/12 • 50% • +5 • −3 • KV-0032 • Excel • GPS
CHARS = string.digits + string.ascii_letters + '.,:/%+-−٪$@&_#'
SCALE = 0.90
ASCENT, DESCENT = 1955, -1040  # KGoran و Rabar (upem 2048)
WEIGHTS = {'Regular': 400, 'Medium': 500, 'Bold': 700, 'ExtraBold': 800}


def build(style: str, weight: int) -> str:
    font = TTFont(os.path.join(FONTS, f'Vazirmatn-{style}.ttf'))
    opt = Options()
    opt.layout_features = []  # ژمارەکان هەموویان یەک پانین؛ هیچ تایبەتمەندییەکی OpenType پێویست نییە
    opt.name_IDs = ['*']
    opt.notdef_outline = True
    sub = Subsetter(opt)
    sub.populate(unicodes=[ord(c) for c in CHARS])
    sub.subset(font)

    glyphs, glyf, hmtx = font.getGlyphSet(), font['glyf'], font['hmtx']
    scaled = {}
    for name in font.getGlyphOrder():
        rec = DecomposingRecordingPen(glyphs)
        glyphs[name].draw(rec)
        pen = TTGlyphPen(None)
        rec.replay(TransformPen(pen, (SCALE, 0, 0, SCALE, 0, 0)))
        scaled[name] = pen.glyph()
    for name, g in scaled.items():
        glyf[name] = g
        g.recalcBounds(glyf)
        adv, _ = hmtx[name]
        hmtx[name] = (round(adv * SCALE), getattr(g, 'xMin', 0) or 0)

    font['hhea'].ascent, font['hhea'].descent, font['hhea'].lineGap = ASCENT, DESCENT, 0
    os2 = font['OS/2']
    os2.sTypoAscender, os2.sTypoDescender, os2.sTypoLineGap = ASCENT, DESCENT, 0
    os2.usWinAscent, os2.usWinDescent = ASCENT, -DESCENT
    os2.usWeightClass = weight
    for tag in ('GDEF', 'GPOS', 'GSUB', 'STAT', 'prep', 'gasp', 'DSIG'):
        if tag in font:
            del font[tag]
    for rec in font['name'].names:
        text = {1: FAMILY, 3: f'{FAMILY}-{style}', 4: f'{FAMILY} {style}', 6: f'{FAMILY}-{style}', 16: FAMILY}.get(rec.nameID)
        if text:
            rec.string = text
    out = os.path.join(FONTS, f'{FAMILY}-{style}.ttf')
    font.save(out)
    return out


if __name__ == '__main__':
    for s, w in WEIGHTS.items():
        p = build(s, w)
        print(os.path.basename(p), os.path.getsize(p), 'bytes')
