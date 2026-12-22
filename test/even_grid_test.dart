import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/widgets/even_grid.dart';

void main() {
  test('هیچ ڕیزێک جێگەی بەتاڵ ناهێڵێتەوە', () {
    expect(EvenGrid.rowSizes(5, 4), [3, 2]);
    expect(EvenGrid.rowSizes(5, 2), [2, 2, 1]);
    expect(EvenGrid.rowSizes(4, 3), [2, 2]);
    expect(EvenGrid.rowSizes(6, 3), [3, 3]);
    expect(EvenGrid.rowSizes(1, 3), [1]);
    expect(EvenGrid.rowSizes(0, 3), isEmpty);
  });
}
