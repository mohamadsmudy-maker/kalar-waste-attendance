import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/neighborhood_service.dart';

void main() {
  test('Kalar neighborhoods load and a point is found in the right one', () {
    final hoods = NeighborhoodService.parse(File('assets/data/kalar_neighborhoods.geojson').readAsStringSync());
    expect(hoods.length, greaterThan(50));
    expect(hoods.map((h) => h.name), contains('مامۆستایان'));
    NeighborhoodService.debugData = hoods;
    addTearDown(() => NeighborhoodService.debugData = null);
    final m = hoods.firstWhere((h) => h.name == 'مارینا');
    final c = m.center;
    expect(m.contains(c.latitude, c.longitude), isTrue);
    expect(NeighborhoodService.nameAt(c.latitude, c.longitude), isNotNull);
    expect(NeighborhoodService.nameAt(0, 0), isNull);
    expect(NeighborhoodService.nameAt(null, 45), isNull);
  });
}
