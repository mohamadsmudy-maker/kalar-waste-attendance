#!/usr/bin/env python3
"""پارچەکانی لۆگۆی زێڕین (گەڵاکانی سەوزی زەیتوونی) بۆ جوڵەی سپلاش جیا دەکاتەوە.

    python3 tool/splash_pieces.py <وێنەی لۆگۆی زێڕین لەسەر سەوز، 944x931>

دەردەچێت: assets/images/splash_pieces.webp و lib/widgets/splash_pieces.g.dart
لۆگۆ وەستاوەکان (سەرپەڕە، PDF، وێب): tool/logo_assets.py بە هەمان وێنە
پێویستە: numpy, opencv-python, pillow
"""
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
PAD = 16  # شوێنی سێبەر


def cut(src):
    """هێڵەکان لە سەوزی پشتەوە جیا دەکاتەوە.

    ← (وێنەکە، ڕوونی 0..1، ڕەنگی بێ پشتەوە، ماسکی گەڵا سەوزەکان، ناوەڕاستی x، ناوەڕاستی y، نیوەتیرە)
    """
    a = np.array(Image.open(src).convert('RGB')).astype(np.float32)
    assert a.shape[:2] == (931, 944), 'سنوورەکانی خوارەوە بۆ ئەم قەبارەیەن'
    al = np.clip((a[..., 0] - 50) / 115, 0, 1)
    ys, xs = np.nonzero(al > .5)
    cx, cy = (xs.min() + xs.max()) / 2, (ys.min() + ys.max()) / 2
    r = np.hypot(xs - cx, ys - cy).max()
    h, w = al.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    away = np.hypot(xx - cx, yy - cy)
    # سەوزی پشتەوە: دوور لە هێڵ و سێبەرەکان
    empty = cv2.erode((al < .05).astype(np.uint8), np.ones((25, 25))) > 0
    bg = np.median(a[empty & (away < r - 30)], 0)
    al *= np.clip(r + 2.5 - away, 0, 1)
    # گەڵا یان زێڕ؟ لە گەڵادا سەوز لە سوور زیاترە؛ لێوارەکان وەک نزیکترین شوێنی پڕ
    full = al > .95
    green = full & (cv2.GaussianBlur(a[..., 1] - a[..., 0], (0, 0), 1.2) > 0)
    _, near = cv2.distanceTransformWithLabels((~full).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)

    def spread(m):
        lut = np.zeros(near.max() + 1, bool)
        lut[near[full]] = m[full]
        return lut[near]

    # بریقەی لێواری زێڕەکەش کەمێک سەوزە: تەنها دوو چڵەکە گەڵان
    _, gl, gs, _ = cv2.connectedComponentsWithStats((spread(green) & (al > .35)).astype(np.uint8), connectivity=8)
    green &= (gl > 0) & (gs[gl, 4] > 5000)
    leaf = spread(green)
    # ڕەنگی خۆی بێ سەوزی پشتەوە
    un = (a - (1 - al[..., None]) * bg) / np.maximum(al[..., None], 1e-3)
    ref = np.broadcast_to(np.median(a[full & ~green], 0), a.shape).copy()
    if green.any():
        ref[leaf] = np.median(a[green], 0)
    k = np.clip((al - .15) / .35, 0, 1)[..., None]
    col = np.clip(k * un + (1 - k) * ref, 0, 255)
    return a, al, col, leaf, cx, cy, r


def main(src):
    _, al, col, _, cx, cy, r = cut(src)
    h, w = al.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)

    n, lab, st, ce = cv2.connectedComponentsWithStats((al > .35).astype(np.uint8), connectivity=8)
    big = [i for i in range(1, n) if st[i, 4] > 25]
    owner = np.where(np.isin(lab, big), lab, 0)

    def comp(x, y):
        """ئەو پارچەیەی کە لە نزیکترین شوێنی ئەم خاڵەیە"""
        d = np.where(owner > 0, np.hypot(xx - x, yy - y), 1e9)
        return owner.flat[int(d.argmin())]

    ring, main_, gate1, gate2 = comp(cx, cy - r + 5), comp(150, 345), comp(468, 460), comp(468, 497)
    tools, laurel_l, laurel_r = comp(530, 640), comp(380, 730), comp(560, 730)
    name = {}  # ناوی پارچە → ماسک

    m = owner == main_
    slit = lambda x0, x1, y0, y1: np.isin(owner, [i for i in big if x0 < ce[i][0] < x1 and y0 < ce[i][1] < y1 and st[i, 4] < 600])
    name['towerL'] = (m & (xx < 293.5)) | slit(100, 290, 370, 430)
    name['towerR'] = (m & (xx > 640.5)) | slit(645, 830, 370, 430)
    mid = m & (xx >= 293.5) & (xx <= 640.5)
    keep = mid & ((yy < 372) | ((yy < 379) & (xx > 346) & (xx < 588)))
    name['keep'] = keep | slit(330, 610, 235, 290)
    beam = 401
    name['beams'] = mid & (yy >= beam)
    cuts = [293] + [int(round(v / 1.6)) for v in (538, 608, 677, 747, 817, 886, 956)] + [641]
    for i in range(8):
        name[f'merlon{i}'] = mid & ~keep & (yy < beam) & (xx >= cuts[i]) & (xx < cuts[i + 1])
    name['gateOut'], name['gateIn'] = owner == gate1, owner == gate2

    # خاکەناز و گسک: دەسکی گسکەکە لای سەرەوەی چەپی دەسکی خاکەنازە
    p, q = np.array([530., 637.]), np.array([425., 775.])
    d = (q - p) / np.linalg.norm(q - p)
    side = (xx - p[0]) * d[1] - (yy - p[1]) * d[0]
    side *= np.sign((409 - p[0]) * d[1] - (640 - p[1]) * d[0])  # لای گسکەکە = +
    t = owner == tools
    _, sl, ss, _ = cv2.connectedComponentsWithStats((t & (side > 7) & (yy < 716)).astype(np.uint8))
    stub = sl == 1 + int(ss[1:, 4].argmax())
    name['shovel'] = t & ~stub
    name['broom'] = stub | np.isin(owner, [i for i in big if 465 < ce[i][0] < 600 and 715 < ce[i][1] < 860 and i not in (tools, laurel_l, laurel_r, ring)])

    # گەڵاکان
    leaves = []
    for tag, comp_id in (('L', laurel_l), ('R', laurel_r)):
        lm = owner == comp_id
        # هێڵی ناوەڕاستی گەڵا کونێکە: پڕی بکەرەوە (نەک گەڵای دراوسێ پێکەوە بلکێنیت)
        _, hl, hs, _ = cv2.connectedComponentsWithStats((~lm).astype(np.uint8), connectivity=4)
        full = (lm | (hs[hl, 4] < 900)).astype(np.uint8)
        full = cv2.morphologyEx(full, cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8))
        body = cv2.morphologyEx(full, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (15, 15)))
        nb, bl, bs, bc = cv2.connectedComponentsWithStats(body)
        ids = [i for i in range(1, nb) if bs[i, 4] > 500]
        rest = (full > 0) & ~np.isin(bl, ids)
        nr, rl, rs, _ = cv2.connectedComponentsWithStats(rest.astype(np.uint8), connectivity=8)
        dil = {i: cv2.dilate((bl == i).astype(np.uint8), np.ones((3, 3))) > 0 for i in ids}
        own = np.where(np.isin(bl, ids), bl, 0)
        for j in range(1, nr):
            rj = rl == j
            touch = [i for i in ids if (dil[i] & rj).any()]
            if len(touch) == 1 and rs[j, 4] < 400:
                own[rj] = touch[0]
        stem = (full > 0) & (own == 0)
        name['stem' + tag] = stem & lm
        base = np.array([424., 736.]) if tag == 'L' else np.array([516., 736.])
        sy, sx = np.nonzero(stem)
        order = []
        for i in ids:
            iy, ix = np.nonzero(own == i)
            dd = np.hypot(sx[:, None] - ix[None, ::7], sy[:, None] - iy[None, ::7])
            s = int(dd.min(1).argmin())
            order.append((float(np.hypot(sx[s] - base[0], sy[s] - base[1])), i, (float(sx[s]), float(sy[s]))))
        for k_, (dist, i, an) in enumerate(sorted(order)):
            nm = f'leaf{tag}{k_}'
            name[nm] = (own == i) & lm
            leaves.append((nm, an, dist))
        assert len(ids) == 12, (tag, len(ids), '٩ گەڵا و ٣ زەیتوون')

    # پیتەکان لە ڕاستەوە بۆ چەپ
    letters = [[(705, 243), (743, 213), (730, 215), (741, 226)], [(655, 180), (669, 137), (692, 175), (675, 230)],
               [(562, 130), (558, 164), (570, 169), (561, 176)], [(526, 146)], [(480, 133), (504, 95), (469, 100), (493, 154)],
               [(444, 113)], [(396, 146), (417, 98)], [(299, 158)], [(243, 195)], [(233, 240)]]
    used = set()
    for i, pts in enumerate(letters):
        ids = {comp(*pt) for pt in pts}
        assert not (ids & used), (i, ids & used)
        used |= ids
        name[f'letter{i}'] = np.isin(owner, list(ids))
    name['ring'] = owner == ring

    total = np.zeros((h, w), int)
    for v in name.values():
        total += v
    assert total.max() == 1, 'دوو پارچە یەکیان بڕیوە'
    print('pieces', len(name), 'missing px', int(((owner > 0) & (total == 0)).sum()))

    # هەر پیکسڵێکی لێوار دەدرێت بە نزیکترین پارچە
    names = list(name)
    idx = np.zeros((h, w), np.int32)
    for i, nm in enumerate(names):
        idx[name[nm]] = i + 1
    dist, near = cv2.distanceTransformWithLabels((idx == 0).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    lut = np.zeros(near.max() + 1, np.int32)
    lut[near[idx > 0]] = idx[idx > 0]
    idx = np.where(dist <= 3.5, lut[near], 0)

    sprites = {}
    for i, nm in enumerate(names):
        pa = np.where(idx == i + 1, al, 0).astype(np.float32)
        pc = col.copy()
        if nm == 'broom':  # ئەو بەشەی دەسک کە لەژێر خاکەنازەکەدایە
            u = np.array([1, 1.29]) / np.hypot(1, 1.29)
            # تەنها خودی دەسکەکە: ٨ پیکسڵ لە هەردوو لای هێڵی ناوەڕاستی
            by_, bx_ = np.nonzero(stub & (yy < 690))
            mx, my = float(bx_.mean()), float(by_.mean())
            on = np.abs((xx - mx) * u[1] - (yy - my) * u[0]) < 8
            for s in range(4, 26, 2):
                M = np.float32([[1, 0, u[0] * s], [0, 1, u[1] * s]])
                src_a = cv2.warpAffine(np.where((idx == i + 1) & (yy < 700) & on, al, 0).astype(np.float32), M, (w, h))
                src_c = cv2.warpAffine(col.astype(np.float32), M, (w, h))
                put = (src_a > pa) & (yy < 727)
                pc[put], pa[put] = src_c[put], src_a[put]
        sh = cv2.GaussianBlur(cv2.warpAffine(pa, np.float32([[1, 0, 2], [0, 1, 5]]), (w, h)), (0, 0), 4) * .55
        big_ = np.zeros((h + 2 * PAD, w + 2 * PAD, 4), np.float32)
        oa = pa + sh * (1 - pa)
        big_[PAD:-PAD, PAD:-PAD, :3] = pc * (pa / np.maximum(oa, 1e-4))[..., None]
        big_[PAD:-PAD, PAD:-PAD, 3] = oa
        ys_, xs_ = np.nonzero(big_[..., 3] > .012)
        x0, x1, y0, y1 = xs_.min(), xs_.max() + 1, ys_.min(), ys_.max() + 1
        sprites[nm] = (big_[y0:y1, x0:x1], x0 - PAD - cx, y0 - PAD - cy)

    # هەموویان لە یەک وێنەدا
    W, x, y, row, at = 912, 0, 0, 0, {}
    for nm in sorted(sprites, key=lambda q_: -sprites[q_][0].shape[0]):
        sh_, sw = sprites[nm][0].shape[:2]
        if x + sw > W:
            x, y, row = 0, y + row + 2, 0
        at[nm] = (x, y)
        x, row = x + sw + 2, max(row, sh_)
    sheet = np.zeros((y + row, W, 4), np.float32)
    for nm, (sx_, sy_) in at.items():
        im = sprites[nm][0]
        sheet[sy_:sy_ + im.shape[0], sx_:sx_ + im.shape[1]] = im
    o = np.dstack([np.clip(np.round(sheet[..., :3]), 0, 255), np.clip(np.round(sheet[..., 3] * 255), 0, 255)]).astype(np.uint8)
    o[o[..., 3] == 0] = 0
    f = ROOT / 'assets/images/splash_pieces.webp'
    Image.fromarray(o, 'RGBA').save(f, quality=88, alpha_quality=92, method=6)
    print(f.name, o.shape, f.stat().st_size // 1024, 'KB')

    # ڕێڕەوی هێڵی دەروازەکان (بۆ خاڵە ڕووناکەکان)
    def arch(mask):
        rows = np.nonzero(mask.any(1))[0]
        out = []
        for yv in np.linspace(rows.max() - 4, rows.min() + 5, 14):
            xs_ = np.nonzero(mask[int(yv)])[0]
            left = xs_[xs_ <= 467]
            seg = left[left < left.min() + 12]
            out.append((round(float(seg.mean() - cx), 1), round(float(yv - cy), 1)))
        return out

    L = ['// پارچەکانی لۆگۆ بۆ جوڵەی سپلاش. بە دەست مەیگۆڕە: tool/splash_pieces.py دروستی دەکات.', '',
         '/// نیوەتیرەی لۆگۆکە بە پیکسڵی وێنەکە', f'const double splashRadius = {r:.2f};', '',
         '/// ناو ← (چەپ و سەرەوەی پارچەکە لە وێنەکەدا، پانی، بەرزی، شوێنی لە لۆگۆکەدا بەپێی ناوەڕاست)',
         'const Map<String, (double, double, double, double, double, double)> splashPieces = {']
    for nm in names:
        im, dx, dy = sprites[nm]
        L.append(f"  '{nm}': ({at[nm][0]}, {at[nm][1]}, {im.shape[1]}, {im.shape[0]}, {dx:.1f}, {dy:.1f}),")
    L += ['};', '', '/// گەڵا ← (ئەو خاڵەی بە لقەکەوە بەستراوە، دووری لە بنی لقەکە)', 'const Map<String, (double, double, double)> splashLeaves = {']
    far = max(v[2] for v in leaves)
    for nm, (ax, ay), dist_ in leaves:
        L.append(f"  '{nm}': ({ax - cx:.1f}, {ay - cy:.1f}, {dist_ / far:.3f}),")
    L += ['};', '']
    for var, nm in (('splashGateOut', 'gateOut'), ('splashGateIn', 'gateIn')):
        L.append(f'/// هێڵی چەپی {"دەروازەی دەرەوە" if nm == "gateOut" else "دەروازەی ناوەوە"}، لە خوارەوە بۆ سەرەوە')
        L.append(f'const List<(double, double)> {var} = [' + ', '.join(f'({x_}, {y_})' for x_, y_ in arch(name[nm])) + '];')
        L.append('')
    (ROOT / 'lib/widgets/splash_pieces.g.dart').write_text('\n'.join(L).rstrip() + '\n', encoding='utf-8')


if __name__ == '__main__':
    main(sys.argv[1])
