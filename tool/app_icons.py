#!/usr/bin/env python3
"""هەموو ئایکۆنەکانی ئەپ لە یەک نیشانەوە دروست دەکات: سپی، بێ بازنە و بێ ناو، لەسەر سەوزی تۆخ.

    python3 tool/app_icons.py

سەرچاوە: tool/logo/line.png
- ئەندرۆید: ic_launcher (کۆن)، ic_launcher_foreground (نوێ؛ هەر مۆبایلێک شێوەی خۆی لێ دەبڕێت) و ic_stat_logo (ئاگادارکردنەوە)
- ئایفۆن: AppIcon — ویندۆز: app_icon.ico — ناو ئەپ: assets/images/logo.png
- وێب: favicon، Icon-192/512، و Icon-maskable-* کە هەموو نیشانەکەیان لەناو بازنەی ٨٠٪ دەمێنێتەوە

قەبارە چەند بچووکتر بێت هێڵەکان ئەستوورتر دەبن، تا لەسەر شاشە هەر دیار بن.
سەوزەکە لە سێ شوێن یەکە: ئێرە، ic_launcher_background.xml و background_color ی web/manifest.json (تا لە کاتی کردنەوەدا
چوارگۆشە دیار نەبێت): ئێرە بیگۆڕە، ئەوانی تر خۆی دەیانگۆڕێت.
پێویستە: numpy, opencv-python, pillow, scipy
"""
import io
import json
import re
import struct

import numpy as np
from PIL import Image, ImageDraw

from logo_assets import bold, line, mark
from splash_pieces import ROOT

GREEN = (20, 57, 35)  # #143923
WIDE, SAFE = .84, .80
TINY = 24.6  # لە سەرووی ئەمەوە: ئایکۆنی کەمتر لە ٤٠ پیکسڵ
RES = ROOT / 'android/app/src/main/res'
DENSITY = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}

MARK = mark(line())
_ys, _xs = np.nonzero(MARK > .5)
CX, CY = (_xs.min() + _xs.max() + 1) / 2, (_ys.min() + _ys.max() + 1) / 2
SPAN = _xs.max() + 1 - _xs.min()  # پانیی نیشانەکە
REACH = 2 * np.hypot(_xs + .5 - CX, _ys + .5 - CY).max()  # تیرەی بازنەیەک کە هەمووی بگرێت


def white(size, side, weight=None):
    """نیشانەکە لە وێنەیەکی [size] پیکسڵیدا؛ [side]: وێنەکە چەند پیکسڵی سەرچاوەکە دەگرێتەوە"""
    small = side / size  # هەر پیکسڵێک چەند پیکسڵی سەرچاوەکەیە
    if weight is None:
        steps = (5.5, (0, 3)), (10.3, (7, 3)), (15.5, (9, 5)), (TINY, (11, 7)), (np.inf, (13, 9))
        weight = next(w for most, w in steps if small <= most)
    pad = int(side)
    al = np.pad(bold(MARK, *weight), pad)
    box = (CX + pad - side / 2, CY + pad - side / 2, CX + pad + side / 2, CY + pad + side / 2)
    out = np.clip(np.asarray(Image.fromarray(al, 'F').resize((size, size), Image.LANCZOS, box=box)), 0, 1)
    return out ** .7 if small > TINY else out  # هێڵی قەڵاکە لە پیکسڵێک باریکترە: با خۆڵەمێشی نەبێت


def tile(size, side=SPAN / WIDE, corner=0.):
    """سپی لەسەر سەوز؛ [corner]: خڕیی گۆشەکان بە بەشی پانییەکە"""
    a = white(size, side)[..., None]
    out = Image.fromarray((np.float32(GREEN) * (1 - a) + 255 * a).round().astype(np.uint8), 'RGB')
    if corner:
        big = Image.new('L', (size * 8, size * 8), 0)
        ImageDraw.Draw(big).rounded_rectangle((0, 0, size * 8 - 1, size * 8 - 1), size * 8 * corner, fill=255)
        out.putalpha(big.resize((size, size), Image.BOX))
    return out


def clear(size, side, weight=None):
    """سپی لەسەر شەفاف"""
    a = (white(size, side, weight) * 255).round().astype(np.uint8)
    return Image.fromarray(np.dstack([np.where(a[..., None] > 0, 255, 0).repeat(3, -1).astype(np.uint8), a]), 'RGBA')


def ico(images):
    """PNG ـەکان لە یەک پەڕگەی .ico دا"""
    data = []
    for im in images:
        b = io.BytesIO()
        im.convert('RGBA').save(b, 'PNG', optimize=True)
        data.append(b.getvalue())
    out, at = struct.pack('<HHH', 0, 1, len(images)), 6 + 16 * len(images)
    for im, b in zip(images, data):
        out += struct.pack('<BBBBHHII', im.width % 256, im.height % 256, 0, 0, 1, 32, len(b), at)
        at += len(b)
    return out + b''.join(data)


def recolour(f, pattern):
    text = f.read_text(encoding='utf-8')
    new, n = re.subn(pattern, lambda m: m[1] + '#%02X%02X%02X' % GREEN, text)
    assert n == 1, f
    f.write_text(new, encoding='utf-8')


def main():
    def png(im, f):
        im.save(f, optimize=True)

    for name, k in DENSITY.items():
        png(tile(round(48 * k), corner=.22), RES / f'mipmap-{name}/ic_launcher.png')
        # 108dp ـە و 72dp ی دیارە: نیشانەکە لەناو بازنەی 66dp ی ئەندرۆیددا دەمێنێتەوە
        png(clear(round(108 * k), REACH / (72 * .84 / 108)), RES / f'mipmap-{name}/ic_launcher_foreground.png')
        png(clear(round(24 * k), SPAN / .96, (11, 9) if k >= 3 else (13, 13)), RES / f'drawable-{name}/ic_stat_logo.png')
    recolour(RES / 'values/ic_launcher_background.xml', r'(<color name="ic_launcher_background">)#\w+')

    folder = ROOT / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
    for i in json.loads((folder / 'Contents.json').read_text())['images']:
        png(tile(round(float(i['size'].split('x')[0]) * int(i['scale'][0]))), folder / i['filename'])

    sizes = (16, 24, 32, 48, 64, 128, 256)
    (ROOT / 'windows/runner/resources/app_icon.ico').write_bytes(
        ico([tile(s, SPAN / (.94 if s < 40 else .88), corner=.18) for s in sizes]))

    png(tile(512, corner=.22), ROOT / 'assets/images/logo.png')
    png(tile(32, SPAN / .94, corner=.18), ROOT / 'web/favicon.png')
    for size in (192, 512):
        png(tile(size), ROOT / f'web/icons/Icon-{size}.png')
        png(tile(size, REACH / SAFE), ROOT / f'web/icons/Icon-maskable-{size}.png')
    recolour(ROOT / 'web/manifest.json', r'("background_color": ")#\w+')
    print('mark', SPAN, 'reach', round(REACH, 1))


if __name__ == '__main__':
    main()
