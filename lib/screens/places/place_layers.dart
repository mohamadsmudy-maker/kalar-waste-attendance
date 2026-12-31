// 📍 کێشانی شوێنەکان (ناردنی ئامادەبوون، و کارکردن) لەسەر نەخشە: بازنە بە مەتر، و هێڵ بە پانیی ڕاستەقینەی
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

extension PlaceKindName on PlaceKind {
  String get title => switch (this) {
        PlaceKind.send => 'شوێنی ناردنی ئامادەبوون',
        PlaceKind.end => 'شوێنی کۆتایی کار',
        PlaceKind.work => 'شوێنی کارکردن',
      };

  /// بۆ کارمەند: لە ڕۆژەکەیدا کەی دەچێتە ئەوێ
  String get myTitle => switch (this) {
        PlaceKind.send => 'دەستپێکردن',
        PlaceKind.end => 'کۆتایی کار',
        PlaceKind.work => 'شوێنی کارکردن',
      };

  /// کە هەر سێ جۆرەکە لەسەر یەک نەخشە بن
  Color get color => switch (this) {
        PlaceKind.send => const Color(0xFF16A34A),
        PlaceKind.end => const Color(0xFFD97706),
        PlaceKind.work => placeBlue,
      };

  IconData get icon => switch (this) {
        PlaceKind.send => Icons.share_location_rounded,
        PlaceKind.end => Icons.sports_score_rounded,
        PlaceKind.work => Icons.work_outline_rounded,
      };
}

/// «3 کەس»، «2 تیم» یان «2 تیم و 1 کەس»
String placeCount(List<PlaceTarget> who) {
  final teams = who.where((t) => t.isGroup).length, people = who.length - teams;
  return [if (teams > 0) '$teams تیم', if (people > 0) '$people کەس'].join(' و ');
}

/// ناوی کەسەکە یان تیمەکە؛ زیاتر لە یەک: ژمارەکەیان
String placeWho(List<PlaceTarget> who) => who.length == 1 ? who.first.name : placeCount(who);

/// دوای لابردنی شوێنەکە چی دەبێت (بۆ پرسیاری دڵنیابوونەوە)
String placeClearNote(PlaceKind kind, List<PlaceTarget> who) => kind == PlaceKind.work
    ? 'شوێنی کارکردنی ${placeWho(who)} لادەبرێت.'
    : kind == PlaceKind.end
        ? 'شوێنی کۆتایی کاری ${placeWho(who)} لادەبرێت؛ دوای ئەوە سیستەم خۆی لە کۆتایی شەفتدا کارەکەی کۆتایی پێدەهێنێت.'
        : who.any((t) => t.isGroup)
        ? 'شوێنی ناردنی ${placeWho(who)} لادەبرێت؛ دوای ئەوە لە هەر شوێنێکەوە دەتوانن ئامادەبوون بنێرن.'
        : 'شوێنی تایبەتی ${placeWho(who)} لادەبرێت؛ دوای ئەوە شوێنی ناردنی تیمەکە بەکاردێت.';

/// هەمان شوێن بۆ چەند کەس یان تیمێک: لەسەر نەخشە یەک جار دەکێشرێت، نەک لەسەر یەک
List<List<AttendancePoint>> mergePlaces(Iterable<AttendancePoint> places) {
  final same = <String, List<AttendancePoint>>{};
  for (final p in places) {
    (same[p.shapeKey] ??= []).add(p);
  }
  return same.values.toList();
}

/// ناوی یەک شوێن لەسەر نەخشە: «ئاراز»، یان بۆ چەند کەسێک «بازاڕ (35)» / «ئاراز +34»
String placesTitle(List<AttendancePoint> same) {
  final first = same.first;
  if (same.length == 1) return first.name.isEmpty ? first.label : first.name;
  return first.label.isNotEmpty && same.every((p) => p.label == first.label)
      ? '${first.label} (${same.length})'
      : '${first.name} +${same.length - 1}';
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
