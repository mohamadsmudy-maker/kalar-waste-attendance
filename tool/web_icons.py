#!/usr/bin/env python3
"""ئایکۆنی ئەپی وێب لە ئایکۆنە گەورەکەوە دروست دەکات: هەمان وێنە و هەمان سەوز، تەنها نیشانەکە گەورەترە.

    python3 tool/web_icons.py

- Icon-192 / Icon-512: ئایفۆن، کۆمپیوتەر و وێبگەڕ (نیشانەکە ٨٤٪ی پانییەکەیە)
- Icon-maskable-*: ئەندرۆید؛ هەر مۆبایلێک شێوەی خۆی لێ دەبڕێت، بۆیە هەموو نیشانەکە لەناو بازنەی ٨٠٪ دەمێنێتەوە.
  بەم شێوەیە لەسەر شاشە هەمان گەورەیی ئایکۆنی APK دەبێت.

پاشبنەماکە بە تەواوی یەک ڕەنگە و هەمان background_color ی web/manifest.json ـە، تا لە کاتی کردنەوەدا چوارگۆشە دیار نەبێت.
پێویستە: numpy, pillow
"""
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / 'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png'
GREEN = np.array([15, 64, 34], np.float32)  # #0F4022
WIDE, SAFE = .84, .80


def main():
    rgb = np.asarray(Image.open(SOURCE).convert('RGB')).astype(np.float32)
    # نیشانەکە سپییە لەسەر سەوز: چەندی سپییە = ڕوونییەکەی
    alpha = np.clip(((rgb - GREEN) / (255 - GREEN)).mean(-1), 0, 1)
    alpha[alpha < .02] = 0
    ys, xs = np.nonzero(alpha > .5)
    cx, cy = (xs.min() + xs.max() + 1) / 2, (ys.min() + ys.max() + 1) / 2
    wide = xs.max() + 1 - xs.min()
    reach = 2 * np.hypot(xs + .5 - cx, ys + .5 - cy).max()
    mark = Image.fromarray(alpha, 'F')
    for name, side in (('Icon', wide / WIDE), ('Icon-maskable', reach / SAFE)):
        box = (cx - side / 2, cy - side / 2, cx + side / 2, cy + side / 2)
        for size in (192, 512):
            a = np.clip(np.asarray(mark.resize((size, size), Image.LANCZOS, box=box)), 0, 1)[..., None]
            out = (GREEN * (1 - a) + 255 * a).round().astype(np.uint8)
            f = ROOT / f'web/icons/{name}-{size}.png'
            Image.fromarray(out, 'RGB').save(f, optimize=True)
            print(f.name, size, f'{wide / side:.2f}', f.stat().st_size // 1024, 'KB')


if __name__ == '__main__':
    main()
