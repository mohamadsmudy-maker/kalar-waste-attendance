// lib/screens/face_capture_screen.dart
//
// 📸 گرتنی سێلفی بە پشکنینی زیندوویی (Google ML Kit، بێ ئینتەرنێت).
// کامێرای پێشەوە دەکرێتەوە، کرێکار ڕێنماییەکان جێبەجێ دەکات (سەر لە ناو چێوەکە،
// داخستن و کردنەوەی چاو، پاشان 2 چرکە جێگیری) و وێنە خۆکارانە دەگیرێت.
// وێنە گیراوەکە دەپشکنرێت؛ ئەگەر چاو داخراو بێت یان سەر لە ناوەڕاست نەبێت، دووبارە دەگیرێتەوە.
//
// ئەگەر ئەم مۆبایلە پشتگیری نەکات (کامێرا یان ML Kit کار نەکات)، دەتوانرێت
// وێنە بە شێوەی ئاسایی بگیرێت، بەڵام ئەوە وەک «زیندوویی پشکنرا نەکراوە»
// تۆمار دەکرێت و لای سەرپەرشتیار ⚠️ دەردەکەوێت.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image_picker/image_picker.dart';

import '../services/liveness.dart';
import 'attendance_widgets.dart';
import '../theme.dart';

/// ئەنجام: ڕێڕەوی وێنە و ئایا زیندوویی پشکنرا
class FaceCapture {
  const FaceCapture(this.path, {required this.liveness});

  final String path;

  /// true = چاوتروکاندن پشکنرا
  final bool liveness;
}

/// 📷 وێنەی کەسێکی تر (چاودێر یان شۆفێر بۆی دەستی پێ دەکات): کامێرای پشتەوە، بێ پشکنینی زیندوویی.
/// null = پاشگەز بووەوە یان کامێرا کار ناکات
Future<String?> capturePerson() async {
  try {
    final x = await ImagePicker().pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.rear,
      maxWidth: 720,
      imageQuality: 62,
    );
    return x?.path;
  } catch (e) {
    debugPrint('⚠️ camera: $e');
    return null;
  }
}

/// سێلفی دەگرێت. [liveness]: پشکنینی زیندوویی (سویچی سەرپەرشتیار).
Future<FaceCapture?> captureFace(BuildContext context, {required bool liveness, String title = 'سێلفی'}) async {
  if (!liveness) {
    // تەنها کامێرای ڕاستەوخۆ، بێ پشکنین
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 720,
        imageQuality: 62,
      );
      return x == null ? null : FaceCapture(x.path, liveness: false);
    } catch (e) {
      debugPrint('⚠️ camera: $e');
      return null;
    }
  }
  return Navigator.of(context).push<FaceCapture>(
    MaterialPageRoute(fullscreenDialog: true, builder: (_) => FaceCaptureScreen(title: title)),
  );
}

class FaceCaptureScreen extends StatefulWidget {
  const FaceCaptureScreen({super.key, this.title = 'سێلفی'});

  final String title;

  @override
  State<FaceCaptureScreen> createState() => _FaceCaptureScreenState();
}

class _FaceCaptureScreenState extends State<FaceCaptureScreen> {
  CameraController? _camera;
  CameraDescription? _desc;
  final _detector = FaceDetector(
    options: FaceDetectorOptions(enableClassification: true, performanceMode: FaceDetectorMode.fast),
  );
  final _challenge = LivenessChallenge();
  bool _busy = false;
  bool _capturing = false;

  /// چەند جار وێنە گیراوەکە باش نەبووە
  int _bad = 0;
  static const _maxRetakes = 3;
  String? _error;
  Timer? _timeout;
  bool _timedOut = false;
  int _badFrames = 0;

  /// 📷 دۆخی وێنە: ئەگەر ئەم مۆبایلە فرەیمی ڕاستەوخۆ نەدات بە ML Kit (InputImageConverterError)،
  /// ئەپ خۆکار هەر جارێک وێنەیەکی بچووک دەگرێت و لە فایلەکەوە دەیپشکنێت
  bool _photoMode = false;
  int _convErrors = 0;

  // 🩺 زانیاری بۆ دۆزینەوەی کێشە (دوای چەند چرکەیەک لە خوارەوە دەردەکەوێت)
  int _frames = 0;
  int _processed = 0;
  String _last = '';
  String? _lastError;
  bool _showDiag = false;
  String _size = '';
  Timer? _diagTimer;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _diagTimer?.cancel();
    final c = _camera;
    _camera = null;
    if (c != null) {
      if (c.value.isStreamingImages) c.stopImageStream().catchError((_) {});
      c.dispose();
    }
    _detector.close();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      final cams = await availableCameras();
      final front = cams.where((c) => c.lensDirection == CameraLensDirection.front).firstOrNull ?? cams.first;
      final c = CameraController(
        front,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888,
      );
      await c.initialize();
      if (!mounted) {
        c.dispose();
        return;
      }
      _desc = front;
      setState(() => _camera = c);
      await c.startImageStream(_onFrame);
      _diagTimer = Timer(const Duration(seconds: 8), () {
        if (mounted && !_challenge.done) setState(() => _showDiag = true);
      });
      _timeout = Timer(const Duration(seconds: 40), () {
        if (mounted && !_challenge.done) setState(() => _timedOut = true);
      });
    } catch (e) {
      debugPrint('⚠️ face camera: $e');
      if (mounted) setState(() => _error = 'کامێرا نەکرایەوە. ڕێگە بە کامێرا بدە.');
    }
  }

  InputImage? _toInputImage(CameraImage image) {
    final desc = _desc;
    if (desc == null || image.planes.isEmpty) return null;
    final rotation = InputImageRotationValue.fromRawValue(desc.sensorOrientation) ?? InputImageRotation.rotation0deg;
    final size = Size(image.width.toDouble(), image.height.toDouble());
    if (Platform.isAndroid) {
      // زۆربەی مۆبایلەکان NV21 (یەک بەش) دەنێرن؛ هەندێکیان (CameraX) YUV_420_888 بە سێ بەش.
      // ML Kit تەنها NV21 وەردەگرێت، بۆیە سێ بەشەکە دەکەینە NV21.
      if (image.planes.length == 1) {
        return InputImage.fromBytes(
          bytes: image.planes.first.bytes,
          metadata: InputImageMetadata(
              size: size, rotation: rotation, format: InputImageFormat.nv21, bytesPerRow: image.planes.first.bytesPerRow),
        );
      }
      if (image.planes.length == 3) {
        return InputImage.fromBytes(
          bytes: yuv420ToNv21(image.width, image.height, [
            for (final p in image.planes) (p.bytes, p.bytesPerRow, p.bytesPerPixel ?? 1),
          ]),
          metadata: InputImageMetadata(size: size, rotation: rotation, format: InputImageFormat.nv21, bytesPerRow: image.width),
        );
      }
      return null;
    }
    final format = InputImageFormatValue.fromRawValue(image.format.raw as int);
    if (format != InputImageFormat.bgra8888 || image.planes.length != 1) return null;
    final plane = image.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(size: size, rotation: rotation, format: format!, bytesPerRow: plane.bytesPerRow),
    );
  }

  /// ڕووخسارەکانی ML Kit ← ژمارەکان بۆ پشکنین.
  /// مۆبایلەکە بە ستوونی دەگیرێت: پانی = کورتترین لای وێنە (لە ئەندرۆید فرەیمەکە ٩٠ پلە سووڕاوە)
  static FaceFrame _frameOf(List<Face> faces, int a, int b) {
    if (faces.isEmpty) return const FaceFrame(faces: 0);
    final w = a < b ? a : b, h = a < b ? b : a;
    final f = faces.first;
    final box = f.boundingBox;
    return FaceFrame(
      faces: faces.length,
      leftEye: f.leftEyeOpenProbability,
      rightEye: f.rightEyeOpenProbability,
      yaw: f.headEulerAngleY ?? 0,
      widthRatio: box.shortestSide / w,
      dx: box.center.dx / w - 0.5,
      dy: box.center.dy / h - 0.5,
    );
  }

  static String _describe(FaceFrame f) => 'ڕووخسار ${f.faces} • سەر ${f.yaw.toStringAsFixed(0)}° • '
      'چاو ${f.eyes?.toStringAsFixed(2) ?? '?'} • قەبارە ${f.widthRatio.toStringAsFixed(2)} • '
      'شوێن ${f.dx.toStringAsFixed(2)}، ${f.dy.toStringAsFixed(2)}';

  Future<void> _onFrame(CameraImage image) async {
    _frames++;
    _size = '${image.width}×${image.height} ${image.planes.length}p';
    if (_busy || _capturing || _challenge.done) return;
    _busy = true;
    try {
      final input = _toInputImage(image);
      if (input == null) {
        // ئەم مۆبایلە شێوەیەکی وێنەی نەناسراو دەنێرێت
        if (++_badFrames == 30 && mounted) setState(() => _timedOut = true);
        return;
      }
      // ئەگەر ML Kit وەڵام نەداتەوە، فرەیمی دواتر هەوڵ دەدرێتەوە (نەک بۆ هەمیشە ڕاوەستێت)
      final faces = await _detector.processImage(input).timeout(const Duration(seconds: 3));
      _processed++;
      final frame = _frameOf(faces, image.width, image.height);
      _last = _describe(frame);
      final ready = _challenge.feed(frame);
      if (mounted) setState(() {});
      if (ready) await _capture();
    } catch (e) {
      debugPrint('⚠️ face frame: $e');
      _lastError = '$e'.split('\n').first;
      if (mounted && _showDiag) setState(() {});
      if ('$e'.contains('InputImageConverterError') && ++_convErrors >= 3 && !_photoMode) {
        unawaited(_switchToPhotos());
        return;
      }
      // ئەگەر ئەم مۆبایلە هەر فرەیمێک ڕەت بکاتەوە، دوگمەی کامێرای ئاسایی زوو دەردەکەوێت
      if (++_badFrames == 30 && mounted) setState(() => _timedOut = true);
    } finally {
      _busy = false;
    }
  }

  Future<void> _switchToPhotos() async {
    final c = _camera;
    if (c == null || _photoMode) return;
    _photoMode = true;
    _challenge.slow = true;
    _badFrames = 0;
    try {
      if (c.value.isStreamingImages) await c.stopImageStream();
    } catch (_) {}
    // کاتی زیاتر بۆ دۆخی وێنە
    _timeout?.cancel();
    _timedOut = false;
    _timeout = Timer(const Duration(seconds: 60), () {
      if (mounted && !_challenge.done) setState(() => _timedOut = true);
    });
    if (mounted) setState(() {});
    await _photoLoop(c);
  }

  Future<void> _photoLoop(CameraController c) async {
    while (mounted && identical(_camera, c) && !_challenge.done && !_capturing) {
      XFile x;
      try {
        x = await c.takePicture();
      } catch (e) {
        _lastError = '$e'.split('\n').first;
        if (mounted) setState(() {});
        await Future<void>.delayed(const Duration(milliseconds: 600));
        continue;
      }
      _frames++;
      var keep = false;
      try {
        final bytes = await File(x.path).readAsBytes();
        final img = await decodeImageFromList(bytes);
        final (w, h) = (img.width, img.height);
        _size = '📷 $w×$h';
        img.dispose();
        final faces = await _detector.processImage(InputImage.fromFilePath(x.path)).timeout(const Duration(seconds: 5));
        _processed++;
        final frame = _frameOf(faces, w, h);
        _last = _describe(frame);
        final ready = _challenge.feed(frame);
        if (mounted) setState(() {});
        if (ready && mounted) {
          // دوایین وێنە (ڕاستەوخۆ سەیری کامێرا دەکات) دەبێتە سێلفییەکە
          keep = true;
          _capturing = true;
          Navigator.of(context).pop(FaceCapture(x.path, liveness: true));
          return;
        }
      } catch (e) {
        debugPrint('⚠️ face photo: $e');
        _lastError = '$e'.split('\n').first;
        if (mounted) setState(() {});
      } finally {
        if (!keep) File(x.path).delete().catchError((_) => File(x.path));
      }
    }
  }

  Future<void> _capture() async {
    final c = _camera;
    if (c == null || _capturing) return;
    _capturing = true;
    try {
      if (c.value.isStreamingImages) await c.stopImageStream();
      final x = await c.takePicture();
      if (!mounted || !identical(_camera, c)) return;
      if (_bad < _maxRetakes && !await _photoOk(x.path)) {
        _bad++;
        File(x.path).delete().catchError((_) => File(x.path));
        if (!mounted || !identical(_camera, c)) return;
        _challenge.retake();
        await c.startImageStream(_onFrame);
        _capturing = false;
        if (mounted) setState(() {});
        return;
      }
      if (mounted && identical(_camera, c)) Navigator.of(context).pop(FaceCapture(x.path, liveness: true));
    } catch (e) {
      debugPrint('⚠️ take picture: $e');
      _capturing = false;
      if (mounted) setState(() => _error = 'وێنە نەگیرا، دووبارە هەوڵ بدەرەوە');
    }
  }

  /// وێنە گیراوەکە: چاو کراوە و سەر لە ناو چێوەکەدایە؟ (ئەگەر نەتوانرا بپشکنرێت، قبوڵ دەکرێت)
  Future<bool> _photoOk(String path) async {
    try {
      final img = await decodeImageFromList(await File(path).readAsBytes());
      final (w, h) = (img.width, img.height);
      img.dispose();
      final faces = await _detector.processImage(InputImage.fromFilePath(path)).timeout(const Duration(seconds: 4));
      final frame = _frameOf(faces, w, h);
      _last = _describe(frame);
      return _challenge.goodPhoto(frame);
    } catch (e) {
      debugPrint('⚠️ check photo: $e');
      return true;
    }
  }

  /// ئەگەر ئەم مۆبایلە پشتگیری نەکرد: کامێرای ئاسایی (⚠️ بۆ سەرپەرشتیار)
  Future<void> _fallback() async {
    final c = _camera;
    _camera = null;
    if (c != null) {
      if (c.value.isStreamingImages) await c.stopImageStream().catchError((_) {});
      await c.dispose();
    }
    if (!mounted) return;
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 720,
        imageQuality: 62,
      );
      if (mounted) Navigator.of(context).pop(x == null ? null : FaceCapture(x.path, liveness: false));
    } catch (e) {
      if (mounted) Navigator.of(context).pop();
    }
  }

  /// دووبارە هەوڵدان: کامێرای کۆن دادەخرێت، پاشان لە سەرەتاوە
  Future<void> _retry() async {
    _timeout?.cancel();
    _diagTimer?.cancel();
    final old = _camera;
    setState(() {
      _error = null;
      _camera = null;
      _timedOut = false;
      _showDiag = false;
    });
    _challenge.restart();
    _capturing = false;
    _bad = 0;
    if (old != null) {
      try {
        if (old.value.isStreamingImages) await old.stopImageStream();
      } catch (_) {}
      await old.dispose();
    }
    await _start();
  }

  static const _steps = [
    (LivenessStep.lookStraight, Icons.center_focus_strong_rounded, 'ناو چێوە'),
    (LivenessStep.blink, Icons.visibility_off_rounded, 'چاو داخستن'),
    (LivenessStep.hold, Icons.photo_camera_rounded, 'وێنە'),
  ];

  /// هەنگاوەکانی پشکنین لە سەرەوە: ئەوەی تەواو بووە سەوز، ئەوەی ئێستا سپی
  Widget _stepBar() {
    final cur = _challenge.step.index;
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      for (final (i, (st, icon, label)) in _steps.indexed) ...[
        if (i > 0)
          Container(width: 18, height: 2, color: st.index <= cur ? attGreen : Colors.white24),
        Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: st.index < cur ? attGreen : (st.index == cur ? Colors.white : Colors.white12),
            ),
            child: Icon(st.index < cur ? Icons.check_rounded : icon,
                size: 20, color: st.index < cur ? Colors.white : (st.index == cur ? attGreen : Colors.white54)),
          ),
          const SizedBox(height: 4),
          Text(label,
              style: TextStyle(
                  fontSize: AppText.xs,
                  color: st.index == cur ? Colors.white : Colors.white60,
                  fontWeight: st.index == cur ? FontWeight.w800 : FontWeight.w500)),
        ]),
      ],
    ]);
  }

  Widget _errorView() => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(color: Colors.white10, shape: BoxShape.circle),
              child: const Icon(Icons.no_photography_rounded, color: Colors.white70, size: 36),
            ),
            const SizedBox(height: 16),
            Text(_error!,
                style: const TextStyle(color: Colors.white, fontSize: AppText.lg, fontWeight: FontWeight.w700),
                textAlign: TextAlign.center),
            const SizedBox(height: 6),
            const Text('ئەگەر پرسیاری ڕێگەپێدانی کامێرای کرد، «ڕێگە بدە» دابگرە.',
                style: TextStyle(color: Colors.white60, fontSize: AppText.sm), textAlign: TextAlign.center),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attGreen), minimumSize: const Size.fromHeight(48)),
                onPressed: _retry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('دووبارە هەوڵ بدەرەوە'),
              ),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _fallback,
              style: TextButton.styleFrom(foregroundColor: Colors.white70),
              icon: const Icon(Icons.photo_camera_rounded, size: 18),
              label: const Text('کامێرای ئاسایی'),
            ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final c = _camera;
    final warning = _challenge.warning;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(widget.title),
        ),
        body: _error != null
            ? _errorView()
            : c == null || !c.value.isInitialized
                ? const Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      CircularProgressIndicator(color: Colors.white),
                      SizedBox(height: 14),
                      Text('کامێرا دەکرێتەوە…', style: TextStyle(color: Colors.white70)),
                    ]),
                  )
                : Stack(fit: StackFit.expand, children: [
                    Center(child: CameraPreview(c)),
                    // دەوروبەری بازنەکە تاریک دەکرێت تا ڕووخسار بخرێتە ناوی
                    const IgnorePointer(child: CustomPaint(painter: _OvalMask(Size(260, 340)))),
                    // بازنەی ڕووخسار: پێشکەوتنی پشکنین
                    Center(
                      child: SizedBox(
                        width: 260,
                        height: 340,
                        child: CircularProgressIndicator(
                          value: _challenge.progress,
                          strokeWidth: 6,
                          color: attGreen,
                          // زەرد: سەر هێشتا لە شوێنی خۆی نییە
                          backgroundColor: warning == null ? Colors.white24 : Colors.amberAccent.withValues(alpha: 0.6),
                        ),
                      ),
                    ),
                    // ڕێنمایی لە سەرەوە، لە ژێر هەنگاوەکان
                    Positioned(
                      top: 12,
                      left: 16,
                      right: 16,
                      child: Column(children: [
                        if (_challenge.requireLiveness) ...[_stepBar(), const SizedBox(height: 12)],
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                          decoration: BoxDecoration(
                            color: const Color(0xCC000000),
                            borderRadius: BorderRadius.circular(AppRadius.lg),
                            border: Border.all(color: warning == null ? Colors.white24 : Colors.amberAccent),
                          ),
                          child: Text(_challenge.instruction,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white, fontSize: AppText.xl, fontWeight: FontWeight.w900)),
                        ),
                      ]),
                    ),
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 28,
                      child: Column(children: [
                        // هەڵەی شوێن لە خوارەوە، بۆ ئەوەی ڕووخسار دانەپۆشێت
                        if (warning != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                                color: const Color(0xCC000000), borderRadius: BorderRadius.circular(AppRadius.lg)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(Icons.info_rounded, color: Colors.amberAccent, size: 20),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(warning,
                                    style: const TextStyle(
                                        color: Colors.amberAccent, fontSize: AppText.lg, fontWeight: FontWeight.w800)),
                              ),
                            ]),
                          ),
                        if (_showDiag) ...[
                          const SizedBox(height: 8),
                          Text(
                            'v8${_photoMode ? ' 📷' : ''} • $_size • فرەیم $_frames • پشکنراو $_processed'
                            '${_last.isEmpty ? '' : '\n$_last'}'
                            '${_lastError == null ? '' : '\n⚠️ $_lastError'}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white60, fontSize: AppText.xs),
                          ),
                        ],
                        if (_timedOut) ...[
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: _fallback,
                            style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white, side: const BorderSide(color: Colors.white38)),
                            icon: const Icon(Icons.photo_camera_rounded, size: 18),
                            label: const Text('کار ناکات؟ کامێرای ئاسایی (بەڕێوەبەر ئاگادار دەبێت)'),
                          ),
                        ],
                      ]),
                    ),
                  ]),
      ),
    );
  }
}

/// تاریککردنی دەرەوەی بازنەی ڕووخسار
class _OvalMask extends CustomPainter {
  const _OvalMask(this.oval);

  final Size oval;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCenter(center: size.center(Offset.zero), width: oval.width, height: oval.height);
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addOval(rect);
    canvas.drawPath(path, Paint()..color = const Color(0x8C000000));
  }

  @override
  bool shouldRepaint(_OvalMask old) => old.oval != oval;
}

/// YUV_420_888 (سێ بەش: Y، U، V) → NV21 (Y + VU بە نۆرە)
/// [planes]: (bytes, bytesPerRow, bytesPerPixel) بۆ هەر بەشێک
Uint8List yuv420ToNv21(int width, int height, List<(Uint8List, int, int)> planes) {
  final (yBytes, yStride, _) = planes[0];
  final (uBytes, uStride, uPixel) = planes[1];
  final (vBytes, vStride, vPixel) = planes[2];
  final out = Uint8List(width * height + 2 * (width ~/ 2) * (height ~/ 2));
  var i = 0;
  for (var row = 0; row < height; row++) {
    final start = row * yStride;
    out.setRange(i, i + width, yBytes, start);
    i += width;
  }
  for (var row = 0; row < height ~/ 2; row++) {
    for (var col = 0; col < width ~/ 2; col++) {
      final vi = row * vStride + col * vPixel;
      final ui = row * uStride + col * uPixel;
      out[i++] = vi < vBytes.length ? vBytes[vi] : 128;
      out[i++] = ui < uBytes.length ? uBytes[ui] : 128;
    }
  }
  return out;
}
