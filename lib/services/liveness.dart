// lib/services/liveness.dart
//
// 👁️ پشکنینی زیندوویی: دڵنیابوونەوە کە مرۆڤێکی زیندوو لەبەردەم کامێرایە، نەک
// وێنەیەکی چاپکراو یان وێنەیەک لەسەر مۆبایلێکی تر.
//
// هەنگاوەکان (سادە بۆ کرێکار، بێ پەلە):
//   ١) سەرت بخە ناوەڕاستی چێوەکە (یەک چرکە بە جێگیری)
//   ٢) چاوەکانت دابخە و بیانکەرەوە (چەند کاتت بوێت)
//   ٣) چاوت کراوە بێت و مەجووڵێ: 2… 1… ← ئینجا وێنە دەگیرێت.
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
    this.dx = 0,
    this.dy = 0,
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

  /// دووری ناوەڕاستی ڕووخسار لە ناوەڕاستی وێنە (بەشێک لە پانی/بەرزی وێنە؛ dy > 0 = لە خوارەوەیە)
  final double dx;
  final double dy;

  double? get eyes => leftEye == null || rightEye == null ? null : (leftEye! + rightEye!) / 2;
}

enum LivenessStep { lookStraight, blink, hold, done }

class LivenessChallenge {
  LivenessChallenge({this.requireLiveness = true, DateTime Function()? clock}) : _now = clock ?? DateTime.now;

  /// ئەگەر false بێت تەنها پێویستی بە یەک ڕووخساری ڕوون هەیە (بێ چاوتروکاندن)
  final bool requireLiveness;

  final DateTime Function() _now;

  /// سەر دەبێت ئەوەندە لە ناو چێوەکەدا جێگیر بێت پێش ئەوەی داوای چاوداخستن بکرێت
  static const alignFor = Duration(milliseconds: 1000);

  /// کاتی خوێندنەوەی ڕێنماییەکە: تروکاندنێکی ئاسایی لەم کاتەدا ناژمێردرێت
  static const readFor = Duration(milliseconds: 800);

  /// دوای کردنەوەی چاو: ئەوەندە بە جێگیری دەمێنێتەوە، ئینجا وێنە دەگیرێت
  static const holdFor = Duration(milliseconds: 2000);

  /// تروکاندن یان لەرزینێکی کورت ژماردنەکە ناگەڕێنێتەوە سەرەتا
  static const _forgive = Duration(milliseconds: 600);

  /// ڕووخسار ئەوەندە دیار نەبێت ← لە سەرەتاوە (با کەسێک یان وێنەیەکی تر شوێنی نەگرێتەوە)
  static const _lostFor = Duration(milliseconds: 1500);

  static const _minWidth = 0.28;

  LivenessStep _step = LivenessStep.lookStraight;
  int _lowEyes = 0;

  /// 📷 دۆخی وێنە (هەندێک مۆبایل): وێنەکان هێواشتر دێن، بۆیە داوا دەکرێت چاو بۆ چرکەیەک دابخرێت
  bool slow = false;
  bool _eyesClosed = false;

  /// کراوەترین ئاستی چاو کە تا ئێستا بینراوە
  double _openMax = 0;

  /// لە کەیەوە بە جێگیری لە ناو چێوەکەدایە (هەنگاوی ١ و ٣)
  DateTime? _since;
  DateTime? _badSince;
  DateTime? _lostSince;
  DateTime? _stepAt;
  double _held = 0;
  int _retakes = 0;

  LivenessStep get step => _step;
  bool get done => _step == LivenessStep.done;

  /// چەند چرکە ماوە بۆ گرتنی وێنە (تەنها لە هەنگاوی کۆتاییدا)
  int get countdown => ((1 - _held) * holdFor.inMilliseconds / 1000).ceil().clamp(1, 9);

  /// ڕێنمایی بۆ کرێکار
  String get instruction => switch (_step) {
        LivenessStep.lookStraight => 'سەرت بخە ناوەڕاستی چێوەکە و سەیری کامێرا بکە',
        LivenessStep.blink => slow ? 'چاوەکانت بۆ یەک چرکە دابخە، پاشان بیانکەرەوە 😌' : 'چاوەکانت دابخە، پاشان بیانکەرەوە 😌',
        LivenessStep.hold =>
          '${_retakes > 0 ? 'وێنەکە باش نەبوو، دووبارە.\n' : ''}چاوت کراوە بێت و مەجووڵێ… $countdown',
        LivenessStep.done => 'مەجووڵێ، وێنە دەگیرێت 📸',
      };

  /// هەڵەیەک کە پیشانی دەدرێت (یان null)
  String? warning;

  // چاوی هەر کەسێک جیاوازە (هەندێک کەس چاوی تەنگترە): کراوەترین ئاستی ئەم کەسە هەڵدەگیرێت
  // و چاوتروکاندن بەراورد بەوە دەپێورێت، نەک ژمارەیەکی جێگیر.
  // کەمترین سنوورەکان نزمترن بۆ ئەوانەی چاویان تەنگە یان مۆبایل لە خوارەوەی ڕووخسارە.
  double get _closedBelow => (_openMax * 0.45).clamp(0.03, 0.25);
  double get _openAbove => _max((_openMax * 0.7).clamp(0.1, 0.6), _closedBelow + 0.06);

  static double _max(double a, double b) => a > b ? a : b;

  /// چاو کراوەیە؟ (کەمێک نەرمتر لە کاتی تروکاندن؛ ئەگەر نەزانرێت بە کراوە دادەنرێت)
  bool _eyesOpen(double? e) => e == null || e >= _max((_openMax * 0.55).clamp(0.05, 0.4), _closedBelow + 0.03);

  /// شوێن و قەبارەی سەر لە ناو چێوەکەدا؛ null = باشە
  static String? position(FaceFrame f) {
    if (f.widthRatio < _minWidth) return 'مۆبایلەکە نزیکتر بکەرەوە';
    if (f.widthRatio > 0.8) return 'مۆبایلەکە کەمێک دوور بخەرەوە';
    if (f.dy > 0.13) return 'سەرت زۆر لە خوارەوەیە، بیخە ناوەڕاستی چێوەکە';
    if (f.dy < -0.13) return 'سەرت زۆر لە سەرەوەیە، بیخە ناوەڕاستی چێوەکە';
    if (f.dx.abs() > 0.15) return 'سەرت لە لایەکە، بیخە ناوەڕاستی چێوەکە';
    if (f.yaw.abs() >= 18) return 'ڕاستەوخۆ سەیری کامێرا بکە';
    return null;
  }

  /// وێنە گیراوەکە باشە؟ یەک ڕووخسار، چاوی کراوە، سەری لە ناو چێوەکەدا
  /// (کەمێک نەرمتر لە فرەیمی ڕاستەوخۆ: لە هەندێک مۆبایل وێنە کەمێک فراوانترە)
  bool goodPhoto(FaceFrame f) =>
      f.faces == 1 && f.dx.abs() <= 0.2 && f.dy.abs() <= 0.2 && f.widthRatio >= 0.2 && _eyesOpen(f.eyes);

  /// وێنە گیراوەکە باش نەبوو: تەنها هەنگاوی کۆتایی دووبارە دەبێتەوە (چاوتروکاندن نا)
  void retake() {
    _retakes++;
    _go(LivenessStep.hold);
  }

  /// لە سەرەتاوە
  void restart() {
    _go(LivenessStep.lookStraight);
    _eyesClosed = false;
    _openMax = 0;
    _lowEyes = 0;
    _retakes = 0;
    _lostSince = null;
    warning = null;
  }

  void _go(LivenessStep s) {
    _step = s;
    _stepAt = _now();
    _since = null;
    _badSince = null;
    _held = 0;
  }

  /// بە جێگیری ماوەتەوە؟ ← بەشی تەواوبوو (٠ تا ١) لە [need]
  double _steady(bool ok, DateTime now, Duration need) {
    if (!ok) _badSince ??= now;
    if (_badSince case final b? when now.difference(b) > _forgive) _since = null;
    if (!ok) return _since == null ? 0 : _held;
    _badSince = null;
    _since ??= now;
    return (now.difference(_since!).inMilliseconds / need.inMilliseconds).clamp(0.0, 1.0);
  }

  /// فرەیمێکی نوێ؛ true ئەگەر ئێستا کاتی گرتنی وێنەیە
  bool feed(FaceFrame f) {
    if (done) return true;
    final now = _now();
    _stepAt ??= now;
    warning = null;
    if (f.faces > 1) {
      restart();
      warning = 'تەنها یەک کەس با لەبەردەم کامێرا بێت';
      return false;
    }
    if (_lostSince case final l? when now.difference(l) > _lostFor) restart();
    if (f.faces == 0) {
      _lostSince ??= now;
      _held = _steady(false, now, holdFor);
      warning = 'هیچ ڕووخسارێک نابینرێت';
      return false;
    }
    _lostSince = null;
    final place = position(f);
    final e = f.eyes;
    if (e != null && f.widthRatio >= _minWidth && e > _openMax) _openMax = e;
    switch (_step) {
      case LivenessStep.lookStraight:
        warning = place;
        _held = _steady(place == null, now, alignFor);
        if (_held >= 1) _go(requireLiveness ? LivenessStep.blink : LivenessStep.hold);
      case LivenessStep.blink:
        warning = place;
        if (e == null || f.widthRatio < _minWidth) break;
        // چاو هەمیشە «داخراو» دەردەکەوێت: زۆرجار مۆبایل لە خوارەوەی ڕووخسارە و کەسەکە سەیری خوارەوە دەکات
        _lowEyes = e < 0.15 ? _lowEyes + 1 : 0;
        if (_lowEyes >= 8 && _openMax < 0.3) {
          warning = 'مۆبایلەکە بەرز بکەرەوە بۆ ئاستی چاوت و چاوەکانت بە تەواوی بکەرەوە';
        }
        if (now.difference(_stepAt!) < readFor) break;
        if (e < _closedBelow) _eyesClosed = true;
        // چاوی کردەوە ← وێنە هێشتا ناگیرێت: سەرەتا کاتی دەدرێتێ خۆی ڕێک بخات
        if (_eyesClosed && e > _openAbove) _go(LivenessStep.hold);
      case LivenessStep.hold:
        final open = _eyesOpen(e);
        warning = place ?? (open ? null : 'چاوەکانت بکەرەوە');
        final ok = place == null && open;
        _held = _steady(ok, now, holdFor);
        // تەنها لە فرەیمێکی باشدا (سەر لە ناوەڕاست، چاو کراوە) وێنە دەگیرێت
        if (ok && _held >= 1) _go(LivenessStep.done);
      case LivenessStep.done:
        break;
    }
    return done;
  }

  /// پێشکەوتن ٠ تا ١ (بۆ بازنەی پیشاندان)
  double get progress => switch (_step) {
        LivenessStep.lookStraight => 0.3 * _held,
        LivenessStep.blink => 0.35,
        LivenessStep.hold => 0.5 + 0.5 * _held,
        LivenessStep.done => 1,
      };
}
