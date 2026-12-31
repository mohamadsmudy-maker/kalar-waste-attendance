#!/usr/bin/env python3
"""هەموو ئایکۆنەکانی ئەپ لە یەک نیشانەوە دروست دەکات: سپی، بێ بازنە و بێ ناو، لەسەر سەوزی تۆخ.

    python3 tool/app_icons.py

سەرچاوەکان:
    tool/logo/white.jpg   سپیی 3D لەسەر سەوز: هەموو ئایکۆنە گەورەکان
    tool/logo/mark.png    هەمان نەخشە، تەخت: قەبارە بچووکەکان، ئاگادارکردنەوە و ئایکۆنی یەک‌ڕەنگ

- ئەندرۆید: ic_launcher (کۆن)، ic_launcher_foreground (نوێ؛ هەر مۆبایلێک شێوەی خۆی لێ دەبڕێت)، ic_launcher_monochrome
  (ئەندرۆید ١٣+: ئەوانەی ڕەنگی ئایکۆنەکانیان بە ڕەنگی مۆبایلەکە دەکەن) و ic_stat_logo (ئاگادارکردنەوە)
- ئایفۆن: AppIcon — ویندۆز: app_icon.ico — ناو ئەپ: assets/images/logo.png
- وێب: favicon، Icon-192/512، و Icon-maskable-* کە هەموو نیشانەکەیان لەناو بازنەی ٨٠٪ دەمێنێتەوە

قەبارە چەند بچووکتر بێت هێڵەکان ئەستوورتر دەبن، تا لەسەر شاشە هەر دیار بن.
سەوزەکە هی white.jpg ـە و لە سێ شوێن یەکە: ئێرە، ic_launcher_background.xml و background_color ی web/manifest.json (تا لە کاتی
کردنەوەدا چوارگۆشە دیار نەبێت): ئێرە بیگۆڕە، ئەوانی تر خۆی دەیانگۆڕێت.
پێویستە: numpy, opencv-python, pillow, scipy
"""
import io
import json
import re
import struct

import cv2
import numpy as np
from PIL import Image, ImageDraw

from logo_assets import bold, shape
from splash_pieces import ROOT, SOURCES

GREEN = (8, 57, 35)  # #083923
WIDE, SAFE = .86, .80
RES = ROOT / 'android/app/src/main/res'
DENSITY = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}

MARK = shape('mark')


def edges(m):
    ys, xs = np.nonzero(m)
    return xs.min(), xs.max() + 1, ys.min(), ys.max() + 1


FLAT = X0, X1, Y0, Y1 = edges(MARK > .5)
SPAN = X1 - X0  # پانیی نیشانەکە
_ys, _xs = np.nonzero(MARK > .5)
REACH = 2 * np.hypot(_xs + .5 - (X0 + X1) / 2, _ys + .5 - (Y0 + Y1) / 2).max()  # تیرەی بازنەیەک کە هەمووی بگرێت


def relief():
    """← (سپیی 3D، ڕوونی بە سێبەرەکەیەوە، لێوارەکانی)

    سەوز لە سپی و خۆڵەمێشی جیایە بەوەی G لە R زیاترە: چەندی لە سەوزەکە ماوە = ئەوەی نە نیشانەیە و نە سێبەر.
    """
    a = np.asarray(Image.open(SOURCES / 'white.jpg').convert('RGB')).astype(np.float32)
    red = a[..., 0]
    empty = (cv2.dilate((red > 40).astype(np.uint8), np.ones((41, 41))) == 0).astype(np.float32)[..., None]
    back = cv2.GaussianBlur(a * empty, (0, 0), 60) / np.maximum(cv2.GaussianBlur(empty, (0, 0), 60)[..., None], 1e-5)
    left = np.clip((a[..., 1] - red) / (back[..., 1] - back[..., 0]), 0, 1)
    light = np.clip((a - left[..., None] * back).mean(-1) / 255, 0, 1)
    ease = np.clip((1 - left - .03) / .09, 0, 1)  # دەنکەدەنکەی سەوزەکە نە
    return light * ease, (1 - left) * ease, edges(red > 120)


LIGHT, VEIL, DEEP = relief()


def view(ch, own, size, side):
    """ناوەڕاستی نیشانەکە لە وێنەیەکی [size] پیکسڵیدا؛ [side]: وێنەکە چەند پیکسڵی mark.png دەگرێتەوە"""
    x0, x1, y0, y1 = own  # white.jpg کەمێک درێژترە: دەگەڕێنرێتەوە بۆ هەمان نەخشەی لۆگۆکە
    w, h = side / 2 * (x1 - x0) / SPAN, side / 2 * (y1 - y0) / (Y1 - Y0)
    pad = int(max(w, h))
    cx, cy = (x0 + x1) / 2 + pad, (y0 + y1) / 2 + pad
    im = Image.fromarray(np.pad(ch, pad).astype(np.float32), 'F').resize((size, size), Image.LANCZOS, box=(cx - w, cy - h, cx + w, cy + h))
    return np.clip(np.asarray(im), 0, 1)


def draw(size, side, far=1.):
    """← (سپی، ڕوونی). [far]: ئەگەر مۆبایلەکە خۆی وێنەکە بچووکتر پیشان بدات"""
    small = side / size * far  # هەر پیکسڵێکی شاشە چەند پیکسڵی mark.png ـە
    if small <= 16:
        grow, gain = next(v for most, v in (((2.2, (0, 1)), (4, (3, 1.03)), (10.6, (5, 1.06)), (16, (9, 1.1)))) if small <= most)
        light = np.clip((bold(LIGHT, grow) if grow else LIGHT) * gain, 0, 1)
        light, veil = view(light, DEEP, size, side), view(np.maximum(VEIL, light), DEEP, size, side)
        return light, np.maximum(light, veil)
    a = flat(size, side, 9 if small < 45 else 13)
    return a, a


def flat(size, side, grow):
    a = view(bold(MARK, grow), FLAT, size, side)
    return a ** .7 if side / size > 16 else a  # هێڵەکان لە پیکسڵێک باریکترن: با خۆڵەمێشی نەبن


def tile(size, side=SPAN / WIDE, corner=0.):
    """سپی لەسەر سەوز؛ [corner]: خڕیی گۆشەکان بە بەشی پانییەکە"""
    light, veil = draw(size, side)
    out = Image.fromarray((light[..., None] * 255 + (1 - veil[..., None]) * np.float32(GREEN)).round().astype(np.uint8), 'RGB')
    if corner:
        big = Image.new('L', (size * 8, size * 8), 0)
        ImageDraw.Draw(big).rounded_rectangle((0, 0, size * 8 - 1, size * 8 - 1), size * 8 * corner, fill=255)
        out.putalpha(big.resize((size, size), Image.BOX))
    return out


def clear(size, side):
    """سپیی 3D و سێبەرەکەی، لەسەر شەفاف"""
    light, veil = draw(size, side, 1.25)
    c = light / np.maximum(veil, 1e-3)
    out = np.dstack([c, c, c, veil])
    return Image.fromarray((np.where(veil[..., None] > .012, out, 0).clip(0, 1) * 255).round().astype(np.uint8), 'RGBA')


def plain(size, side, grow):
    """یەک ڕەنگ لەسەر شەفاف: ئەندرۆید خۆی ڕەنگی دەکات"""
    a = (flat(size, side, grow) * 255).round().astype(np.uint8)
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

    # 108dp ـە و 72dp ی دیارە: نیشانەکە لەناو بازنەی 66dp ی ئەندرۆیددا دەمێنێتەوە
    adaptive = REACH / (72 * .88 / 108)
    for name, k in DENSITY.items():
        png(tile(round(48 * k), corner=.22), RES / f'mipmap-{name}/ic_launcher.png')
        png(clear(round(108 * k), adaptive), RES / f'mipmap-{name}/ic_launcher_foreground.png')
        png(plain(round(108 * k), adaptive, 7), RES / f'mipmap-{name}/ic_launcher_monochrome.png')
        png(plain(round(24 * k), SPAN / .96, 9 if k >= 3 else 13), RES / f'drawable-{name}/ic_stat_logo.png')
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
