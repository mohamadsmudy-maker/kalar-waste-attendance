// lib/services/track_timeline.dart
//
// 🗺 ڕێڕەوی ڕۆژێک وەک Google Timeline: خاڵەکان دەکرێنە بەش —
//   ⏸ وەستان (لە ناو [stayRadius] مەتردا بۆ لانیکەم [stayMinutes] خولەک)
//   🚶 جووڵە (دووری و کات)
//   ⚠️ بۆشایی (ماوەیەکی زۆر هیچ شوێنێک نەگەیشتووە — ئەپ/مۆبایل کوژاوە یان لۆکەیشن کوژاوە)
// خاڵی نادروست (وردی خراپتر لە [maxAccuracy] مەتر) لە دووری و هێڵی ڕێڕەو دەرهێنراوە.
import 'package:latlong2/latlong.dart';

import 'attendance_service.dart';

enum SegKind { stay, move, gap }

class TrackSegment {
  TrackSegment(this.kind, this.from, this.to, {this.meters = 0, this.at, this.points = const []});

  final SegKind kind;
  final DateTime from;
  DateTime to;
  double meters;

  /// ناوەندی وەستان
  LatLng? at;

  /// خاڵەکانی ئەم بەشە (بۆ هێڵی سەر نەخشە)
  List<TrackPoint> points;

  int get minutes => to.difference(from).inMinutes;
}

class TrackTimeline {
  TrackTimeline(this.segments, this.good);

  final List<TrackSegment> segments;

  /// خاڵە دروستەکان (بۆ هێڵ و دووری)
  final List<TrackPoint> good;

  double get meters => segments.where((s) => s.kind == SegKind.move).fold(0.0, (a, s) => a + s.meters);
  int get stopMinutes => segments.where((s) => s.kind == SegKind.stay).fold(0, (a, s) => a + s.minutes);
  int get stops => segments.where((s) => s.kind == SegKind.stay).length;
  int get gapMinutes => segments.where((s) => s.kind == SegKind.gap).fold(0, (a, s) => a + s.minutes);
  int get moveMinutes => segments.where((s) => s.kind == SegKind.move).fold(0, (a, s) => a + s.minutes);
}

const _d = Distance();
double _m(TrackPoint a, TrackPoint b) => _d.as(LengthUnit.Meter, LatLng(a.lat, a.lng), LatLng(b.lat, b.lng));

/// [gapMinutes]: لە نێوان دوو خاڵدا زیاتر لەمە ← بۆشایی
TrackTimeline buildTimeline(
  List<TrackPoint> all, {
  int gapMinutes = 45,
  double stayRadius = 50,
  int stayMinutes = 5,
  double maxAccuracy = 50,
}) {
  final pts = [...all]..sort((a, b) => a.at.compareTo(b.at));
  bool ok(TrackPoint p) => p.accuracy == null || p.accuracy! <= maxAccuracy;
  final good = [for (final p in pts) if (ok(p)) p];
  final segs = <TrackSegment>[];
  if (pts.isEmpty) return TrackTimeline(segs, good);

  // ١) بۆشاییەکان لە هەموو خاڵەکاندا (تەنانەت نادروستەکان، چونکە کاتیان ڕاستە)
  final gaps = <(DateTime, DateTime)>[];
  for (var i = 1; i < pts.length; i++) {
    if (pts[i].at.difference(pts[i - 1].at).inMinutes > gapMinutes) gaps.add((pts[i - 1].at, pts[i].at));
  }
  bool crossesGap(DateTime a, DateTime b) => gaps.any((g) => !g.$1.isBefore(a) && !g.$2.isAfter(b));

  // ٢) وەستان و جووڵە لە خاڵە دروستەکاندا
  var i = 0;
  TrackSegment? move;
  void closeMove() {
    if (move != null && move!.points.length > 1) segs.add(move!);
    move = null;
  }

  while (i < good.length) {
    // هەوڵ: وەستانێک لەم خاڵەوە دەست پێدەکات؟
    var j = i;
    var lat = good[i].lat, lng = good[i].lng;
    while (j + 1 < good.length &&
        !crossesGap(good[j].at, good[j + 1].at) &&
        _d.as(LengthUnit.Meter, LatLng(lat, lng), LatLng(good[j + 1].lat, good[j + 1].lng)) <= stayRadius) {
      j++;
      // ناوەندی وەستان: تێکڕای خاڵەکان
      final n = j - i + 1;
      lat = lat + (good[j].lat - lat) / n;
      lng = lng + (good[j].lng - lng) / n;
    }
    if (j > i && good[j].at.difference(good[i].at).inMinutes >= stayMinutes) {
      if (move != null) move!.points.add(good[i]);
      closeMove();
      segs.add(TrackSegment(SegKind.stay, good[i].at, good[j].at, at: LatLng(lat, lng), points: good.sublist(i, j + 1)));
      i = j;
      // دوای وەستان، جووڵە لە کۆتا خاڵی وەستانەوە دەست پێدەکات
      if (i + 1 < good.length && !crossesGap(good[i].at, good[i + 1].at)) {
        move = TrackSegment(SegKind.move, good[i].at, good[i].at, points: [good[i]]);
      }
      i++;
      continue;
    }
    // جووڵە
    final p = good[i];
    if (move != null && crossesGap(move!.to, p.at)) closeMove();
    if (move == null) {
      move = TrackSegment(SegKind.move, p.at, p.at, points: [p]);
    } else {
      move!.meters += _m(move!.points.last, p);
      move!.to = p.at;
      move!.points.add(p);
    }
    i++;
  }
  closeMove();
  for (final g in gaps) {
    segs.add(TrackSegment(SegKind.gap, g.$1, g.$2));
  }
  segs.sort((a, b) {
    final c = a.from.compareTo(b.from);
    return c != 0 ? c : a.kind.index.compareTo(b.kind.index);
  });
  return TrackTimeline(segs, good);
}
