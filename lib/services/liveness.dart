// lib/services/liveness.dart
//
// 👁️ پشکنینی زیندوویی: دڵنیابوونەوە کە مرۆڤێکی زیندوو لەبەردەم کامێرایە، نەک
// وێنەیەکی چاپکراو یان وێنەیەک لەسەر مۆبایلێکی تر.
//
// هەنگاوەکان (سادە بۆ کرێکار):  ١) ڕاستەوخۆ سەیری کامێرا بکە  ٢) چاوەکانت بتروکێنە ← وێنە دەگیرێت.
// وێنەی چاپکراو یان وێنەی سەر مۆبایلێکی تر چاو ناتروکێنێت، بۆیە سووڕاندنی سەر پێویست نییە.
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

/// [turn] و [center] ئیتر بەکارنایەن (پشکنینەکە سادە کرایەوە)
enum LivenessStep { lookStraight, blink, turn, center, done }

class LivenessChallenge {
  LivenessChallenge({this.requireLiveness = true}) : _step = LivenessStep.lookStraight;

  /// ئەگەر false بێت تەنها پێویستی بە یەک ڕووخساری ڕوون هەیە (بێ چاوتروکاندن و سووڕاندن)
  final bool requireLiveness;

  LivenessStep _step;
  int _steady = 0;
  int _lowEyes = 0;

  /// 📷 دۆخی وێنە (هەندێک مۆبایل): وێنەکان هێواشتر دێن، بۆیە لە جیاتی تروکاندنی خێرا
  /// داوا دەکرێت چاو بۆ چرکەیەک دابخرێت تا لە وێنەیەکدا بگیرێت
  bool slow = false;
  bool _eyesClosed = false;

  /// کراوەترین ئاستی چاو کە تا ئێستا بینراوە
  double _openMax = 0;

  LivenessStep get step => _step;
  bool get done => _step == LivenessStep.done;

  /// ڕێنمایی بۆ کرێکار
  String get instruction => switch (_step) {
        LivenessStep.lookStraight => 'ڕووخسارت بخە ناو بازنەکە و ڕاستەوخۆ سەیری کامێرا بکە',
        LivenessStep.blink => slow ? 'چاوەکانت بۆ یەک چرکە دابخە، پاشان بیانکەرەوە 😌' : 'چاوەکانت بتروکێنە 😉',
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
      _openMax = 0;
      return false;
    }
    if (f.widthRatio < 0.25) {
      warning = 'مۆبایلەکە نزیکتر بکەرەوە';
      _steady = 0;
      return false;
    }
    final e = f.eyes;
    // چاوی هەر کەسێک جیاوازە (هەندێک کەس چاوی تەنگترە): کراوەترین ئاستی ئەم کەسە هەڵدەگیرێت
    // و چاوتروکاندن بەراورد بەوە دەپێورێت، نەک ژمارەیەکی جێگیر.
    if (e != null && e > _openMax) _openMax = e;
    // کەمترین سنوورەکان نزمترن بۆ ئەوانەی چاویان تەنگە یان مۆبایل لە خوارەوەی ڕووخسارە
    final closedBelow = (_openMax * 0.45).clamp(0.03, 0.25);
    final openAbove = [(_openMax * 0.7).clamp(0.1, 0.6), closedBelow + 0.06].reduce((a, b) => a > b ? a : b);
    switch (_step) {
      case LivenessStep.lookStraight:
        if (f.yaw.abs() < 18) {
          if (++_steady >= 3) {
            _steady = 0;
            _step = requireLiveness ? LivenessStep.blink : LivenessStep.done;
          }
        } else {
          warning = 'ڕاستەوخۆ سەیری کامێرا بکە';
          _steady = 0;
        }
      case LivenessStep.blink:
        if (e == null) break;
        // چاو هەمیشە «داخراو» دەردەکەوێت: زۆرجار مۆبایل لە خوارەوەی ڕووخسارە و کەسەکە سەیری خوارەوە دەکات
        _lowEyes = e < 0.15 ? _lowEyes + 1 : 0;
        if (_lowEyes >= 8 && _openMax < 0.3) {
          warning = 'مۆبایلەکە بەرز بکەرەوە بۆ ئاستی چاوت و چاوەکانت بە تەواوی بکەرەوە';
        }
        if (e < closedBelow) _eyesClosed = true;
        // چاوی کردەوە و ڕاستەوخۆ سەیری کامێرا دەکات ← هەر ئەو کاتە وێنە دەگیرێت
        if (_eyesClosed && e > openAbove) {
          if (f.yaw.abs() < 20) {
            _step = LivenessStep.done;
          } else {
            warning = 'ڕاستەوخۆ سەیری کامێرا بکە';
          }
        }
      case LivenessStep.turn:
      case LivenessStep.center:
        _step = LivenessStep.done;
      case LivenessStep.done:
        break;
    }
    return done;
  }

  /// پێشکەوتن ٠ تا ١ (بۆ بازنەی پیشاندان)
  double get progress => switch (_step) {
        LivenessStep.lookStraight => 0.15,
        LivenessStep.blink => 0.55,
        LivenessStep.turn || LivenessStep.center => 0.9,
        LivenessStep.done => 1,
      };
}
