// test/liveness_test.dart
//
// پشکنینی زیندوویی: وێنەی چاپکراو (ڕووخسارێکی نەگۆڕ) هەرگیز تێناپەڕێت.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/face_capture_screen.dart' show yuv420ToNv21;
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
  test('YUV_420_888 with padded rows becomes NV21 (Y then V,U pairs)', () {
    // 4×2 وێنە؛ هەر ڕیزێکی Y ٦ بایتە (٢ بایتی زیادە)، U/V بە pixelStride=2 (وەک زۆربەی مۆبایلەکان)
    final y = Uint8List.fromList([1, 2, 3, 4, 0, 0, 5, 6, 7, 8, 0, 0]);
    final u = Uint8List.fromList([10, 0, 11]);
    final v = Uint8List.fromList([20, 0, 21]);
    final out = yuv420ToNv21(4, 2, [(y, 6, 1), (u, 4, 2), (v, 4, 2)]);
    expect(out, [1, 2, 3, 4, 5, 6, 7, 8, 20, 10, 21, 11]);
  });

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

  test('narrow eyes: blinking is measured against the person\'s own open eyes', () {
    const open = FaceFrame(faces: 1, leftEye: 0.35, rightEye: 0.4, yaw: 3, widthRatio: 0.4);
    const shut = FaceFrame(faces: 1, leftEye: 0.05, rightEye: 0.06, yaw: 3, widthRatio: 0.4);
    final c = LivenessChallenge();
    _run(c, [open, open, open]);
    expect(c.step, LivenessStep.blink, reason: 'eyes that are never "wide open" still pass the first step');
    _run(c, [open, shut, open]);
    expect(c.step, LivenessStep.turn);
    _run(c, [const FaceFrame(faces: 1, leftEye: 0.35, rightEye: 0.4, yaw: 24, widthRatio: 0.4), open, open]);
    expect(c.done, isTrue);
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

  test('photo mode (slow phones): asks to close the eyes for a second instead of a quick blink', () {
    final c = LivenessChallenge()..slow = true;
    expect(c.instruction, contains('ڕووخسارت'));
    for (var i = 0; i < 3; i++) {
      c.feed(const FaceFrame(faces: 1, leftEye: 0.9, rightEye: 0.9, yaw: 0, widthRatio: 0.4));
    }
    expect(c.step, LivenessStep.blink);
    expect(c.instruction, contains('یەک چرکە دابخە'));
  });

  test('phone held low: eyes look closed — asks to raise the phone, then a small blink still counts', () {
    final c = LivenessChallenge();
    FaceFrame f(double eye) => FaceFrame(faces: 1, leftEye: eye, rightEye: eye, yaw: 0, widthRatio: 0.5);
    for (var i = 0; i < 3; i++) {
      c.feed(f(0.04));
    }
    expect(c.step, LivenessStep.blink);
    for (var i = 0; i < 8; i++) {
      c.feed(f(0.04));
    }
    expect(c.warning, contains('بەرز بکەرەوە'));
    // مۆبایلی بەرز کردەوە: چاو کراوە (0.25)، تروکاند (0.05)، کردیەوە (0.25)
    c.feed(f(0.25));
    c.feed(f(0.05));
    c.feed(f(0.25));
    expect(c.step, LivenessStep.turn);
  });
}
