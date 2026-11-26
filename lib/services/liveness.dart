// lib/services/liveness.dart
//
// 👁️ پشکنینی زیندوویی: دڵنیابوونەوە کە مرۆڤێکی زیندوو لەبەردەم کامێرایە، نەک
// وێنەیەکی چاپکراو یان وێنەیەک لەسەر مۆبایلێکی تر.
//
// هەنگاوەکان:  ١) ڕاستەوخۆ سەیری کامێرا بکە  ٢) چاوەکانت بتروکێنە
//              ٣) سەرت بۆ لایەک بسووڕێنە  ٤) بگەڕێوە بۆ ناوەڕاست ← وێنە دەگیرێت
//
// ئەم بەشە هیچ پەیوەندییەکی بە کامێراوە نییە؛ تەنها ژمارەکانی ML Kit وەردەگرێت
// (چاوی کراوە، سووڕانی سەر، قەبارەی ڕووخسار) بۆ ئەوەی بتوانرێت تاقی بکرێتەوە.

/// زانیاری یەک فرەیم لە ML Kit
class FaceFrame {
  const FaceFrame({
    required this.faces,
    this.leftEye,
    this.rightEye,
    this.yaw = 0,
    this.widthRatio = 0,
  });

  /// چەند ڕووخسار لە وێنەکەدایە
  final int faces;

  /// ئەگەری کراوەبوونی چاو (٠ تا ١)
  final double? leftEye;
  final double? rightEye;

  /// سووڕانی سەر بۆ چەپ/ڕاست (پلە)
  final double yaw;

  /// پانی ڕووخسار بەراورد بە پانی وێنە (٠ تا ١)
  final double widthRatio;

  double? get eyes => leftEye == null || rightEye == null ? null : (leftEye! + rightEye!) / 2;
}

enum LivenessStep { lookStraight, blink, turn, center, done }

class LivenessChallenge {
  LivenessChallenge({this.requireLiveness = true}) : _step = LivenessStep.lookStraight;

  /// ئەگەر false بێت تەنها پێویستی بە یەک ڕووخساری ڕوون هەیە (بێ چاوتروکاندن و سووڕاندن)
  final bool requireLiveness;

  LivenessStep _step;
  int _steady = 0;
  bool _eyesClosed = false;

  LivenessStep get step => _step;
  bool get done => _step == LivenessStep.done;

  /// ڕێنمایی بۆ کرێکار
  String get instruction => switch (_step) {
        LivenessStep.lookStraight => 'ڕووخسارت بخە ناو بازنەکە و ڕاستەوخۆ سەیری کامێرا بکە',
        LivenessStep.blink => 'چاوەکانت بتروکێنە 😉',
        LivenessStep.turn => 'سەرت کەمێک بسووڕێنە بۆ لایەک ↔️',
        LivenessStep.center => 'بگەڕێوە بۆ ناوەڕاست و سەیری کامێرا بکە',
        LivenessStep.done => 'تەواو ✅',
      };

  /// هەڵەیەک کە پیشانی دەدرێت (یان null)
  String? warning;

  /// فرەیمێکی نوێ؛ true ئەگەر ئێستا کاتی گرتنی وێنەیە
  bool feed(FaceFrame f) {
    warning = null;
    if (f.faces == 0) {
      warning = 'هیچ ڕووخسارێک نابینرێت';
      _steady = 0;
      return false;
    }
    if (f.faces > 1) {
      warning = 'تەنها یەک کەس با لەبەردەم کامێرا بێت';
      _step = LivenessStep.lookStraight;
      _steady = 0;
      _eyesClosed = false;
      return false;
    }
    if (f.widthRatio < 0.25) {
      warning = 'مۆبایلەکە نزیکتر بکەرەوە';
      _steady = 0;
      return false;
    }
    switch (_step) {
      case LivenessStep.lookStraight:
        if (f.yaw.abs() < 12 && (f.eyes ?? 1) > 0.5) {
          if (++_steady >= 3) {
            _steady = 0;
            _step = requireLiveness ? LivenessStep.blink : LivenessStep.done;
          }
        } else {
          _steady = 0;
        }
      case LivenessStep.blink:
        final e = f.eyes;
        if (e == null) break;
        if (e < 0.25) _eyesClosed = true;
        if (_eyesClosed && e > 0.6) _step = LivenessStep.turn;
      case LivenessStep.turn:
        if (f.yaw.abs() > 25) _step = LivenessStep.center;
      case LivenessStep.center:
        if (f.yaw.abs() < 10 && (f.eyes ?? 1) > 0.6) {
          if (++_steady >= 2) _step = LivenessStep.done;
        } else {
          _steady = 0;
        }
      case LivenessStep.done:
        break;
    }
    return done;
  }

  /// پێشکەوتن ٠ تا ١ (بۆ بازنەی پیشاندان)
  double get progress => switch (_step) {
        LivenessStep.lookStraight => 0.1,
        LivenessStep.blink => 0.35,
        LivenessStep.turn => 0.6,
        LivenessStep.center => 0.85,
        LivenessStep.done => 1,
      };
}
