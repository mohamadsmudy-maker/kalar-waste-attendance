// lib/widgets/pro_map.dart
//
// 🗺️ لیست و نەخشە لە یەک پەڕەدا: کۆمپیوتەر لیست لە لای ڕاست، مۆبایل لیستێکی ڕاکێشراو لە خوارەوە.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../theme.dart';

/// ناوەڕۆکی لیستەکە. [scroll] تەنها لە مۆبایلدا هەیە (پەڕەی ڕاکێشراو)
typedef ProMapPanel = Widget Function(BuildContext context, ScrollController? scroll);

class ProMapSplit extends StatelessWidget {
  const ProMapSplit({super.key, required this.map, required this.panel, this.panelWidth = 392, this.sheet = .42});

  final Widget map;
  final ProMapPanel panel;
  final double panelWidth;

  /// مۆبایل: لیستەکە لە سەرەتادا چەندی شاشەکە دەگرێت
  final double sheet;

  static bool wide(BuildContext context) => MediaQuery.sizeOf(context).width >= 1000;

  @override
  Widget build(BuildContext context) {
    if (wide(context)) {
      return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          width: panelWidth,
          decoration: BoxDecoration(
            color: AppColors.paper,
            border: BorderDirectional(end: BorderSide(color: AppColors.line)),
          ),
          child: panel(context, null),
        ),
        Expanded(child: map),
      ]);
    }
    return Stack(children: [
      Positioned.fill(child: map),
      DraggableScrollableSheet(
        initialChildSize: sheet,
        minChildSize: .14,
        maxChildSize: .92,
        snap: true,
        snapSizes: [sheet, .7],
        builder: (ctx, sc) => DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.paper,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 18, offset: Offset(0, -2))],
          ),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            child: panel(ctx, sc),
          ),
        ),
      ),
    ]);
  }
}

/// دەستگرەی پەڕەی ڕاکێشراو (تەنها مۆبایل)
class ProSheetHandle extends StatelessWidget {
  const ProSheetHandle({super.key});

  @override
  Widget build(BuildContext context) => ProMapSplit.wide(context)
      ? const SizedBox.shrink()
      : Center(
          child: Container(
            width: 42,
            height: 5,
            margin: const EdgeInsets.only(top: 10, bottom: 2),
            decoration: BoxDecoration(color: AppColors.outlineStrong, borderRadius: BorderRadius.circular(3)),
          ),
        );
}

/// دوگمەکانی سەر نەخشە: یەک ستوونی بچووک
class ProMapTools extends StatelessWidget {
  const ProMapTools(this.tools, {super.key});

  /// (کلیل، ئایکۆن، ڕوونکردنەوە، کردار)
  final List<(Key, IconData, String, VoidCallback?)> tools;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.surface,
        elevation: 3,
        shadowColor: const Color(0x33000000),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, (key, icon, tip, onTap)) in tools.indexed) ...[
            if (i > 0) SizedBox(width: 30, child: Divider(height: 1, color: AppColors.line)),
            IconButton(key: key, tooltip: tip, onPressed: onTap, icon: Icon(icon, size: 21), color: AppColors.fg(AppColors.brand)),
          ],
        ]),
      );
}

/// ناوی شوێنێک لەسەر نەخشە.
/// [color] = null: نووسینێکی سووک بە سێبەرەوە (با نەخشەکە قەرەباڵغ نەبێت)؛ دەنا کارتێکی ڕەنگدار
class ProMapLabel extends StatelessWidget {
  const ProMapLabel(this.text, {super.key, this.color, this.sub, this.strong = false, this.onTap});

  final String text;

  /// دێڕی دووەم (بۆ نموونە ژمارەی ئۆتۆمبێلەکان)
  final String? sub;
  final Color? color;
  final bool strong;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = color;
    final label = c == null
        ? Text(text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: AppText.xs,
              fontWeight: FontWeight.w700,
              shadows: [
                Shadow(color: Color(0xE6000000), blurRadius: 3),
                Shadow(color: Color(0xB3000000), blurRadius: 7),
              ],
            ))
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.fill(c),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: Colors.white, width: strong ? 2 : 1.2),
              boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 6, offset: Offset(0, 2))],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: AppText.xs, height: 1.3, fontWeight: FontWeight.w800)),
              if (sub?.isNotEmpty ?? false)
                Text(sub!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: AppText.tiny, height: 1.3, fontWeight: FontWeight.w700)),
            ]),
          );
    return MouseRegion(
      cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(behavior: HitTestBehavior.translucent, onTap: onTap, child: Center(child: label)),
    );
  }
}

/// ناوێک لەسەر نەخشە ([ProLabelLayer])
class ProLabel {
  const ProLabel(this.at, this.text, {this.color, this.sub, this.strong = false, this.onTap});

  final LatLng at;
  final String text;
  final Color? color;
  final String? sub;
  final bool strong;
  final VoidCallback? onTap;
}

/// ناوەکانی سەر نەخشە بێ ئەوەی بەسەر یەکدا بکەون: ئەوانەی لە پێشەوەی لیستەکەن گرنگترن،
/// ئەوی جێگەی نابێتەوە دەشاردرێتەوە تا نەخشەکە نزیکتر دەکرێتەوە.
class ProLabelLayer extends StatelessWidget {
  const ProLabelLayer(this.labels, {super.key});

  final List<ProLabel> labels;

  @override
  Widget build(BuildContext context) {
    final cam = MapCamera.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final screen = (Offset.zero & cam.nonRotatedSize).inflate(80);
    final taken = <Rect>[];
    final shown = <(ProLabel, String?)>[];
    for (final l in labels) {
      final o = cam.latLngToScreenOffset(l.at);
      if (!screen.contains(o)) continue;
      // جێگەی هەموویی نەبێت: تەنها ناوەکە، بێ دێڕی دووەم
      for (final sub in {l.sub, null}) {
        // پانیی نزیکەیی: نزیکەی ٦.٤ پیکسڵ بۆ هەر پیتێک
        final chars = math.max(l.text.length, sub?.length ?? 0);
        final box = Rect.fromCenter(center: o, width: (chars * 6.4 + 14) * scale, height: (sub == null ? 20 : 34) * scale);
        if (taken.any(box.overlaps)) continue;
        taken.add(box);
        shown.add((l, sub));
        break;
      }
    }
    return MarkerLayer(markers: [
      // گرنگەکان لە کۆتاییدا: لەسەر ئەوانی تر
      for (final (l, sub) in shown.reversed)
        Marker(
          point: l.at,
          width: 170 * scale,
          height: 42 * scale,
          child: ProMapLabel(l.text, color: l.color, sub: sub, strong: l.strong, onTap: l.onTap),
        ),
    ]);
  }
}
