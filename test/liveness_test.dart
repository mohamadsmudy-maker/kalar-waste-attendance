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
const _low = FaceFrame(faces: 1, leftEye: 0.9, rightEye: 0.9, yaw: 2, widthRatio: 0.4, dy: 0.25);
const _none = FaceFrame(faces: 0);

FaceFrame _eyes(double e) => FaceFrame(faces: 1, leftEye: e, rightEye: e, yaw: 0, widthRatio: 0.4);

/// پشکنین لەگەڵ کاتژمێرێکی دەستکرد: هەر فرەیمێک ١٠٠ میلی چرکە
class _Run {
  _Run({bool requireLiveness = true}) {
    c = LivenessChallenge(requireLiveness: requireLiveness, clock: () => _t);
  }

  DateTime _t = DateTime(2026, 1, 1, 6);
  late final LivenessChallenge c;

  /// هەمان فرەیم بۆ ماوەی [ms]؛ لەگەڵ تەواوبوون دەوەستێت
  bool hold(FaceFrame f, int ms) {
    for (var i = 0; i < ms ~/ 100 && !c.done; i++) {
      _t = _t.add(const Duration(milliseconds: 100));
      c.feed(f);
    }
    return c.done;
  }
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

  test('no hurry: 1 s in the frame, close and open the eyes, then 2 s still before the photo', () {
    final r = _Run();
    r.hold(_straight, 900);
    expect(r.c.step, LivenessStep.lookStraight, reason: 'less than a second in the frame');
    r.hold(_straight, 300);
    expect(r.c.step, LivenessStep.blink);
    r.hold(_straight, 5000);
    expect(r.c.step, LivenessStep.blink, reason: 'waits as long as the person needs');
    r.hold(_closed, 1500);
    r.hold(_straight, 100);
    expect(r.c.step, LivenessStep.hold, reason: 'opening the eyes does not take the photo at once');
    expect(r.hold(_straight, 1500), isFalse);
    expect(r.c.instruction, endsWith('1'));
    expect(r.hold(_straight, 800), isTrue);
  });

  test('the head must be inside the frame', () {
    final r = _Run();
    r.hold(_low, 5000);
    expect(r.c.step, LivenessStep.lookStraight);
    expect(r.c.warning, contains('لە خوارەوەیە'));
    String? at(double dx, double dy, [double w = 0.4]) =>
        LivenessChallenge.position(FaceFrame(faces: 1, widthRatio: w, dx: dx, dy: dy));
    expect(at(0, 0), isNull);
    expect(at(0.05, 0.05), isNull);
    expect(at(0, -0.3), contains('لە سەرەوەیە'));
    expect(at(0.3, 0), contains('لە لایەکە'));
    expect(at(-0.3, 0), contains('لە لایەکە'));
    expect(at(0, 0, 0.95), contains('دوور'));
  });

  test('moving away or closing the eyes in the last step starts the 2 seconds again', () {
    for (final bad in [_low, _closed, _turned]) {
      final r = _Run();
      r.hold(_straight, 2200);
      r.hold(_closed, 500);
      r.hold(_straight, 1500);
      expect(r.c.step, LivenessStep.hold);
      expect(r.hold(bad, 3000), isFalse);
      expect(r.c.warning, isNotNull);
      expect(r.hold(_straight, 1800), isFalse, reason: 'counted from the start');
      expect(r.hold(_straight, 400), isTrue);
    }
  });

  test('a short natural blink does not restart the 2 seconds, and is never the photo moment', () {
    final r = _Run();
    r.hold(_straight, 2200);
    r.hold(_closed, 500);
    r.hold(_straight, 1900);
    expect(r.hold(_closed, 400), isFalse, reason: 'time is up but the eyes are closed');
    expect(r.hold(_straight, 100), isTrue);
  });

  test('a natural blink while reading the instruction is not counted', () {
    final r = _Run();
    r.hold(_straight, 1100);
    expect(r.c.step, LivenessStep.blink);
    r.hold(_closed, 200);
    r.hold(_straight, 2000);
    expect(r.c.step, LivenessStep.blink);
  });

  test('the taken photo is checked: closed eyes or a head outside the frame are taken again', () {
    final r = _Run();
    r.hold(_straight, 2200);
    r.hold(_closed, 500);
    expect(r.hold(_straight, 2500), isTrue);
    expect(r.c.goodPhoto(_straight), isTrue);
    expect(r.c.goodPhoto(_closed), isFalse);
    expect(r.c.goodPhoto(_low), isFalse);
    expect(r.c.goodPhoto(_none), isFalse);
    r.c.retake();
    expect(r.c.step, LivenessStep.hold, reason: 'no need to blink again');
    expect(r.c.instruction, contains('دووبارە'));
    expect(r.hold(_straight, 1500), isFalse);
    expect(r.hold(_straight, 800), isTrue);
  });

  test('the face disappears: everything starts again (nobody else can take the place)', () {
    final r = _Run();
    r.hold(_straight, 2200);
    r.hold(_closed, 500);
    r.hold(_straight, 500);
    expect(r.c.step, LivenessStep.hold);
    r.hold(_none, 500);
    r.hold(_straight, 100);
    expect(r.c.step, LivenessStep.hold, reason: 'one missed moment is forgiven');
    r.hold(_none, 2000);
    expect(r.c.step, LivenessStep.lookStraight);
  });

  test('narrow eyes: blinking is measured against the person\'s own open eyes', () {
    final r = _Run();
    r.hold(_eyes(0.37), 2200);
    expect(r.c.step, LivenessStep.blink, reason: 'eyes that are never "wide open" still pass the first step');
    r.hold(_eyes(0.05), 500);
    expect(r.hold(_eyes(0.37), 2500), isTrue);
  });

  test('a printed photo never blinks', () {
    final r = _Run();
    expect(r.hold(_straight, 60000), isFalse);
    expect(r.c.step, LivenessStep.blink);
  });

  test('two faces restart the check', () {
    final r = _Run();
    r.hold(_straight, 2200);
    r.hold(_closed, 300);
    expect(r.c.step, LivenessStep.blink);
    r.hold(const FaceFrame(faces: 2, widthRatio: 0.4), 100);
    expect(r.c.step, LivenessStep.lookStraight);
    expect(r.c.warning, isNotNull);
  });

  test('face too far away is not accepted', () {
    final r = _Run();
    r.hold(const FaceFrame(faces: 1, leftEye: 0.9, rightEye: 0.9, widthRatio: 0.1), 3000);
    expect(r.c.step, LivenessStep.lookStraight);
    expect(r.c.warning, 'مۆبایلەکە نزیکتر بکەرەوە');
  });

  test('without liveness a clear face held still is enough', () {
    final r = _Run(requireLiveness: false);
    expect(r.hold(_straight, 3500), isTrue);
  });

  test('photo mode (slow phones, a photo every second) works too', () {
    var t = DateTime(2026, 1, 1, 6);
    final c = LivenessChallenge(clock: () => t)..slow = true;
    void feed(FaceFrame f) {
      t = t.add(const Duration(milliseconds: 1000));
      c.feed(f);
    }

    feed(_straight);
    feed(_straight);
    expect(c.step, LivenessStep.blink);
    expect(c.instruction, contains('یەک چرکە دابخە'));
    feed(_closed);
    feed(_straight);
    expect(c.step, LivenessStep.hold);
    feed(_straight);
    feed(_straight);
    expect(c.done, isFalse);
    feed(_straight);
    expect(c.done, isTrue);
  });

  test('phone held low: eyes look closed — asks to raise the phone, then a small blink still counts', () {
    final r = _Run();
    r.hold(_eyes(0.04), 1200);
    expect(r.c.step, LivenessStep.blink);
    r.hold(_eyes(0.04), 1000);
    expect(r.c.warning, contains('بەرز بکەرەوە'));
    // مۆبایلی بەرز کردەوە: چاو کراوە (0.25)، داخست (0.05)، کردیەوە (0.25)
    r.hold(_eyes(0.25), 500);
    r.hold(_eyes(0.05), 300);
    expect(r.hold(_eyes(0.25), 2500), isTrue);
  });
}
