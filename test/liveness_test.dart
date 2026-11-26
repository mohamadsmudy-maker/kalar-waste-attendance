// test/liveness_test.dart
//
// پشکنینی زیندوویی: وێنەی چاپکراو (ڕووخسارێکی نەگۆڕ) هەرگیز تێناپەڕێت.
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/liveness.dart';

const _straight = FaceFrame(faces: 1, leftEye: 0.9, rightEye: 0.9, yaw: 2, widthRatio: 0.4);
const _closed = FaceFrame(faces: 1, leftEye: 0.1, rightEye: 0.1, yaw: 2, widthRatio: 0.4);
const _turned = FaceFrame(faces: 1, leftEye: 0.9, rightEye: 0.9, yaw: -32, widthRatio: 0.4);

bool _run(LivenessChallenge c, List<FaceFrame> frames) {
  var done = false;
  for (final f in frames) {
    done = c.feed(f);
  }
  return done;
}

void main() {
  test('a live person: look, blink, turn, back to center', () {
    final c = LivenessChallenge();
    expect(_run(c, [_straight, _straight, _straight]), isFalse);
    expect(c.step, LivenessStep.blink);
    expect(_run(c, [_closed, _straight]), isFalse);
    expect(c.step, LivenessStep.turn);
    expect(_run(c, [_turned]), isFalse);
    expect(c.step, LivenessStep.center);
    expect(_run(c, [_straight, _straight]), isTrue);
  });

  test('a printed photo never blinks or turns', () {
    final c = LivenessChallenge();
    expect(_run(c, List.filled(200, _straight)), isFalse);
    expect(c.step, LivenessStep.blink);
  });

  test('two faces restart the check', () {
    final c = LivenessChallenge();
    _run(c, [_straight, _straight, _straight, _closed, _straight]);
    expect(c.step, LivenessStep.turn);
    c.feed(const FaceFrame(faces: 2, widthRatio: 0.4));
    expect(c.step, LivenessStep.lookStraight);
    expect(c.warning, isNotNull);
  });

  test('face too far away is not accepted', () {
    final c = LivenessChallenge();
    _run(c, List.filled(5, const FaceFrame(faces: 1, leftEye: 0.9, rightEye: 0.9, widthRatio: 0.1)));
    expect(c.step, LivenessStep.lookStraight);
    expect(c.warning, 'مۆبایلەکە نزیکتر بکەرەوە');
  });

  test('without liveness a clear face is enough', () {
    final c = LivenessChallenge(requireLiveness: false);
    expect(_run(c, [_straight, _straight, _straight]), isTrue);
  });
}
