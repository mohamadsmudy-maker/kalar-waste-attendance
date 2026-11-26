// lib/screens/face_capture_screen.dart
//
// 📸 گرتنی سێلفی بە پشکنینی زیندوویی (Google ML Kit، بێ ئینتەرنێت).
// کامێرای پێشەوە دەکرێتەوە، کرێکار ڕێنماییەکان جێبەجێ دەکات (سەیرکردن،
// چاوتروکاندن، سووڕاندنی سەر) و وێنە خۆکارانە دەگیرێت.
//
// ئەگەر ئەم مۆبایلە پشتگیری نەکات (کامێرا یان ML Kit کار نەکات)، دەتوانرێت
// وێنە بە شێوەی ئاسایی بگیرێت، بەڵام ئەوە وەک «زیندوویی پشکنرا نەکراوە»
// تۆمار دەکرێت و لای ئەدمین ⚠️ دەردەکەوێت.
import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image_picker/image_picker.dart';

import '../services/liveness.dart';
import 'attendance_widgets.dart';

/// ئەنجام: ڕێڕەوی وێنە و ئایا زیندوویی پشکنرا
class FaceCapture {
  const FaceCapture(this.path, {required this.liveness});

  final String path;

  /// true = چاوتروکاندن و سووڕاندنی سەر پشکنران
  final bool liveness;
}

/// سێلفی دەگرێت. [liveness]: پشکنینی زیندوویی (سویچی ئەدمین).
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
  String? _error;
  Timer? _timeout;
  bool _timedOut = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _timeout?.cancel();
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
    final format = InputImageFormatValue.fromRawValue(image.format.raw as int);
    if (format == null) return null;
    if (Platform.isAndroid && format != InputImageFormat.nv21) return null;
    if (Platform.isIOS && format != InputImageFormat.bgra8888) return null;
    if (image.planes.length != 1) return null;
    final plane = image.planes.first;
    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  Future<void> _onFrame(CameraImage image) async {
    if (_busy || _capturing || _challenge.done) return;
    _busy = true;
    try {
      final input = _toInputImage(image);
      if (input == null) return;
      final faces = await _detector.processImage(input);
      // وێنەی کامێرا لە ئەندرۆید ٩٠ پلە سووڕاوە؛ پانی کورتترین لای وێنەیە
      final imgWidth = image.width < image.height ? image.width : image.height;
      final f = faces.isEmpty ? null : faces.first;
      final frame = FaceFrame(
        faces: faces.length,
        leftEye: f?.leftEyeOpenProbability,
        rightEye: f?.rightEyeOpenProbability,
        yaw: f?.headEulerAngleY ?? 0,
        widthRatio: f == null ? 0 : (f.boundingBox.width < f.boundingBox.height ? f.boundingBox.width : f.boundingBox.height) / imgWidth,
      );
      final ready = _challenge.feed(frame);
      if (mounted) setState(() {});
      if (ready) await _capture();
    } catch (e) {
      debugPrint('⚠️ face frame: $e');
    } finally {
      _busy = false;
    }
  }

  Future<void> _capture() async {
    final c = _camera;
    if (c == null || _capturing) return;
    _capturing = true;
    try {
      if (c.value.isStreamingImages) await c.stopImageStream();
      final x = await c.takePicture();
      if (mounted) Navigator.of(context).pop(FaceCapture(x.path, liveness: true));
    } catch (e) {
      debugPrint('⚠️ take picture: $e');
      _capturing = false;
      if (mounted) setState(() => _error = 'وێنە نەگیرا، دووبارە هەوڵ بدەرەوە');
    }
  }

  /// ئەگەر ئەم مۆبایلە پشتگیری نەکرد: کامێرای ئاسایی (⚠️ بۆ ئەدمین)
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

  @override
  Widget build(BuildContext context) {
    final c = _camera;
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
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, style: const TextStyle(color: Colors.white), textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: _fallback, child: const Text('کامێرای ئاسایی')),
                  ]),
                ),
              )
            : c == null || !c.value.isInitialized
                ? const Center(child: CircularProgressIndicator(color: Colors.white))
                : Stack(fit: StackFit.expand, children: [
                    Center(child: CameraPreview(c)),
                    // بازنەی ڕووخسار
                    Center(
                      child: SizedBox(
                        width: 260,
                        height: 340,
                        child: CircularProgressIndicator(
                          value: _challenge.progress,
                          strokeWidth: 6,
                          color: attGreen,
                          backgroundColor: Colors.white24,
                        ),
                      ),
                    ),
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 32,
                      child: Column(children: [
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(14)),
                          child: Column(children: [
                            Text(_challenge.instruction,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
                            if (_challenge.warning != null) ...[
                              const SizedBox(height: 6),
                              Text(_challenge.warning!,
                                  textAlign: TextAlign.center, style: const TextStyle(color: Colors.amberAccent)),
                            ],
                          ]),
                        ),
                        if (_timedOut) ...[
                          const SizedBox(height: 10),
                          TextButton(
                            onPressed: _fallback,
                            child: const Text('کار ناکات؟ کامێرای ئاسایی (⚠️ بۆ بەڕێوەبەر دیار دەبێت)',
                                style: TextStyle(color: Colors.white70)),
                          ),
                        ],
                      ]),
                    ),
                  ]),
      ),
    );
  }
}
