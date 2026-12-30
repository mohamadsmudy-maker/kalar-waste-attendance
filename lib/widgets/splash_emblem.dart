// lib/widgets/splash_emblem.dart
//
// 🎬 لۆگۆکە پارچە بە پارچە دروست دەبێت: بازنەی زێڕین ← تاوەرەکان ← دیوار ← قەڵا ← دەروازە
// ← خاکەناز و گسک ← دوو چڵ کە لە دەسکەکانیانەوە دەڕوێن و گەڵا دەکەنەوە ← ناو ← تیشکی کۆتایی.
//
// هەمووی لەناو ئەپەکەدا دەکێشرێت (نەک ڤیدیۆ): لە هەر قەبارەیەکدا ڕوونە و لە مۆبایل، ویندۆز و وێب وەک یەکە.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'splash_pieces.g.dart';

const splashSheet = 'assets/images/splash_pieces.webp';

/// وێنەی پارچەکان. null = نەخوێنرایەوە (ئەوکات لۆگۆ ئاساییەکە پیشان دەدرێت)
Future<ui.Image?> loadSplashSheet() async {
  try {
    final data = await rootBundle.load(splashSheet);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    return (await codec.getNextFrame()).image;
  } catch (e) {
    debugPrint('⚠️ splash: $e');
    return null;
  }
}

class SplashEmblem extends StatelessWidget {
  const SplashEmblem({super.key, required this.sheet, required this.progress, required this.idle, required this.size});

  final ui.Image sheet;

  /// 0..1: دروستبوونی لۆگۆکە
  final Animation<double> progress;

  /// 0..1 بەردەوام: پریشکی هێواش دوای تەواوبوون
  final Animation<double> idle;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        image: true,
        label: 'ژینگەپارێزی کەلار',
        child: RepaintBoundary(
          child: CustomPaint(size: Size.square(size), painter: SplashEmblemPainter(sheet: sheet, progress: progress, idle: idle)),
        ),
      );
}

class SplashEmblemPainter extends CustomPainter {
  SplashEmblemPainter({required this.sheet, required this.progress, required this.idle})
      : super(repaint: Listenable.merge([progress, idle]));

  final ui.Image sheet;
  final Animation<double> progress;
  final Animation<double> idle;

  /// کاتژمێری جوڵەکە: هەر قۆناغێک بەم یەکەیە نووسراوە
  static const double end = 8.2;

  static const _hot = Color(0xFFFFF6D8);
  static const _warm = Color(0xFFFFD766);
  static final _leaves = splashLeaves.keys.toList();
  static final _bottom = math.pi / 2;

  /// یەکتربڕینی دەسکی خاکەناز و گسکەکە
  static const _cross = Offset(0, 231);

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value * end;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width / (2 * splashRadius));

    // ڕیزی کێشان وەک ڕیزی splashPieces ـە: ئەوەی یەکەمە لە ژێرەوەیە
    _ring(canvas, t);
    _keep(canvas, t);
    _wall(canvas, t);
    _towers(canvas, t);
    _gate(canvas, t);
    _branches(canvas, t);
    _tools(canvas, t);
    _name(canvas, t);
    _shine(canvas, t);
    if (progress.isCompleted) _twinkle(canvas, idle.value);
    canvas.restore();
  }

  // ───────────── قۆناغەکان ─────────────

  /// ⭕ خاڵێکی ڕووناک لە خوارەوە دوو لای بازنەکە دەکێشێت تا لە سەرەوە یەک دەگرنەوە
  void _ring(Canvas canvas, double t) {
    final p = _at(t, 0.25, 1.25, Curves.easeInOutCubic);
    if (p > 0) {
      if (p < 1) {
        canvas.save();
        final box = Rect.fromCircle(center: Offset.zero, radius: splashRadius + 30);
        canvas.clipPath(Path()
          ..moveTo(0, 0)
          ..arcTo(box, _bottom - math.pi * p, 2 * math.pi * p, false)
          ..close());
        _piece(canvas, 'ring');
        canvas.restore();
      } else {
        _piece(canvas, 'ring');
      }
    }
    // هێڵەکە تازە کێشراوە و هێشتا گەرمە؛ دواتر سارد دەبێتەوە
    final heat = p < 1 ? 1.0 : 1 - _at(t, 1.25, 1.9);
    if (p > 0 && heat > 0) {
      const r = splashRadius - 9;
      const n = 10;
      final len = math.min(math.pi * p, 0.9);
      for (final dir in const [-1.0, 1.0]) {
        for (var i = 0; i < n; i++) {
          final a0 = _bottom + dir * (math.pi * p - len * (i + 1) / n);
          canvas.drawArc(
              Rect.fromCircle(center: Offset.zero, radius: r),
              dir > 0 ? a0 : a0 - len / n,
              len / n + 0.004,
              false,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 11
                ..blendMode = BlendMode.plus
                ..color = _warm.withValues(alpha: 0.6 * heat * math.pow(1 - i / n, 2)));
        }
      }
    }
    if (t < 1.3) {
      final on = _at(t, 0, 0.25);
      for (final dir in p == 0 ? const [1.0] : const [-1.0, 1.0]) {
        final a = _bottom + dir * math.pi * p;
        _glow(canvas, Offset(math.cos(a), math.sin(a)) * (splashRadius - 9), 70, on);
      }
    }
    const top = Offset(0, -splashRadius + 9);
    _star(canvas, top, 150, _pulse(t, 1.2, 1.38, 1.85));
    _dust(canvas, t, 1.3, 1.1, n: 16, seed: 3, from: (r) => Offset((r - .5) * 90, top.dy), fall: 90, spread: 70);
  }

  /// 🏰 دوو تاوەرەکە لە هەردوو لاوە دێن
  void _towers(Canvas canvas, double t) {
    for (final (name, dir, start) in const [('towerL', -1.0, 1.2), ('towerR', 1.0, 1.32)]) {
      _fly(canvas, name, t, start, 0.75, (p) {
        final k = 1 - p;
        return (Offset(dir * 330 * k, -46 * k), 1 + 0.5 * k, dir * 0.10 * k);
      });
      _dust(canvas, t, start + 0.68, 0.9,
          n: 14, seed: dir > 0 ? 11 : 7, from: (r) => Offset(dir * (180 + r * 180), 20 + r * 60), fall: 90, spread: 30);
    }
  }

  /// 🧱 دیوارەکە لە دوو تاوەرەکەوە بەرەو ناوەڕاست دەکێشرێت، ئینجا کەوانەکانی سەری
  void _wall(Canvas canvas, double t) {
    final p = _at(t, 1.95, 2.45, Curves.easeInOutCubic);
    if (p <= 0) return;
    for (var i = 0; i < 8; i++) {
      final far = (i - 3.5).abs() - 0.5; // لە ناوەڕاستەوە بۆ دەرەوە
      final s = _at(t, 2.4 + far * 0.08, 2.7 + far * 0.08, Curves.easeOutBack);
      if (s <= 0) continue;
      final (_, _, w, _, x, _) = splashPieces['merlon$i']!;
      _piece(canvas, 'merlon$i', scale: s, anchor: Offset(x + w / 2, -61));
    }
    const half = 197.0;
    if (p < 1) {
      final gap = half * (1 - p);
      for (final r in [Rect.fromLTRB(-half - 30, -120, -gap, 40), Rect.fromLTRB(gap, -120, half + 30, 40)]) {
        canvas.save();
        canvas.clipRect(r);
        _piece(canvas, 'beams');
        canvas.restore();
      }
      for (final x in [-gap, gap]) {
        _glow(canvas, Offset(x, -56), 38, 1);
        _glow(canvas, Offset(x, -25), 38, 1);
      }
    } else {
      _piece(canvas, 'beams');
    }
    _star(canvas, const Offset(0, -40), 70, _pulse(t, 2.42, 2.52, 2.8));
  }

  /// 🏯 قەڵاکە لە سەرەوە دادەبەزێت و لەسەر دیوارەکە دادەنیشێت
  void _keep(Canvas canvas, double t) {
    _fly(canvas, 'keep', t, 2.65, 0.7, (p) {
      final k = 1 - p;
      return (Offset(0, -330 * k), 1 + 0.45 * k, 0);
    }, curve: Curves.easeOutQuart);
    _dust(canvas, t, 3.05, 1.0, n: 22, seed: 5, from: (r) => Offset((r - .5) * 280, -88), fall: 60, spread: 80, rise: 70);
  }

  /// 🚪 دەروازەکە لە خوارەوە بۆ سەرەوە دەکێشرێت
  void _gate(Canvas canvas, double t) {
    for (final (name, line, a) in const [('gateOut', splashGateOut, 3.3), ('gateIn', splashGateIn, 3.48)]) {
      final p = _at(t, a, a + 0.55, Curves.easeInOutCubic);
      if (p <= 0) continue;
      if (p == 1) {
        _piece(canvas, name);
        continue;
      }
      final f = p * (line.length - 1), i = math.min(f.floor(), line.length - 2), u = f - i;
      final x = line[i].$1 + (line[i + 1].$1 - line[i].$1) * u;
      final y = line[i].$2 + (line[i + 1].$2 - line[i].$2) * u;
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(-140, y, 140, 240));
      _piece(canvas, name);
      canvas.restore();
      _glow(canvas, Offset(x, y), 34, 1);
      _glow(canvas, Offset(-x, y), 34, 1);
    }
  }

  /// 🧹 گسک و خاکەناز لە خوارەوە دێن و یەکتر دەبڕن
  void _tools(Canvas canvas, double t) {
    _fly(canvas, 'broom', t, 3.6, 0.65, (p) {
      final k = 1 - p;
      return (Offset(150 * k, 300 * k), 1 + 0.6 * k, 0.75 * k);
    });
    _fly(canvas, 'shovel', t, 3.8, 0.65, (p) {
      final k = 1 - p;
      return (Offset(-170 * k, 300 * k), 1 + 0.7 * k, -0.7 * k);
    });
    _star(canvas, _cross, 130, _pulse(t, 4.32, 4.48, 5.0));
    _dust(canvas, t, 4.4, 0.8, n: 18, seed: 9, from: (r) => _cross, fall: 50, spread: 150, rise: 60);
  }

  /// 🌿 دوو چڵەکە لە سەری دەسکەکانەوە دەڕوێن و گەڵاکان یەک لە دوای یەک دەکرێنەوە
  void _branches(Canvas canvas, double t) {
    const a = 4.4, long = 1.2;
    final p = _at(t, a, a + long, Curves.easeInOutSine);
    if (p <= 0) return;
    for (final name in _leaves) {
      final (x, y, far) = splashLeaves[name]!;
      final from = a + _reach(far) * long;
      final s = _at(t, from, from + 0.45, Curves.easeOutBack);
      if (s <= 0) continue;
      _piece(canvas, name, scale: s, anchor: Offset(x, y), turn: (x < 0 ? -0.6 : 0.6) * (1 - s));
    }
    for (final (name, line) in const [('stemL', splashStemL), ('stemR', splashStemR)]) {
      if (p == 1) {
        _piece(canvas, name);
        continue;
      }
      // لووتکەی چڵەکە؛ هەموو خاڵێکی چڵەکە لە پێشووتر دوورترە لە یەکتربڕینی دەسکەکان، بۆیە بازنەیەک بەسە بۆ بڕینی
      final f = p * (line.length - 1), i = math.min(f.floor(), line.length - 2), u = f - i;
      final tip = Offset(line[i].$1 + (line[i + 1].$1 - line[i].$1) * u, line[i].$2 + (line[i + 1].$2 - line[i].$2) * u);
      canvas.save();
      canvas.clipPath(Path()..addOval(Rect.fromCircle(center: _cross, radius: (tip - _cross).distance)));
      _piece(canvas, name);
      canvas.restore();
      _glow(canvas, tip, 46, 1);
    }
    _dust(canvas, t, 5.35, 1.0, n: 20, seed: 13, from: (r) => Offset((r < .5 ? -1 : 1) * (190 + (r * 337 % 1) * 200), 60), fall: 90, spread: 90);
  }

  /// کەی (0..1 لە کاتی ڕواندنەکەدا) لووتکەی چڵەکە دەگاتە [far]: پێچەوانەی Curves.easeInOutSine
  static double _reach(double far) => math.acos(1 - 2 * far) / math.pi;

  /// ✍️ ناوەکە پیت بە پیت، لە ڕاستەوە بۆ چەپ
  void _name(Canvas canvas, double t) {
    for (var i = 0; i < 9; i++) {
      final from = 5.55 + i * 0.11;
      _fly(canvas, 'letter$i', t, from, 0.42, (p) {
        final k = 1 - p;
        return (Offset(-46 * k, 14 * k), 1 + 0.75 * k, 0.35 * k);
      });
      final (_, _, w, h, x, y) = splashPieces['letter$i']!;
      _dust(canvas, t, from + 0.34, 0.7,
          n: 4, seed: 21 + i, from: (r) => Offset(x + w * (.2 + .6 * r), y + h * .7), fall: 50, spread: 40);
    }
  }

  /// ✨ تیشکێک بەسەر هەموو زێڕەکەدا تێدەپەڕێت
  void _shine(Canvas canvas, double t) {
    final p = _at(t, 6.9, 8.15, Curves.easeInOut);
    if (p <= 0 || p >= 1) return;
    final all = Rect.fromCircle(center: Offset.zero, radius: splashRadius + 10);
    // هەمان وێنە دووبارە بە ڕووناکی، تەنها لە ناو تیشکەکەدا (سێبەرەکان ڕەشن و ناگۆڕێن)
    canvas.saveLayer(all, Paint()..blendMode = BlendMode.plus);
    for (final name in splashPieces.keys) {
      _piece(canvas, name);
    }
    final x = (-1.5 + 3.0 * p) * splashRadius;
    canvas.drawRect(
        all,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.linear(Offset(x - 150, -60), Offset(x + 150, 60),
              const [Color(0x00FFFFFF), Color(0xA6FFFFFF), Color(0x00FFFFFF)], const [0, .5, 1]));
    canvas.restore();
  }

  /// دوای تەواوبوون: جاروبار پریشکێکی بچووک، تا دیار بێت ئەپەکە هێشتا کار دەکات
  void _twinkle(Canvas canvas, double t) {
    const spots = [Offset(338, -338), Offset(-76, 292), Offset(62, -294), Offset(-262, -126)];
    for (var i = 0; i < spots.length; i++) {
      final at = (i + 0.4) / spots.length;
      _star(canvas, spots[i], 58, _pulse(t, at - .035, at, at + .06));
    }
  }

  // ───────────── ئامرازەکان ─────────────

  static double _at(double t, double a, double b, [Curve c = Curves.linear]) =>
      t <= a ? 0 : t >= b ? 1 : c.transform((t - a) / (b - a));

  /// لە [a]ـەوە هەڵدەبێت، لە [m] پڕە، لە [b] دەکوژێتەوە
  static double _pulse(double t, double a, double m, double b) => t < m ? _at(t, a, m) : 1 - _at(t, m, b, Curves.easeOut);

  void _piece(Canvas canvas, String name,
      {Offset by = Offset.zero, double scale = 1, double turn = 0, Offset? anchor, double alpha = 1}) {
    final (sx, sy, w, h, x, y) = splashPieces[name]!;
    final paint = Paint()
      ..filterQuality = FilterQuality.medium
      ..isAntiAlias = true
      ..color = Color.fromRGBO(255, 255, 255, alpha.clamp(0, 1));
    final src = Rect.fromLTWH(sx, sy, w, h), dst = Rect.fromLTWH(x, y, w, h);
    if (by == Offset.zero && scale == 1 && turn == 0) {
      canvas.drawImageRect(sheet, src, dst, paint);
      return;
    }
    final c = anchor ?? dst.center;
    canvas.save();
    canvas.translate(c.dx + by.dx, c.dy + by.dy);
    canvas.rotate(turn);
    canvas.scale(scale);
    canvas.translate(-c.dx, -c.dy);
    canvas.drawImageRect(sheet, src, dst, paint);
    canvas.restore();
  }

  /// پارچەیەک دێتە شوێنی خۆی؛ کاتێک خێرایە چەند سێبەرێکی کاڵ بەدوایدا دێت (وەک جوڵەی ڕاستەقینە)
  void _fly(Canvas canvas, String name, double t, double start, double long, (Offset, double, double) Function(double p) path,
      {Curve curve = Curves.easeOutCubic}) {
    final p = _at(t, start, start + long, curve);
    if (p <= 0) return;
    if (p >= 1) {
      _piece(canvas, name);
      return;
    }
    final seen = _at(t, start, start + long * 0.3);
    for (var g = 3; g >= 0; g--) {
      final q = _at(t - g * 0.035, start, start + long, curve);
      if (g > 0 && (q <= 0 || p - q < 0.03)) continue;
      final (by, scale, turn) = path(g == 0 ? p : q);
      _piece(canvas, name, by: by, scale: scale, turn: turn, alpha: seen * (g == 0 ? 1 : 0.22 / g));
    }
  }

  void _glow(Canvas canvas, Offset c, double r, double a) {
    if (a <= 0) return;
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(c, r, [
            _hot.withValues(alpha: a),
            _hot.withValues(alpha: .85 * a),
            _warm.withValues(alpha: .34 * a),
            _warm.withValues(alpha: 0),
          ], const [0, .1, .28, 1]));
  }

  /// ئەستێرەی چوار تیشکی
  void _star(Canvas canvas, Offset c, double r, double a) {
    if (a <= 0) return;
    for (final (sx, sy) in const [(1.0, .045), (.045, 1.0)]) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(sx, sy);
      _glow(canvas, Offset.zero, r * (.6 + .4 * a), a);
      canvas.restore();
    }
    _glow(canvas, c, r * .42, a);
  }

  /// تۆزی زێڕین؛ ژمارەکان جێگیرن، بۆیە هەموو جارێک هەمان جوڵەیە
  void _dust(Canvas canvas, double t, double start, double long,
      {required int n, required int seed, required Offset Function(double r) from, required double fall, required double spread, double rise = 0}) {
    final p = (t - start) / long;
    if (p <= 0 || p >= 1) return;
    final paint = Paint()..blendMode = BlendMode.plus;
    double rnd(int i, int k) => (math.sin((i + 1) * 12.9898 + (k + seed) * 78.233) * 43758.5453) % 1.0;
    for (var i = 0; i < n; i++) {
      final life = p / (0.55 + 0.45 * rnd(i, 1));
      if (life >= 1) continue;
      final a = rnd(i, 2) * 2 * math.pi;
      final c = from(rnd(i, 3)) +
          Offset(math.cos(a), math.sin(a)) * (spread * rnd(i, 4) * Curves.easeOutCubic.transform(life)) +
          Offset(0, fall * life * life - rise * rnd(i, 5) * Curves.easeOut.transform(life));
      paint.color = _warm.withValues(alpha: (1 - life) * (.5 + .5 * rnd(i, 6)));
      canvas.drawCircle(c, 1.4 + 2.2 * rnd(i, 7), paint);
    }
  }

  @override
  bool shouldRepaint(SplashEmblemPainter old) => old.sheet != sheet || old.progress != progress || old.idle != idle;
}
