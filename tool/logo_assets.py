#!/usr/bin/env python3
"""لۆگۆ وەستاوەکانی ئەپ و PDF لە سەرچاوەکانی tool/logo ـەوە دروست دەکات.

    python3 tool/logo_assets.py

سەرچاوەکان (هەموویان هەمان نەخشەن):
    tool/logo/metal.png   زێڕینی 3D، شەفاف (پارچەکانی سپلاش و نیشانەی چوونەژوورەوە)
    tool/logo/medal.jpg   هەمان وێنە لەسەر سەوز، 1600x1600 (مەدالیا)
    tool/logo/gold.png    زێڕین بە گەڵای سەوز، تەخت، شەفاف
    tool/logo/line.png    شێوەی لۆگۆ یەک‌ڕەنگەکان، بە ناو و بازنەوە: چەندی سپییە = ڕوونییەکەی
    tool/logo/mark.png    هەمان شێوە، تەنها نیشانەکە: بێ ناو و بێ بازنە
    tool/logo/white.jpg   سپیی 3D لەسەر سەوز (ئایکۆنەکان: tool/app_icons.py)

دەردەچێت:
  شاشەکان
    assets/images/logo_gold.webp        نیشانەی 3D بێ ناو و بێ بازنە (چوونەژوورەوە)
    assets/images/logo_yellow.png       نیشانەی زەرد: لە قەبارەی بچووکدا لەسەر سەوز لە هەمووان ڕوونترە (سەرپەڕەکان)
    assets/images/logo_white.png        سپی، بە ناو و بازنەوە (نیشانەی ئاوی)
    assets/images/splash_emblem.webp    مەدالیای 3D، سەوزی پشتەوەی تێدایە (بازنەی «لە کاردام»، و سپلاش ئەگەر جوڵەکە نەبێت)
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

from splash_pieces import C, ROOT, SIZE, SOURCES, pieces, together

IMAGES = ROOT / 'assets/images'
YELLOW, GREEN, GOLD, WHITE = (225, 164, 1), (49, 126, 52), (210, 171, 53), (255, 255, 255)


def shape(name):
    """شێوەی لۆگۆیەکی یەک‌ڕەنگ (0..1)"""
    return np.asarray(Image.open(SOURCES / f'{name}.png').convert('L')).astype(np.float32) / 255


def gold():
    """← (ڕەنگەکان: زێڕ یان گەڵا، یەک‌دەست؛ ڕوونی)"""
    im = np.asarray(Image.open(SOURCES / 'gold.png').convert('RGBA')).astype(np.float32)
    al = im[..., 3] / 255
    # دەوروبەری هێڵەکان ڕەنگی نزیکترین شوێنیان وەردەگرن، تا ئەستوورکردن ڕەنگی هەبێت
    solid = al > .98
    _, near = cv2.distanceTransformWithLabels((~solid).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    red = np.zeros(near.max() + 1, np.float32)
    red[near[solid]] = im[solid][:, 0]
    au = np.clip((red[near] - GREEN[0]) / (GOLD[0] - GREEN[0]), 0, 1)[..., None]
    return np.float32(GOLD) * au + np.float32(GREEN) * (1 - au), al


def bold(al, grow):
    """هێڵەکان [grow] پیکسڵ ئەستوورتر دەکات: بۆ قەبارەی بچووک و چاپ"""
    return cv2.dilate(al, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (grow, grow)))


def square(al, wide=.99):
    """چوارگۆشەیەک بە دەوری نیشانەکەدا، کە نیشانەکە [wide] ی پانییەکەی بێت"""
    ys, xs = np.nonzero(al > .5)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    half = max(x1 - x0, y1 - y0) / wide / 2
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    return cx - half, cy - half, cx + half, cy + half


def around(r, scale=1.):
    """چوارگۆشەی بازنەیەک بە نیوەتیرەی [r]؛ [scale]: وێنەکە چەند هێندەی سەرچاوە 1024 ـییەکانە"""
    return tuple((C + .5 + d) * scale for d in (-r, -r, r, r))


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
    parts, _, _, _, r = pieces()
    line, small, print_, (gc, ga) = shape('line'), bold(shape('mark'), 5), bold(shape('line'), 3), gold()
    disc = around(r + 2.75)

    def png(name, im):
        im.save(IMAGES / f'{name}.png', optimize=True)

    png('logo_yellow', shrink(YELLOW, small, square(small), 400))
    png('logo_white', shrink(WHITE, line, disc, 600))
    png('logo_paper', shrink(GREEN, print_, disc, 600))
    png('logo_paper_mark', shrink(GREEN, small, square(small), 400))
    png('logo_on_green', shrink(YELLOW, print_, disc, 600))
    png('logo_full', shrink(gc, bold(ga, 3), disc, 600))

    # 3D
    castle = together({k: v for k, v in parts.items() if k != 'ring' and not k.startswith('letter')})
    shrink(castle[..., :3], castle[..., 3], square(castle[..., 3]), 840).save(IMAGES / 'logo_gold.webp', quality=88, alpha_quality=92, method=6)

    # لێواری دەرەوە لە بازنەی وێنە شەفافەکەوە دێت، تا سەوزی دەوروبەری نەکەوێتە سەری
    medal = Image.open(SOURCES / 'medal.jpg').convert('RGB')
    k = medal.width / SIZE
    ring = Image.open(SOURCES / 'metal.png').getchannel('A').resize(medal.size, Image.BICUBIC)
    yy, xx = np.mgrid[0:medal.height, 0:medal.width].astype(np.float32)
    inside = np.hypot(xx + .5 - (C + .5) * k, yy + .5 - (C + .5) * k) < (r - 9) * k
    shrink(np.asarray(medal), np.where(inside, 1, np.float32(ring) / 255), around(r + 2.75, k), 660).save(
        IMAGES / 'splash_emblem.webp', quality=90, alpha_quality=95, method=6)

    body = together({k: v for k, v in parts.items() if k != 'ring'})
    faint = body[..., 3] * np.clip(body[..., :3].mean(-1) / 255 * 1.25, 0, 1)
    shrink((233, 217, 166), faint, disc, 600).save(ROOT / 'web/icons/boot_emblem.webp', quality=70, alpha_quality=70, method=6)

    for f in [*sorted(IMAGES.glob('logo_*')), IMAGES / 'splash_emblem.webp', ROOT / 'web/icons/boot_emblem.webp']:
        print(f.name, Image.open(f).size, f.stat().st_size // 1024, 'KB')


if __name__ == '__main__':
    main()
