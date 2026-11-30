import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/track_timeline.dart';

TrackPoint p(int h, int m, double lat, double lng, {double acc = 8, String kind = 'track'}) =>
    TrackPoint(at: DateTime(2026, 11, 30, h, m), lat: lat, lng: lng, accuracy: acc, kind: kind);

void main() {
  test('the screenshot case: a bad first fix, 2 hours without location, then a short stop', () {
    final t = buildTimeline([
      p(8, 19, 34.66, 45.30, acc: 98, kind: 'start'),
      p(10, 19, 34.6297, 45.3222, acc: 5),
      p(10, 30, 34.62972, 45.32221, acc: 13, kind: 'end'),
    ]);
    expect(t.gapMinutes, 120, reason: '8:19 → 10:19 nothing arrived');
    expect(t.meters, 0, reason: 'the ±98 m point is not counted as 5.9 km of walking');
    expect(t.stops, 1);
    expect(t.stopMinutes, 11);
    expect(t.segments.map((s) => s.kind), [SegKind.gap, SegKind.stay]);
  });

  test('a detailed walk: move, stop 10 minutes, move again', () {
    final pts = <TrackPoint>[
      for (var m = 0; m < 10; m++) p(7, m, 34.6300 + m * 0.0004, 45.3200),
      for (var m = 10; m < 20; m++) p(7, m, 34.6340, 45.3200),
      for (var m = 20; m < 30; m++) p(7, m, 34.6340, 45.3200 + (m - 19) * 0.0004),
    ];
    final t = buildTimeline(pts, gapMinutes: 5);
    expect(t.segments.map((s) => s.kind), [SegKind.move, SegKind.stay, SegKind.move]);
    expect(t.stops, 1);
    expect(t.stopMinutes, greaterThanOrEqualTo(9));
    expect(t.meters, greaterThan(600));
    expect(t.gapMinutes, 0);
  });
}
