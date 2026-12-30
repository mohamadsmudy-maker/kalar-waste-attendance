#!/usr/bin/env python3
"""لۆگۆ وەستاوەکانی ئەپ و PDF لە سەرچاوەکانی tool/logo ـەوە دروست دەکات.

    python3 tool/logo_assets.py

سەرچاوەکان (هەموویان هەمان نەخشەن، 1024x1024):
    tool/logo/gold.png    زێڕین بە گەڵای سەوز، شەفاف
    tool/logo/line.png    شێوەی لۆگۆ یەک‌ڕەنگەکان (سپی، زەرد، سەوز): چەندی سپییە = ڕوونییەکەی
    tool/logo/metal.jpg   زێڕینی 3D لەسەر سەوز (سپلاش)

دەردەچێت:
  شاشەکان
    assets/images/logo_gold.webp        نیشانەی 3D بێ ناو و بێ بازنە (چوونەژوورەوە)
    assets/images/logo_yellow.png       نیشانەی زەرد: لە قەبارەی بچووکدا لەسەر سەوز لە هەمووان ڕوونترە (سەرپەڕەکان)
    assets/images/logo_white.png        سپی، بە ناو و بازنەوە (نیشانەی ئاوی)
    assets/images/splash_emblem.webp    مەدالیای 3D، سەوزی پشتەوەی تێدایە
    web/icons/boot_emblem.webp          نەخشی کاڵ بۆ چاوەڕوانیی وێب (بێ بازنە؛ ئەوە web/index.html دەیکێشێت)
  چاپ (PDF)
    assets/images/logo_paper.png        سەوز، بە ناو و بازنەوە: سەر کاغەزی سپی
    assets/images/logo_paper_mark.png   سەوز، تەنها نیشانەکە: شوێنی بچووک لەسەر کاغەز
    assets/images/logo_on_green.png     زەرد، بە ناو و بازنەوە: سەر شریتی سەوز (ڕووی باج، ڕێنمایی)
    assets/images/logo_full.png         زێڕین بە گەڵای سەوز، بە ناو و بازنەوە: پشتی باج

لۆگۆی جوڵاو: tool/splash_pieces.py — ئایکۆنەکان: tool/app_icons.py
پێویستە: numpy, opencv-python, pillow (scipy بۆ splash_pieces)
"""
import cv2
import numpy as np
from PIL import Image

from splash_pieces import C, ROOT, SIZE, SOURCES, pieces, together, cut

IMAGES = ROOT / 'assets/images'
YELLOW, GREEN, WHITE = (243, 200, 12), (30, 85, 39), (255, 255, 255)
RING = (511, 511.5, 487)  # ناوەڕاست و نیوەتیرەی بازنەکە لە لۆگۆ تەختەکاندا


def line():
    return np.asarray(Image.open(SOURCES / 'line.png').convert('L')).astype(np.float32) / 255


def gold():
    im = np.asarray(Image.open(SOURCES / 'gold.png').convert('RGBA')).astype(np.float32)
    al = im[..., 3] / 255
    # دەوروبەری هێڵەکان ڕەنگی نزیکترین شوێنیان وەردەگرن، تا ئەستوورکردن ڕەنگی هەبێت
    solid = al > .98
    _, near = cv2.distanceTransformWithLabels((~solid).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    first = np.zeros((near.max() + 1, 3), np.float32)
    first[near[solid]] = im[solid][:, :3]
    return np.where(solid[..., None], im[..., :3], first[near]), al


def mark(al):
    """تەنها قەڵا، چڵەکان، خاکەناز و گسکەکە: بێ بازنە، بێ ناو و بێ دوو گوڵەکەی تەنیشت ناوەکە"""
    n, lab, st, ce = cv2.connectedComponentsWithStats((al > .04).astype(np.uint8), connectivity=8)
    keep = np.zeros(n, bool)
    for i in range(1, n):
        (x, y, w, h, _), (cx, cy) = st[i], ce[i]
        tool = 396 < cx < 640 and y + h < 866 and cy < 865
        keep[i] = w < 900 and (cy < 760 or (cy < 786 and 225 < cx < 798) or tool)
    return np.where(keep[lab], al, 0).astype(np.float32)


def bold(al, close, grow):
    """بۆ قەبارەی بچووک: دەماری گەڵاکان پڕ دەکاتەوە و هێڵەکان ئەستوورتر دەکات"""
    e = lambda k: cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (k, k))
    al = cv2.morphologyEx(al, cv2.MORPH_CLOSE, e(close)) if close else al
    return cv2.dilate(al, e(grow)) if grow else al


def square(al, wide=.99):
    """چوارگۆشەیەک بە دەوری نیشانەکەدا، کە نیشانەکە [wide] ی پانییەکەی بێت"""
    ys, xs = np.nonzero(al > .5)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    half = max(x1 - x0, y1 - y0) / wide / 2
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    return cx - half, cy - half, cx + half, cy + half


def around(cx, cy, r):
    return cx + .5 - r, cy + .5 - r, cx + .5 + r, cy + .5 + r


def shrink(rgb, al, box, size):
    """بچووککردنەوە بە ڕەنگی لێدراو لە ڕوونی، تا لێوارەکان ڕەنگیان لێ نەیەت"""
    def one(ch):
        return np.asarray(Image.fromarray(ch.astype(np.float32), 'F').resize((size, size), Image.LANCZOS, box=box))

    rgb = np.broadcast_to(np.float32(rgb), (*al.shape, 3))
    a = np.clip(one(al), 0, 1)
    c = np.dstack([one(rgb[..., i] * al) for i in range(3)]) / np.maximum(a, 1e-3)[..., None]
    out = np.dstack([np.clip(c, 0, 255), a * 255]).round().astype(np.uint8)
    out[out[..., 3] < 3] = 0
    return Image.fromarray(out, 'RGBA')


def main():
    al, (gc, ga) = line(), gold()
    disc = around(RING[0], RING[1], RING[2] + 3)
    small, print_ = bold(mark(al), 7, 3), bold(al, 5, 3)

    def png(name, im):
        im.save(IMAGES / f'{name}.png', optimize=True)

    png('logo_yellow', shrink(YELLOW, small, square(small), 400))
    png('logo_white', shrink(WHITE, al, disc, 600))
    png('logo_paper', shrink(GREEN, print_, disc, 600))
    png('logo_paper_mark', shrink(GREEN, small, square(small), 400))
    png('logo_on_green', shrink(YELLOW, print_, disc, 600))
    png('logo_full', shrink(gc, bold(ga, 0, 3), disc, 600))

    # 3D
    a, _, r = cut()
    parts, *_ = pieces()
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    box = around(C, C, r + 2.75)
    inside = together({k: v for k, v in parts.items() if k != 'ring'})
    castle = together({k: v for k, v in parts.items() if k != 'ring' and not k.startswith('letter')})
    shrink(castle[..., :3], castle[..., 3], square(castle[..., 3]), 840).save(IMAGES / 'logo_gold.webp', quality=88, alpha_quality=92, method=6)
    shrink(a, np.clip(r + 1 - np.hypot(xx - C, yy - C), 0, 1), box, 600).save(
        IMAGES / 'splash_emblem.webp', quality=92, alpha_quality=95, method=6)
    faint = inside[..., 3] * np.clip(inside[..., :3].mean(-1) / 255 * 1.25, 0, 1)
    shrink((233, 217, 166), faint, box, 600).save(ROOT / 'web/icons/boot_emblem.webp', quality=70, alpha_quality=70, method=6)

    for f in [*sorted(IMAGES.glob('logo_*')), IMAGES / 'splash_emblem.webp', ROOT / 'web/icons/boot_emblem.webp']:
        print(f.name, Image.open(f).size, f.stat().st_size // 1024, 'KB')


if __name__ == '__main__':
    main()
