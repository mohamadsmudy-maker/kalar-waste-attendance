// Android/iOS: ML Kit ڕووخسارەکە دەدۆزێتەوە ← بڕین ← ١١٢×١١٢ ← MobileFaceNet ← ١٩٢ ژمارە
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

const _model = 'assets/models/mobilefacenet.tflite';
const _size = 112;

Interpreter? _interpreter;

Future<Interpreter> _load() async =>
    _interpreter ??= await Interpreter.fromAsset(_model, options: InterpreterOptions()..threads = 2);

Future<List<double>?> faceEmbeddingBytes(Uint8List bytes) async {
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/face_ref_${DateTime.now().microsecondsSinceEpoch}.jpg');
  await f.writeAsBytes(bytes, flush: true);
  try {
    return await faceEmbedding(f.path);
  } finally {
    f.delete().ignore();
  }
}

Future<List<double>?> faceEmbedding(String path) async {
  if (!Platform.isAndroid && !Platform.isIOS) return null;
  final detector = FaceDetector(options: FaceDetectorOptions(performanceMode: FaceDetectorMode.accurate, minFaceSize: 0.1));
  final List<Face> faces;
  try {
    faces = await detector.processImage(InputImage.fromFilePath(path));
  } finally {
    detector.close().ignore();
  }
  if (faces.isEmpty) return null;
  // گەورەترین ڕووخسار
  final face = faces.reduce((a, b) => a.boundingBox.width * a.boundingBox.height >= b.boundingBox.width * b.boundingBox.height ? a : b);
  final box = face.boundingBox;
  final input = await compute(_prepare, _Job(path, box.left, box.top, box.width, box.height));
  if (input == null) return null;
  final interpreter = await _load();
  final out = [List<double>.filled(192, 0)];
  interpreter.run(input.reshape([1, _size, _size, 3]), out);
  return out.first;
}

class _Job {
  const _Job(this.path, this.left, this.top, this.width, this.height);
  final String path;
  final double left, top, width, height;
}

/// (لە isolateێکی جیادا) خوێندنەوە، ڕاستکردنەوەی سووڕانەوە، بڕینی ڕووخسار، ئامادەکردن بۆ مۆدێل
Float32List? _prepare(_Job j) {
  final decoded = img.decodeImage(File(j.path).readAsBytesSync());
  if (decoded == null) return null;
  final image = img.bakeOrientation(decoded);
  // چوارگۆشە + ١٠٪ پەراوێز
  final side = math.max(j.width, j.height) * 1.1;
  final cx = j.left + j.width / 2, cy = j.top + j.height / 2;
  var x = (cx - side / 2).round(), y = (cy - side / 2).round(), s = side.round();
  x = x.clamp(0, image.width - 1);
  y = y.clamp(0, image.height - 1);
  s = math.min(s, math.min(image.width - x, image.height - y));
  if (s < 24) return null;
  final face = img.copyResize(img.copyCrop(image, x: x, y: y, width: s, height: s),
      width: _size, height: _size, interpolation: img.Interpolation.linear);
  final data = Float32List(_size * _size * 3);
  var i = 0;
  for (var py = 0; py < _size; py++) {
    for (var px = 0; px < _size; px++) {
      final p = face.getPixel(px, py);
      data[i++] = (p.r - 127.5) / 128;
      data[i++] = (p.g - 127.5) / 128;
      data[i++] = (p.b - 127.5) / 128;
    }
  }
  return data;
}
