import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/street_coverage.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('streets are packed into upload batches', () {
    final streets = [
      for (var i = 1; i <= 5; i++)
        Street('شەقام $i', [LatLng(34.6, 45.3 + i / 1000), LatLng(34.6012345678, 45.3012345678)], i),
      const Street('بێ ژمارە', [LatLng(34.6, 45.3), LatLng(34.61, 45.31)]),
      const Street('یەک خاڵ', [LatLng(34.6, 45.3)], 99),
    ];
    final b = StreetServerSync.batches(streets, batch: 2);
    expect(b.map((x) => x.length), [2, 2, 1]);
    final first = b.first.first;
    expect(first[0], 1);
    expect(first[1], 'شەقام 1');
    expect(first[2], [34.6, 45.301, 34.601235, 45.301235]);
  });
}
