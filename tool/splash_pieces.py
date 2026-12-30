#!/usr/bin/env python3
"""پارچەکانی لۆگۆی زێڕینی 3D بۆ جوڵەی سپلاش جیا دەکاتەوە.

    python3 tool/splash_pieces.py

سەرچاوە: tool/logo/metal.jpg
دەردەچێت: assets/images/splash_pieces.webp و lib/widgets/splash_pieces.g.dart
لۆگۆ وەستاوەکان: tool/logo_assets.py — ئایکۆنەکان: tool/app_icons.py
پێویستە: numpy, opencv-python, pillow, scipy
"""
from pathlib import Path

import cv2
import numpy as np
from PIL import Image
from scipy.interpolate import splev, splprep

ROOT = Path(__file__).resolve().parent.parent
SOURCES = ROOT / 'tool/logo'
PAD = 16  # شوێنی سێبەر
C, SIZE = 511.5, 1024  # ناوەڕاستی بازنەکە و قەبارەی وێنەکە

CROSS = (511.6, 742.2)  # یەکتربڕینی دەسکی خاکەناز و گسکەکە
# ناوەڕاستی دەسک و چڵەکان، لە ئامرازەکەوە بۆ لووتکە (نزیکەیی: دواتر لەسەر وێنەکە وردتر دەکرێنەوە).
# چڵی چەپ لە دەسکی گسکەکەوە دەڕوێت و چڵی ڕاست لە دەسکی خاکەنازەکەوە؛ دوو چڵەکە وێنەی ئاوێنەی یەکترن
BRANCH = [(470, 714), (430, 696), (395, 686), (350, 670), (310, 652), (270, 625), (243, 598), (220, 567), (203, 535), (193, 500),
          (190, 465), (193, 430), (200, 395), (211, 355), (224, 320), (240, 292), (262, 262), (290, 230), (320, 200), (340, 184)]
GUIDE = {'L': [(535, 764), (520.4, 750.6), CROSS, *BRANCH],
         'R': [(464.4, 784.8), (499.8, 752.4), CROSS, *((2 * C - x, y) for x, y in BRANCH)]}
HANDLE = 46  # درێژیی دەسک دوای یەکتربڕینەکە کە لەگەڵ خاکەناز و گسکەکە دێت؛ لەوێوە چڵەکە دەست پێدەکات
# کێ لەسەر کێیە، لە خوارەوە بۆ سەرەوە (هەمان ڕیزی کێشان لە lib/widgets/splash_emblem.dart)
LAYERS = ['ring', 'keep', 'merlon', 'beams', 'tower', 'gate', 'leaf', 'stem', 'broom', 'shovel', 'letter']


def cut():
    """زێڕ و گەڵاکان لە سەوزی پشتەوە جیا دەکاتەوە.

    ← (وێنەکە، ڕوونی 0..1، نیوەتیرەی بازنەکە)
    """
    a = np.asarray(Image.open(SOURCES / 'metal.jpg').convert('RGB')).astype(np.float32)
    assert a.shape[:2] == (SIZE, SIZE), 'سنوورەکانی خوارەوە بۆ ئەم قەبارەیەن'
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    # سەوزی پشتەوە لە هەموو شوێنێک یەک نییە: لە شوێنە چۆڵەکانەوە دەخەمڵێنرێت (سووری زۆر کەمە)
    red = a[..., 0]
    empty = (cv2.dilate((red > 45).astype(np.uint8), np.ones((23, 23))) == 0).astype(np.float32)
    back = cv2.GaussianBlur(red * empty, (0, 0), 28) / np.maximum(cv2.GaussianBlur(empty, (0, 0), 28), 1e-4)
    al = np.clip((red - back - 18) / 55, 0, 1)
    away = np.hypot(xx - C, yy - C)
    r = float(away[(al > .5) & (away < 495)].max())
    al *= np.clip(r + 1.5 - away, 0, 1)
    return a, al, r


def branch_line(al, guide):
    """هێڵی ناوەڕاستی چڵێک و نیوەی ئەستووریی لە هەر خاڵێکدا"""
    soft = cv2.GaussianBlur(al, (0, 0), .7)
    p = np.array(guide, float)
    t = np.arange(-14, 14.01, .25)
    for k in range(4):
        d = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]
        tck, _ = splprep(p.T, u=d, s=0 if k == 0 else len(p) * .6, k=3)
        s = np.arange(0, d[-1], 3.)
        (x, y), (dx, dy) = splev(s, tck), splev(s, tck, der=1)
        n = np.hypot(dx, dy)
        nx, ny = -dy / n, dx / n
        found = []
        for i in range(len(s)):
            v = cv2.remap(soft, np.float32(x[i] + nx[i] * t)[:, None], np.float32(y[i] + ny[i] * t)[:, None], cv2.INTER_LINEAR).ravel() > .5
            on = np.nonzero(v)[0]
            if not len(on):
                continue
            lo = hi = int(on[np.abs(on - len(t) // 2).argmin()])
            while lo > 0 and v[lo - 1]:
                lo -= 1
            while hi < len(t) - 1 and v[hi + 1]:
                hi += 1
            wide = t[hi] - t[lo]
            if lo > 0 and hi < len(t) - 1 and 4 <= wide <= 17:  # لە لکانەکاندا (گەڵا، تاوەر) پانترە: پشتگوێ دەخرێت
                m = (t[lo] + t[hi]) / 2
                found.append((x[i] + nx[i] * m, y[i] + ny[i] * m, wide))
        found = np.array(found)
        usual = np.array([np.median(found[max(0, i - 12):i + 13, 2]) for i in range(len(found))])
        keep = np.abs(found[:, 2] - usual) < 1.4
        p, half = found[keep, :2], usual[keep] / 2
    # بەردەوامیی هێڵەکە تا یەکتربڕین و تا لکی کۆتایی
    ends = np.array([guide[0], guide[-1]], float)
    p, half = np.vstack([ends[:1], p, ends[1:]]), np.r_[half[0], half, half[-1]]
    d = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]
    tck, _ = splprep(p.T, u=d, s=len(p) * .5, k=3)
    s = np.arange(0, d[-1], 1.)
    return np.array(splev(s, tck)).T, np.interp(s, d, half)


def near(line, shape):
    """بۆ هەر پیکسڵێک: دووری لە هێڵەکە، ژمارەی نزیکترین خاڵی، و لای چەپ/ڕاستی (بە نیشانە)"""
    seed = np.ones(shape, np.uint8)
    at = np.round(line).astype(int)
    seed[at[:, 1], at[:, 0]] = 0
    _, lab = cv2.distanceTransformWithLabels(seed, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    lut = np.zeros(lab.max() + 1, int)
    lut[lab[at[:, 1], at[:, 0]]] = np.arange(len(line))
    i = lut[lab]
    yy, xx = np.mgrid[0:shape[0], 0:shape[1]].astype(np.float32)
    # دووریی ڕاست لە پارچەهێڵەکە، نەک تەنها لە خاڵەکە
    d = np.gradient(line, axis=0)
    d /= np.hypot(d[:, 0], d[:, 1])[:, None]
    px, py = xx - line[i, 0], yy - line[i, 1]
    side = px * -d[i, 1] + py * d[i, 0]
    along = px * d[i, 0] + py * d[i, 1]
    past = ((i == 0) & (along < 0)) | ((i == len(line) - 1) & (along > 0))
    return np.where(past, np.hypot(side, along), np.abs(side)), i, side


def blobs(m, connectivity=8):
    n, lab, st, ce = cv2.connectedComponentsWithStats(m.astype(np.uint8), connectivity=connectivity)
    return n, lab, st, ce


def split(a, al, r):
    """ناوی پارچە → ماسک، هێڵی چڵەکان، و گەڵاکان (شوێنی لکان، چەند لە درێژیی چڵەکە)"""
    yy, xx = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    away = np.hypot(xx - C, yy - C)
    on = al > .35
    name = {}
    _, lab, st, ce = blobs(on)
    name['ring'] = lab == lab[int(C - r + 9), int(C)]
    rest = on & ~name['ring']

    # 🌿⛏🧹 چڵ و دەسکەکان: هێڵێک بە ئەستووریی خۆی، بە کۆتایی خڕ
    lines, cover, edge = {}, {}, np.full(on.shape, 99, np.float32)  # edge: دووری لە لێواری چڵەکان
    for tag, tool in (('L', 'broom'), ('R', 'shovel')):
        line, half = branch_line(al, GUIDE[tag])
        x = int(np.hypot(*(line - CROSS).T).argmin())
        lines[tag] = line, half, x
        for nm, u, v in (('stem' + tag, x + HANDLE - 9, len(line)), (tool, 0, x + HANDLE)):
            dist, i, _ = near(line[u:v], al.shape)
            over = dist - half[u:v][i]
            # لەو شوێنانەی شتێکی تری پێوە بەستراوە بە تەنگی دەبڕدرێت، تا پاشماوەی ئەوی پێوە نەمێنێت
            beside = cv2.dilate((rest & (over > 1.7) & (over < 7)).astype(np.uint8), np.ones((5, 5))) > 0
            cover[nm] = np.clip(np.where(beside, .8, 2.2) - over, 0, 1).astype(np.float32)
            edge = np.minimum(edge, np.where(dist < 60, over, 99))
    # سەری خاکەناز و گسکەکە: خوارەوەی یەکتربڕینەکە
    crossing = np.hypot(xx - CROSS[0], yy - CROSS[1]) < 24
    for nm, side, box in (('shovel', xx < 513, (395, 530, 852)), ('broom', xx >= 513, (508, 642, 866))):
        _, lab, st, _ = blobs(rest & (yy > 748) & (away < r - 24) & side)
        head = [i for i in range(1, len(st)) if st[i, 0] > box[0] and st[i, 0] + st[i, 2] < box[1] and st[i, 1] + st[i, 3] < box[2]]
        head = np.isin(lab, head) & ~crossing
        cover[nm] = np.maximum(cover[nm], cv2.dilate(head.astype(np.uint8), np.ones((7, 7))) * (~crossing) * (yy > 752))
    drawn = np.maximum.reduce(list(cover.values()))
    free = rest & (drawn < .5)
    # هێڵە باریکەکانی لێواری چڵەکان نە گەڵان و نە دیوار
    thin = cv2.morphologyEx(free.astype(np.uint8), cv2.MORPH_OPEN, np.ones((3, 3))) == 0
    free &= ~(thin & (edge < 5))

    # 🌿 گەڵا: لەوێدا سەوز لە سوور زیاترە (زێڕ بە پێچەوانەوە)
    green = rest & (cv2.GaussianBlur(a[..., 1] - a[..., 0], (0, 0), 1.) > 0) & (away < r - 24)
    _, lab, st, ce = blobs(green, 4)
    bodies = [i for i in range(1, len(st)) if st[i, 4] > 900]
    assert len(bodies) == 28, ('١٤ گەڵا لە هەر لایەک', len(bodies))
    leaves = {}
    body = np.zeros(on.shape, np.int32)
    for k, i in enumerate(bodies, 1):
        whole = cv2.morphologyEx((lab == i).astype(np.uint8), cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (13, 13)))
        body[(whole > 0) & free & (body == 0)] = k
    # کلکی گەڵاکان: ئەوەی لە نێوان گەڵا و چڵەکەدا ماوەتەوە
    n, lab, st, _ = blobs(free & (body == 0) & (yy < 760))
    grown = {k: cv2.dilate((body == k).astype(np.uint8), np.ones((3, 3))) > 0 for k in range(1, 29)}
    for j in range(1, n):
        if st[j, 4] > 700:
            continue
        m = lab == j
        touch = [k for k in grown if (grown[k] & m).any()]
        if len(touch) == 1:
            body[m] = touch[0]
        elif len(touch) > 1:  # دوو کلک پێکەوە: هەر پیکسڵێک بۆ نزیکترین گەڵا
            ds = np.stack([cv2.distanceTransform((body != k).astype(np.uint8), cv2.DIST_L2, 5) for k in touch])
            body[m] = np.array(touch)[ds.argmin(0)][m]
    for tag in 'LR':
        line, _, x = lines[tag]
        line = line[x + HANDLE:]
        mine = []
        for k in range(1, 29):
            m = body == k
            if (ce[bodies[k - 1]][0] < C) != (tag == 'L'):
                continue
            ys, xs = np.nonzero(m)
            d = np.hypot(xs[:, None] - line[None, ::3, 0], ys[:, None] - line[None, ::3, 1])
            at = int(np.unravel_index(d.argmin(), d.shape)[1]) * 3
            mine.append((at / (len(line) - 1), k, line[at]))
        for k_, (u, k, p) in enumerate(sorted(mine, key=lambda v: v[0])):
            name[f'leaf{tag}{k_}'] = body == k
            leaves[f'leaf{tag}{k_}'] = (p[0] - C, p[1] - C, u)

    # 🏰 قەڵا
    castle = free & (body == 0) & (yy < 760) & (xx > 185) & (xx < 838)
    lo, hi = 315.5, 703.5  # لێواری ناوەوەی دوو تاوەرەکە
    name['towerL'], name['towerR'] = castle & (xx < lo), castle & (xx > hi)
    mid = castle & (xx >= lo) & (xx <= hi)
    tops = np.array([339, 388, 438, 485, 534, 581.5, 631, 680], np.float32)  # هەشت کەوانەکەی سەر دیوار
    k = np.abs(xx[..., None] - tops).argmin(-1)
    rim = 450.5 - 29 * np.sqrt(np.clip(1 - ((xx - tops[k]) / 25) ** 2, 0, 1))
    name['keep'] = mid & (yy < rim)
    name['beams'] = mid & (yy >= 450.5) & (yy < 500)
    for i in range(8):
        name[f'merlon{i}'] = mid & (yy >= rim) & (yy < 450.5) & (k == i)
    _, lab, st, _ = blobs(mid & (yy >= 500))
    gates = sorted((i for i in range(1, len(st)) if st[i, 4] > 1500), key=lambda i: st[i, 1])
    assert len(gates) == 2, ('دوو کەوانەی دەروازە', len(gates))
    name['gateOut'], name['gateIn'] = lab == gates[0], lab == gates[1]

    # ✍️ ناوەکە: پیتە لکاوەکان پێکەوە، لە ڕاستەوە بۆ چەپ
    text = free & (yy > 760) & (away < r - 24)
    _, lab, st, ce = blobs(text)
    groups = [[(784, 840), (754, 802)], [(691, 875), (709, 839), (671, 839), (762, 875)], [(595, 908), (615, 943)], [(558, 934)],
              [(503, 931), (521, 886), (490, 893), (519, 952)], [(440, 926)], [(353, 882)], [(294, 849)], [(246, 843)]]
    own = {g: [] for g in range(len(groups))}
    for j in range(1, len(st)):
        if st[j, 4] > 20:
            own[min(own, key=lambda g: min(np.hypot(ce[j][0] - x, ce[j][1] - y) for x, y in groups[g]))].append(j)
    assert [len(v) for v in own.values()] == [2, 4, 2, 1, 4, 1, 1, 1, 1], ('پیتەکان', own)
    for g, ids in own.items():
        name[f'letter{g}'] = np.isin(lab, ids)

    # پەڵە بچووکەکان دواتر دەدرێن بە نزیکترین پارچە، یان لادەچن
    for nm, m in name.items():
        _, lab, st, _ = blobs(m)
        name[nm] = m & (st[lab, 4] > 40)

    total = np.sum(list(name.values()), 0)
    assert total.max() == 1, ('دوو پارچە یەکیان بڕیوە', [k for k, v in name.items() if (v & (total > 1)).any()])
    lost = blobs(free & (total == 0))
    print('pieces', len(name) + len(cover), 'missing', [tuple(int(v) for v in s) for s in lost[2][1:] if s[4] > 40])
    return name, cover, lines, leaves, edge


def hidden_handle(col, al, line, half, x):
    """ئەو بەشەی دەسکی گسکەکە کە لەژێر دەسکی خاکەنازەکەدایە: لە هەردوو لاوە بەردەوام دەکرێت"""
    lo, hi = x - 17, x + 16  # نزیکترین شوێنی خاوێن لە هەردوو لای یەکتربڕینەکە
    dist, i, side = near(line[lo:hi + 1], al.shape)
    n = np.gradient(line, axis=0)
    n = np.float32(np.c_[-n[:, 1], n[:, 0]] / np.hypot(n[:, 0], n[:, 1])[:, None])
    v = side / half[lo:hi + 1][i]  # شوێن بە پانیی دەسکەکەدا: 1± لێوارەکانە
    w = (i / (hi - lo)).astype(np.float32)[..., None]
    here = np.dstack([col, al]).astype(np.float32)
    ends = [cv2.remap(here, np.float32(line[j, 0] + n[j, 0] * v * half[j]), np.float32(line[j, 1] + n[j, 1] * v * half[j]), cv2.INTER_LINEAR)
            for j in (lo, hi)]
    patch = ends[0] * (1 - w) + ends[1] * w
    mine = (dist < half[x] + 4) & (i > 0) & (i < hi - lo)
    return mine, patch[..., :3], patch[..., 3]


def sprites(a, al, name, cover, lines, edge):
    """پارچە → وێنەی خۆی (RGBA) و سێبەرەکەی، لەگەڵ شوێنی لە لۆگۆکەدا"""
    names = list(name)
    idx = np.zeros(al.shape, np.int32)
    for i, nm in enumerate(names):
        idx[name[nm]] = i + 1
    # هەر پیکسڵێکی لێوار دەدرێت بە نزیکترین پارچە
    drawn = np.maximum.reduce(list(cover.values()))
    dist, lab = cv2.distanceTransformWithLabels((idx == 0).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    lut = np.zeros(lab.max() + 1, np.int32)
    lut[lab[idx > 0]] = idx[idx > 0]
    idx = np.where((dist <= np.where(edge < 5, 1.5, 3.5)) & (drawn == 0), lut[lab], idx)
    al = np.where((idx > 0) | (drawn > 0), al, 0).astype(np.float32)

    # ڕەنگی خۆی، بێ سەوزی پشتەوە لە لێوارەکاندا
    back = np.median(a[(al == 0) & (cv2.dilate((al > 0).astype(np.uint8), np.ones((25, 25))) == 0)], 0)
    clean = np.clip((a - (1 - al[..., None]) * back) / np.maximum(al[..., None], 1e-3), 0, 255)
    full = al > .97
    _, lab = cv2.distanceTransformWithLabels((~full).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    first = np.zeros((lab.max() + 1, 3), np.float32)
    first[lab[full]] = a[full]
    k = np.clip((al - .15) / .35, 0, 1)[..., None]
    col = (k * clean + (1 - k) * first[lab]).astype(np.float32)

    # لە لکانەکاندا ئەوەی ژێرەوە ٤ پیکسڵ دەچێتە ژێر ئەوەی سەرەوە و بڕینەکان نەرمن:
    # نە درز دەکەوێت و نە لێواری زبر دەردەکەوێت
    layer = {nm: next(i for i, v in enumerate(LAYERS) if nm.startswith(v)) for nm in [*names, *cover]}
    rank = np.where(drawn > 0, layer['stemL'], np.array([-1] + [layer[nm] for nm in names])[idx])
    yy = np.mgrid[0:SIZE, 0:SIZE][0]
    upright, flat = np.ones((9, 1), np.uint8), np.ones((1, 9), np.uint8)
    alphas = {}
    for i, nm in enumerate(names):
        own = (idx == i + 1).astype(np.uint8)
        if nm.startswith('leaf'):
            more = cv2.dilate(own, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9)))
        elif nm == 'beams':
            more = cv2.dilate(own, flat)
        elif nm.startswith('tower'):
            more = np.where(yy > 500, cv2.dilate(own, upright), cv2.dilate(own, flat))
        else:
            more = cv2.dilate(own, upright)
        mine = (own > 0) | ((more > 0) & (rank > layer[nm]))
        others = ((idx > 0) | (drawn > 0)) & ~mine
        side = np.clip(1.3 - 1.6 * cv2.GaussianBlur(others.astype(np.float32), (0, 0), .8), 0, 1)
        alphas[nm] = np.where(mine, al * side, 0).astype(np.float32)
    for nm, v in cover.items():
        alphas[nm] = al * v
    names += list(cover)
    colors = {}
    hole, hcol, hal = hidden_handle(col, al, *lines['L'])
    colors['broom'] = np.where(hole[..., None], hcol, col)
    alphas['broom'] = np.where(hole, hal, alphas['broom']).astype(np.float32)

    # سێبەری نەرم: کۆی هەمووی دابەش دەکرێت، تا لە لکانەکاندا دوو هێندە تاریک نەبێت
    move = np.float32([[1, 0, 2], [0, 1, 5]])
    soft = {nm: cv2.GaussianBlur(cv2.warpAffine(v, move, (SIZE, SIZE)), (0, 0), 4) for nm, v in alphas.items()}
    whole = cv2.GaussianBlur(cv2.warpAffine(al, move, (SIZE, SIZE)), (0, 0), 4)
    share = whole / np.maximum(sum(soft.values()), 1e-4)

    out = {}
    for nm in names:
        pa, pc = alphas[nm], colors.get(nm, col)
        shade = soft[nm] * np.minimum(share, 1) * .55 * np.where(pa > 0, 1, 1 - al)  # نەکەوێتە سەر دراوسێکانی
        oa = pa + shade * (1 - pa)
        big = np.zeros((SIZE + 2 * PAD, SIZE + 2 * PAD, 4), np.float32)
        big[PAD:-PAD, PAD:-PAD, :3] = pc * (pa / np.maximum(oa, 1e-4))[..., None]
        big[PAD:-PAD, PAD:-PAD, 3] = oa
        ys, xs = np.nonzero(big[..., 3] > .012)
        x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
        out[nm] = (big[y0:y1, x0:x1], x0 - PAD - C, y0 - PAD - C)
    return out


def together(parts):
    """پارچەکان لە یەک وێنەی شەفافدا، بە ڕیزی کێشانیان"""
    out = np.zeros((SIZE, SIZE, 4), np.float32)
    for nm in order(parts):
        im, dx, dy = parts[nm]
        x, y = round(dx + C), round(dy + C)
        cut_ = [max(0, -y), max(0, -x), min(im.shape[0], SIZE - y), min(im.shape[1], SIZE - x)]
        im = im[cut_[0]:cut_[2], cut_[1]:cut_[3]]
        to = out[y + cut_[0]:y + cut_[2], x + cut_[1]:x + cut_[3]]
        a, b = im[..., 3:], to[..., 3:].copy()
        both = a + b * (1 - a)
        to[..., :3] = (im[..., :3] * a + to[..., :3] * b * (1 - a)) / np.maximum(both, 1e-4)
        to[..., 3:] = both
    return out


def order(names):
    return sorted(names, key=lambda q: next(i for i, v in enumerate(LAYERS) if q.startswith(v)))


def arch(mask):
    """هێڵی چەپی دەروازەیەک لە خوارەوە بۆ سەرەوە (بۆ خاڵە ڕووناکەکان)"""
    rows = np.nonzero(mask.any(1))[0]
    out = []
    for y in np.linspace(rows.max() - 4, rows.min() + 5, 14):
        xs = np.nonzero(mask[int(y)])[0]
        left = xs[xs <= C]
        seg = left[left < left.min() + 13]
        out.append((float(seg.mean() - C), float(y - C)))
    return out


def pieces():
    a, al, r = cut()
    name, cover, lines, leaves, edge = split(a, al, r)
    return sprites(a, al, name, cover, lines, edge), name, lines, leaves, r


def main():
    parts, name, lines, leaves, r = pieces()

    # هەموویان لە یەک وێنەدا
    wide, x, y, row, at = 1024, 0, 0, 0, {}
    for nm in sorted(parts, key=lambda q: -parts[q][0].shape[0]):
        h, w = parts[nm][0].shape[:2]
        if x + w > wide:
            x, y, row = 0, y + row + 2, 0
        at[nm] = (x, y)
        x, row = x + w + 2, max(row, h)
    sheet = np.zeros((y + row, wide, 4), np.float32)
    for nm, (sx, sy) in at.items():
        im = parts[nm][0]
        sheet[sy:sy + im.shape[0], sx:sx + im.shape[1]] = im
    o = np.dstack([np.clip(np.round(sheet[..., :3]), 0, 255), np.clip(np.round(sheet[..., 3] * 255), 0, 255)]).astype(np.uint8)
    o[o[..., 3] == 0] = 0
    f = ROOT / 'assets/images/splash_pieces.webp'
    Image.fromarray(o, 'RGBA').save(f, quality=88, alpha_quality=92, method=6)
    print(f.name, o.shape, f.stat().st_size // 1024, 'KB')

    num = lambda v: f'{v:.1f}'
    pts = lambda ps: ', '.join(f'({num(px)}, {num(py)})' for px, py in ps)
    out = ['// پارچەکانی لۆگۆ بۆ جوڵەی سپلاش. بە دەست مەیگۆڕە: tool/splash_pieces.py دروستی دەکات.', '',
           '/// نیوەتیرەی لۆگۆکە بە پیکسڵی وێنەکە', f'const double splashRadius = {r:.2f};', '',
           '/// ناو ← (چەپ و سەرەوەی پارچەکە لە وێنەکەدا، پانی، بەرزی، شوێنی لە لۆگۆکەدا بەپێی ناوەڕاست)',
           '/// ڕیزیان ڕیزی کێشانە: یەکەم لە ژێرەوەیە',
           'const Map<String, (double, double, double, double, double, double)> splashPieces = {']
    for nm in order(parts):
        im, dx, dy = parts[nm]
        out.append(f"  '{nm}': ({at[nm][0]}, {at[nm][1]}, {im.shape[1]}, {im.shape[0]}, {num(dx)}, {num(dy)}),")
    out += ['};', '', '/// گەڵا ← (ئەو خاڵەی بە چڵەکەوە بەستراوە، چەند لە درێژیی چڵەکە: 0 لای دەسکەکە، 1 لووتکە)',
            'const Map<String, (double, double, double)> splashLeaves = {']
    out += [f"  '{nm}': ({num(px)}, {num(py)}, {u:.3f})," for nm, (px, py, u) in leaves.items()]
    out += ['};', '']
    for var, text, ps in (
            ('splashStemL', 'ناوەڕاستی چڵی چەپ، لە دەسکی گسکەکەوە بۆ لووتکە', None), ('splashStemR', 'ناوەڕاستی چڵی ڕاست، لە دەسکی خاکەنازەکەوە بۆ لووتکە', None),
            ('splashGateOut', 'هێڵی چەپی دەروازەی دەرەوە، لە خوارەوە بۆ سەرەوە', arch(name['gateOut'])),
            ('splashGateIn', 'هێڵی چەپی دەروازەی ناوەوە، لە خوارەوە بۆ سەرەوە', arch(name['gateIn']))):
        if ps is None:
            line, _, x = lines[var[-1]]
            ps = (line - C)[np.linspace(x + HANDLE, len(line) - 1, 25).round().astype(int)]
        out += [f'/// {text}', f'const List<(double, double)> {var} = [{pts(ps)}];', '']
    (ROOT / 'lib/widgets/splash_pieces.g.dart').write_text('\n'.join(out).rstrip() + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
