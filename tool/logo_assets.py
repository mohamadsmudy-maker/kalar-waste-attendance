#!/usr/bin/env python3
"""لۆگۆ وەستاوەکانی ناو ئەپ لە یەک وێنەوە دروست دەکات.

    python3 tool/logo_assets.py <وێنەی لۆگۆی زێڕین لەسەر سەوز، 944x931>

دەردەچێت:
    assets/images/splash_emblem.webp   مەدالیا، سەوزی پشتەوەی تێدایە
    web/icons/boot_emblem.webp         نەخشی کاڵی لۆگۆکە بۆ چاوەڕوانیی وێب (بێ بازنە؛ ئەوە web/index.html دەیکێشێت)
    assets/images/logo_full.png        شەفاف، بە ناو و بازنەوە (PDFـی ڕێنمایی)
    assets/images/logo_gold.png        تەخت و شەفاف، بێ ناو و بێ بازنە (سەرپەڕەکان): تەنها گەڵا و لقەکانی سەوز دەکات

ئایکۆنی ئەپ (ic_launcher، favicon، app_icon.ico) و لۆگۆی سپی و سەر کاغەز دەستیان لێ نادرێت.
ئایکۆنی وێب (Icon-*): tool/web_icons.py
لۆگۆی جوڵاو: tool/splash_pieces.py
پێویستە: numpy, opencv-python, pillow
"""
import sys

import cv2
import numpy as np
from PIL import Image

from splash_pieces import ROOT, cut

IMAGES = ROOT / 'assets/images'
# سەوزی زەیتوونی بۆ لۆگۆ تەختەکە: لە سەرەوە ڕوونتر، وەک زێڕەکەی
LEAF_TOP, LEAF_BOTTOM = np.array([190, 209, 134], np.float32), np.array([164, 185, 104], np.float32)


def shrink(rgb, alpha, box, size):
    """بچووککردنەوە بە ڕەنگی لێدراو لە ڕوونی، تا لێوارەکان ڕەنگیان لێ نەیەت"""
    def one(ch):
        return np.asarray(Image.fromarray(ch.astype(np.float32), 'F').resize((size, size), Image.LANCZOS, box=box))

    a = np.clip(one(alpha), 0, 1)
    pm = np.dstack([one(rgb[..., i] * alpha) for i in range(3)])
    c = np.clip(pm / np.maximum(a, 1e-3)[..., None], 0, 255)
    out = np.dstack([c, a * 255]).round().astype(np.uint8)
    out[out[..., 3] < 3] = 0
    return out


def round_logos(a, al, col, cx, cy, r):
    half = r + 2.75
    box = (cx + .5 - half, cy + .5 - half, cx + .5 + half, cy + .5 + half)
    yy, xx = np.mgrid[0:al.shape[0], 0:al.shape[1]].astype(np.float32)
    disc = np.clip(r + 1 - np.hypot(xx - cx, yy - cy), 0, 1)
    Image.fromarray(shrink(a, disc, box, 600), 'RGBA').save(IMAGES / 'splash_emblem.webp', quality=92, alpha_quality=95, method=6)
    faint = al * np.clip(col.mean(-1) / 255 * 1.25, 0, 1) * (np.hypot(xx - cx, yy - cy) < r - 25)
    Image.fromarray(shrink(np.full_like(col, (233, 217, 166)), faint, box, 600), 'RGBA').save(
        ROOT / 'web/icons/boot_emblem.webp', quality=70, alpha_quality=70, method=6)
    Image.fromarray(shrink(col, al, box, 600), 'RGBA').save(IMAGES / 'logo_full.png', optimize=True)


def flat_logo(al, leaf, cx, cy, r):
    f = IMAGES / 'logo_gold.png'
    flat = np.array(Image.open(f).convert('RGBA')).astype(np.float32)
    size, fa = flat.shape[0], flat[..., 3] / 255
    yy, xx = np.mgrid[0:al.shape[0], 0:al.shape[1]].astype(np.float32)
    # وێنەکە بخە سەر لۆگۆ تەختەکە: بێ بازنە و بێ ناو
    src = al * (np.hypot(xx - cx, yy - cy) < r - 25)
    src[(yy < 270) & ~((xx > 345) & (xx < 590) & (yy > 194))] = 0
    s = 1.32
    m = np.float32([[1 / s, 0, cx + .5 - size / 2 / s], [0, 1 / s, 134.9]])
    stop = (cv2.TERM_CRITERIA_EPS | cv2.TERM_CRITERIA_COUNT, 400, 1e-7)
    fit, m = cv2.findTransformECC(cv2.GaussianBlur(fa, (0, 0), 1.5), cv2.GaussianBlur(src.astype(np.float32), (0, 0), 1.2),
                                  m, cv2.MOTION_AFFINE, stop, None, 5)
    assert fit > .97, ('لۆگۆکان یەک ناگرنەوە', fit)
    warp = lambda v: cv2.warpAffine(v.astype(np.float32), m, (size, size), flags=cv2.INTER_LINEAR | cv2.WARP_INVERSE_MAP)
    solid, green = warp(src) > .6, warp(src * leaf) > .3
    # هەر پیکسڵێکی لۆگۆ تەختەکە ڕەنگی نزیکترین شوێنی وێنەکە وەردەگرێت
    _, near = cv2.distanceTransformWithLabels((~solid).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    lut = np.zeros(near.max() + 1, np.float32)
    lut[near[solid]] = green[solid]
    k = cv2.GaussianBlur(lut[near], (0, 0), .8)[..., None]
    rows = np.nonzero((k[..., 0] > .5) & (fa > .5))[0]
    v = np.clip((np.arange(size) - rows.min()) / (rows.max() - rows.min()), 0, 1)[:, None, None]
    leafs = LEAF_TOP + (LEAF_BOTTOM - LEAF_TOP) * v
    flat[..., :3] = flat[..., :3] * (1 - k) + leafs * k
    out = flat.round().astype(np.uint8)
    out[out[..., 3] == 0] = 0
    Image.fromarray(out, 'RGBA').save(f, optimize=True)
    print('logo_gold fit', round(float(fit), 3))


def main(src):
    a, al, col, leaf, cx, cy, r = cut(src)
    assert leaf.any(), 'گەڵای سەوز لە وێنەکەدا نییە'
    round_logos(a, al, col, cx, cy, r)
    flat_logo(al, leaf, cx, cy, r)
    for f in ('assets/images/splash_emblem.webp', 'web/icons/boot_emblem.webp', 'assets/images/logo_full.png', 'assets/images/logo_gold.png'):
        print(f, Image.open(ROOT / f).size, (ROOT / f).stat().st_size // 1024, 'KB')


if __name__ == '__main__':
    main(sys.argv[1])
