import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/face_match.dart';

void main() {
  test('face score: same → 100, opposite/unrelated → 0, threshold', () {
    final a = [1.0, 2.0, 3.0];
    expect(FaceMatch.score(a, [2.0, 4.0, 6.0]), 100);
    expect(FaceMatch.score(a, [-1.0, -2.0, -3.0]), 0);
    expect(FaceMatch.score([1.0, 0.0], [0.0, 1.0]), 0);
    expect(FaceMatch.score([1.0, 1.0], [1.0, 0.0]), 70.7);
    expect(FaceMatch.cosine([1.0], [1.0, 2.0]), 0, reason: 'different lengths');
    expect(FaceMatch.normalize([0.0, 0.0]), [0.0, 0.0]);
    expect(FaceMatch.suspicious(42, 50), isTrue);
    expect(FaceMatch.suspicious(50, 50), isFalse);
    expect(FaceMatch.suspicious(null, 50), isFalse, reason: 'not checked is not suspicious');
  });
}
