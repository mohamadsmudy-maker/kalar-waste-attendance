// lib/widgets/pro_map.dart
//
// 🗺️ شێوازی نەخشە وەک نەخشەی گەڕەکەکانی «ڕێبەری کەلار»:
// نەخشەی تاریک (شینی شەو)، ناوچەی ڕەنگاوڕەنگ بە ناوی ناو حەب (pill)، دوگمەی + و −،
// مێنیوی دوگمەی لای ڕاست بە ناونیشان، و کارتی ئاماری ناوچە لە خوارەوە.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// ڕەنگەکانی ڕووکاری نەخشەی تاریک
class MapPalette {
  MapPalette._();

  static const bg = Color(0xFF0F0F14);
  static const surface = Color(0xFF1A1A22);
  static const surfaceHi = Color(0xFF2A2A35);
  static const blue = Color(0xFF1E88E5);
  static const purple = Color(0xFF7C5CE6);
  static const red = Color(0xFFDC3545);
  static const pink = Color(0xFFC2557A);
  static const amber = Color(0xFFD9822B);
  static const text = Colors.white;
  static const muted = Color(0x99FFFFFF);

  /// ڕەنگی ناوچەکان (هەمان پالێتی ڕێبەری کەلار)
  static const areaColors = [
    Color(0xFF0F9D7A), // سەوزی دەریایی
    Color(0xFF4F5BD5), // شینی مۆر
    Color(0xFFD9822B), // پرتەقاڵی
    Color(0xFF1E88E5), // شین
    Color(0xFFC2557A), // پەمەیی
    Color(0xFFDC3545), // سوور
    Color(0xFF6D4C41), // قاوەیی
  ];

  static Color surfaceOf(bool dark) => dark ? surface : Colors.white;
  static Color chipOf(bool dark) => dark ? surfaceHi : Colors.white;
  static Color textOf(bool dark) => dark ? Colors.white : const Color(0xFF1A1A2E);
  static Color mutedOf(bool dark) => dark ? const Color(0x99FFFFFF) : const Color(0xFF6B7280);
}

/// نەخشەی تاریک یان ڕووناک — بۆ هەموو نەخشەکانی ئەپ (لە مێنیوی نەخشە دەگۆڕدرێت)
final mapDarkMode = ValueNotifier<bool>(true);

/// فلتەری ڕەنگ: وێنەی ڕووناکی OSM ← شینی شەوی تۆخ (وەک ستایلی تاریکی ڕێبەری کەلار)
/// ڕووناکی هەر پیکسڵێک پێچەوانە دەکرێتەوە و بە شینی تۆخ ڕەنگ دەکرێت:
/// پاشبنەما ≈ #1D2433، نووسین ≈ خۆڵەمێشیی شینباو
const _nightMatrix = <double>[
  -0.117, -0.393, -0.040, 0, 160, //
  -0.123, -0.415, -0.042, 0, 175, //
  -0.132, -0.443, -0.045, 0, 199, //
  0, 0, 0, 1, 0, //
];

Widget nightTileBuilder(BuildContext context, Widget tile, TileImage _) =>
    ColorFiltered(colorFilter: const ColorFilter.matrix(_nightMatrix), child: tile);

/// خاڵێک لە ناو چوارچێوەیەکدایە؟ (ray casting)
bool pointInArea(LatLng p, List<LatLng> poly) {
  if (poly.length < 3) return false;
  var inside = false;
  for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    final a = poly[i], b = poly[j];
    if ((a.latitude > p.latitude) != (b.latitude > p.latitude) &&
        p.longitude <
            (b.longitude - a.longitude) * (p.latitude - a.latitude) / (b.latitude - a.latitude) + a.longitude) {
      inside = !inside;
    }
  }
  return inside;
}

/// ڕووبەری چوارچێوەیەک بە کیلۆمەتری چوارگۆشە (بۆ ناوچەی شارێک وردییەکەی بەسە)
double areaKm2(List<LatLng> poly) {
  if (poly.length < 3) return 0;
  const r = 6371.0088; // نیوەتیرەی زەوی (کم)
  final lat0 = poly.map((p) => p.latitude).reduce((a, b) => a + b) / poly.length * math.pi / 180;
  double x(LatLng p) => p.longitude * math.pi / 180 * r * math.cos(lat0);
  double y(LatLng p) => p.latitude * math.pi / 180 * r;
  var s = 0.0;
  for (var i = 0; i < poly.length; i++) {
    final a = poly[i], b = poly[(i + 1) % poly.length];
    s += x(a) * y(b) - x(b) * y(a);
  }
  return s.abs() / 2;
}

/// خاڵی ناوەڕاستی ناوچە بۆ دانانی ناوەکەی (centroid ی ڕووبەر؛ ئەگەر لە دەرەوە بوو ← تێکڕای خاڵەکان)
LatLng areaLabelPoint(List<LatLng> poly) {
  final avg = LatLng(
    poly.map((p) => p.latitude).reduce((a, b) => a + b) / poly.length,
    poly.map((p) => p.longitude).reduce((a, b) => a + b) / poly.length,
  );
  if (poly.length < 3) return avg;
  var a = 0.0, cx = 0.0, cy = 0.0;
  for (var i = 0; i < poly.length; i++) {
    final p = poly[i], q = poly[(i + 1) % poly.length];
    final f = p.longitude * q.latitude - q.longitude * p.latitude;
    a += f;
    cx += (p.longitude + q.longitude) * f;
    cy += (p.latitude + q.latitude) * f;
  }
  if (a.abs() < 1e-12) return avg;
  final c = LatLng(cy / (3 * a), cx / (3 * a));
  return pointInArea(c, poly) ? c : avg;
}

/// «٠٫٤٨٢ کم²»
String formatKm2(double km2) {
  final s = km2 >= 10 ? km2.toStringAsFixed(1) : km2.toStringAsFixed(km2 >= 1 ? 2 : 3);
  return '${kuDigits(s.replaceAll('.', '٫'))} کم²';
}

/// ژمارەی ئینگلیزی ← کوردی/عەرەبی
String kuDigits(Object v) {
  const ar = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  return '$v'.replaceAllMapped(RegExp('[0-9]'), (m) => ar[int.parse(m[0]!)]);
}

/// ناوی ناوچە لەسەر نەخشە: حەبێکی ڕەنگاوڕەنگ بە چوارچێوەی سپی (وەک «خەبات» و «شەهیدان»)
class AreaLabel extends StatelessWidget {
  const AreaLabel(this.text, this.color, {super.key, this.selected = false, this.dimmed = false, this.onTap});

  final String text;
  final Color color;
  final bool selected;
  final bool dimmed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Center(
    child: AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: dimmed ? .45 : 1,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutBack,
        scale: selected ? 1.12 : 1,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: Colors.white, width: selected ? 3 : 2.4),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: .35), blurRadius: 8, offset: const Offset(0, 2)),
              ],
            ),
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: TextDirection.rtl,
              style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900, height: 1.25),
            ),
          ),
        ),
      ),
    ),
  );
}

/// ڕەنگی ناوچەکان لەسەر نەخشە: هەڵبژێردراو ← تۆختر، ئەوانی تر ← کاڵتر
Polygon<Object> areaPolygon(List<LatLng> points, Color c, {bool selected = false, bool dimmed = false}) => Polygon(
  points: points,
  color: c.withValues(alpha: selected ? .32 : (dimmed ? .06 : .16)),
  borderColor: c.withValues(alpha: dimmed ? .35 : 1),
  borderStrokeWidth: selected ? 4.5 : (dimmed ? 1.5 : 3),
);

/// دوگمەی بازنەیی + / − (لای چەپی نەخشە)
class MapRoundButton extends StatelessWidget {
  const MapRoundButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.dark,
    this.tooltip,
    this.color,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final bool dark;
  final String? tooltip;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final b = Material(
      color: MapPalette.surfaceOf(dark),
      elevation: 5,
      shadowColor: Colors.black54,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap!();
              },
        child: SizedBox(width: 50, height: 50, child: Icon(icon, color: color ?? MapPalette.blue, size: 28)),
      ),
    );
    return tooltip == null ? b : Tooltip(message: tooltip!, child: b);
  }
}

/// دوگمەی + و − بۆ زووم
class MapZoomButtons extends StatelessWidget {
  const MapZoomButtons({super.key, required this.controller, required this.dark});

  final MapController controller;
  final bool dark;

  void _zoom(double by) {
    try {
      final cam = controller.camera;
      controller.move(cam.center, (cam.zoom + by).clamp(3, 19));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      MapRoundButton(
        key: const ValueKey('map-zoom-in'),
        icon: Icons.add_rounded,
        tooltip: 'نزیککردنەوە',
        dark: dark,
        onTap: () => _zoom(1),
      ),
      const SizedBox(height: 14),
      MapRoundButton(
        key: const ValueKey('map-zoom-out'),
        icon: Icons.remove_rounded,
        tooltip: 'دوورکردنەوە',
        dark: dark,
        onTap: () => _zoom(-1),
      ),
    ],
  );
}

/// کردارێکی مێنیوی نەخشە
class MapMenuAction {
  const MapMenuAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.active = false,
    this.key,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool active;
  final Key? key;
}

/// مێنیوی لای ڕاست: دوگمەیەکی + کە دەکرێتەوە بۆ لیستێک دوگمە بە ناونیشانەوە
/// (وەک «زیادکردن بۆ دڵخواز / هەموو گەڕەکەکان / لابردنی هەڵبژاردن»)
class MapActionMenu extends StatefulWidget {
  const MapActionMenu({super.key, required this.actions, required this.dark, this.maxHeight});

  final List<MapMenuAction> actions;
  final bool dark;
  final double? maxHeight;

  @override
  State<MapActionMenu> createState() => _MapActionMenuState();
}

class _MapActionMenuState extends State<MapActionMenu> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final list = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final a in widget.actions) ...[_item(a, dark), const SizedBox(height: 12)],
      ],
    );
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            transitionBuilder: (c, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(begin: const Offset(0, .08), end: Offset.zero).animate(a),
                child: c,
              ),
            ),
            child: !_open
                ? const SizedBox.shrink()
                : ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: widget.maxHeight ?? double.infinity),
                    child: SingleChildScrollView(reverse: true, clipBehavior: Clip.none, child: list),
                  ),
          ),
          Material(
            color: MapPalette.surfaceOf(dark),
            elevation: 6,
            shadowColor: Colors.black54,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              key: const ValueKey('map-menu'),
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                HapticFeedback.lightImpact();
                setState(() => _open = !_open);
              },
              child: Tooltip(
                message: _open ? 'داخستنی مێنیو' : 'مێنیوی نەخشە',
                child: SizedBox(
                  width: 56,
                  height: 56,
                  child: AnimatedRotation(
                    turns: _open ? .125 : 0,
                    duration: const Duration(milliseconds: 300),
                    child: Icon(Icons.add_rounded, size: 30, color: _open ? MapPalette.red : MapPalette.blue),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _item(MapMenuAction a, bool dark) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      GestureDetector(
        onTap: () => _run(a),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: MapPalette.chipOf(dark),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? .35 : .12),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Text(
            a.label,
            textDirection: TextDirection.rtl,
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: MapPalette.textOf(dark)),
          ),
        ),
      ),
      const SizedBox(width: 12),
      Material(
        color: a.active
            ? Color.alphaBlend(a.color.withValues(alpha: .18), MapPalette.surfaceOf(dark))
            : MapPalette.surfaceOf(dark),
        elevation: 5,
        shadowColor: a.color.withValues(alpha: .4),
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          key: a.key,
          borderRadius: BorderRadius.circular(18),
          onTap: () => _run(a),
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: a.color.withValues(alpha: a.active ? .7 : .3), width: 1.5),
            ),
            child: Icon(a.icon, color: a.color, size: 26),
          ),
        ),
      ),
    ],
  );

  void _run(MapMenuAction a) {
    HapticFeedback.selectionClick();
    setState(() => _open = false);
    a.onTap();
  }
}

/// خانەیەکی ئامار لە کارتی ناوچە (وەک «ڕووبەر» و «شوێن»)
class MapStatTile extends StatelessWidget {
  const MapStatTile({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
    required this.dark,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color color;
  final bool dark;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
    decoration: BoxDecoration(
      color: Color.alphaBlend(color.withValues(alpha: dark ? .14 : .09), MapPalette.surfaceOf(dark)),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: color.withValues(alpha: dark ? .35 : .25), width: 1.2),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: color, size: 24),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            textDirection: TextDirection.rtl,
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: MapPalette.textOf(dark)),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: MapPalette.mutedOf(dark)),
        ),
      ],
    ),
  );
}
