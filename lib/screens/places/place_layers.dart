// 📍 کێشانی شوێنەکانی کارکردن لەسەر نەخشە: بازنە بە مەتر، و هێڵ بە پانیی ڕاستەقینەی
// ناوچەی ڕێگەپێدراو (هەر دوو لای هێڵەکە). هەموو شاشەکان ئەمە بەکاردێنن.
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../services/attendance_point_service.dart';
import '../../services/attendance_service.dart' show AttTeam;
import '../../theme.dart';

const placeBlue = Color(0xFF1565C0);

/// هەمان ڕەنگەکانی نەخشەی شوێنی کرێکاران (بە ڕیزی تیمەکان)
const _teamColors = [Color(0xFF16A34A), Color(0xFF2563EB), Color(0xFFD97706), Color(0xFF9333EA), Color(0xFFDB2777)];

Color teamMapColor(List<AttTeam> teams, String key) {
  final i = teams.indexWhere((t) => t.key == key);
  return _teamColors[(i < 0 ? 0 : i) % _teamColors.length];
}

/// شوێنێک و چۆنیەتی کێشانی
class PlaceDraw {
  const PlaceDraw(this.place, this.color, {this.strong = false});

  final AttendancePoint place;
  final Color color;

  /// ئەوەی ئێستا دەستکاری دەکرێت / هەڵبژێردراوە (دیارتر)
  final bool strong;
}

/// بازنەکان و هێڵەکان (لە ژێر نیشانەکان دابنرێت)
List<Widget> placeLayers(Iterable<PlaceDraw> items) {
  final all = items.toList();
  return [
    CircleLayer(circles: [
      for (final d in all)
        if (!d.place.isLine)
          CircleMarker(
            point: d.place.center,
            radius: d.place.radius.toDouble(),
            useRadiusInMeter: true,
            color: d.color.withValues(alpha: d.strong ? .18 : .10),
            borderColor: d.color.withValues(alpha: d.strong ? 1 : .6),
            borderStrokeWidth: d.strong ? 2.5 : 1.2,
          ),
    ]),
    PolylineLayer(polylines: [
      for (final d in all)
        if (d.place.isLine)
          for (final l in d.place.path)
            if (l.length >= 2)
              Polyline(
                points: l,
                strokeWidth: d.place.buffer * 2.0,
                useStrokeWidthInMeter: true,
                color: d.color.withValues(alpha: d.strong ? .22 : .14),
              ),
      for (final d in all)
        if (d.place.isLine)
          for (final l in d.place.path)
            if (l.length >= 2)
              Polyline(
                points: l,
                strokeWidth: d.strong ? 4 : 2.5,
                color: d.color.withValues(alpha: d.strong ? 1 : .75),
                borderStrokeWidth: d.strong ? 1.5 : 0,
                borderColor: Colors.white,
              ),
    ]),
  ];
}

/// ناوی شوێنێک لەسەر نەخشە (بۆ هێڵ: لە ناوەڕاستی درێژترین بەشەکە)
LatLng placeLabelPoint(AttendancePoint p) {
  if (!p.isLine) return p.center;
  var longest = p.path.first;
  for (final l in p.path) {
    if (l.length > longest.length) longest = l;
  }
  return longest[longest.length ~/ 2];
}

/// نیشانەی ناو: ڕەنگی تیم، بە چوارچێوەی سپی
class PlaceTag extends StatelessWidget {
  const PlaceTag(this.text, this.color, {super.key, this.faded = false});

  final String text;
  final Color color;
  final bool faded;

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: faded ? .88 : 1),
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(color: color.withValues(alpha: faded ? .5 : 1), width: faded ? 1 : 2),
          ),
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: AppText.xs, fontWeight: FontWeight.w800, color: faded ? const Color(0xFF4A5A52) : AppColors.fill(color))),
        ),
      );
}
