// 🤖 بەراوردی خۆکاری ڕووخسار لەسەر مۆبایل (بێ ئینتەرنێت، بێ ناردنی وێنە بۆ هیچ شوێنێکی تر)
//
// مۆدێلی MobileFaceNet (assets/models/mobilefacenet.tflite — مۆڵەتی BSD-3، بڕوانە
// assets/models/LICENSE-mobilefacenet.txt) لە هەر ڕووخسارێک ١٩٢ ژمارە دەردەهێنێت.
// سێلفی و وێنەی سەرەکی بەراورد دەکرێن ← نمرەیەکی ٠–١٠٠.
// نمرەکە تەنها ئاگادارکردنەوەیە بۆ سەرپەرشتیار؛ هیچ سزایەک خۆکار نییە.
// لە وێب کار ناکات (null دەگەڕێنێتەوە).
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'attendance_service.dart';
import 'face_match/embed_stub.dart' if (dart.library.io) 'face_match/embed_io.dart' as impl;
import 'features.dart';

class FaceMatch {
  FaceMatch._();

  static const _kRef = 'face.ref.';

  /// L2 normalize
  static List<double> normalize(List<double> v) {
    var sum = 0.0;
    for (final x in v) {
      sum += x * x;
    }
    final n = math.sqrt(sum);
    if (n == 0 || n.isNaN) return List.filled(v.length, 0);
    return [for (final x in v) x / n];
  }

  /// cosine similarity (−١ … ١)
  static double cosine(List<double> a, List<double> b) {
    if (a.length != b.length || a.isEmpty) return 0;
    final x = normalize(a), y = normalize(b);
    var dot = 0.0;
    for (var i = 0; i < x.length; i++) {
      dot += x[i] * y[i];
    }
    return dot;
  }

  /// نمرە ٠–١٠٠ (یەک دەدیمی دوای خاڵ)
  static double score(List<double> a, List<double> b) => (cosine(a, b) * 1000).round().clamp(0, 1000) / 10;

  /// ئایا ئەم نمرەیە گومانلێکراوە؟
  static bool suspicious(double? score, int min) => score != null && score < min;

  /// ئایا لەم مۆبایلەدا کار دەکات و سەرپەرشتیار چالاکی کردووە؟
  static bool get enabled => !kIsWeb && FeatureService.current.value.faceMatch;

  /// دوای ناردنی وێنەی سەرەکی: پەنجەمۆرەکەی لەسەر مۆبایل هەڵدەگیرێت
  static Future<void> rememberRef(int workerId, String refPath, String imagePath) async {
    if (!enabled) return;
    try {
      final e = await impl.faceEmbedding(imagePath);
      if (e != null) await _save(workerId, refPath, e);
    } catch (e) {
      debugPrint('⚠️ face ref embedding: $e');
    }
  }

  /// 📴 پێشوەختە: پەنجەمۆری وێنەی سەرەکی لەسەر مۆبایل هەڵدەگرێت تا بێ ئینتەرنێتیش بەراورد بکرێت
  static Future<void> warmUp(int? workerId, String? refPath) async {
    if (!enabled || workerId == null || refPath == null) return;
    try {
      await _reference(workerId, refPath);
    } catch (e) {
      debugPrint('⚠️ face warm-up: $e');
    }
  }

  /// سێلفی بە وێنەی سەرەکی بەراورد دەکات ← ٠–١٠٠، یان null (ڕووخسار نەدۆزرایەوە، وێب، هەڵە، ...)
  static Future<double?> compare({required int? workerId, required String? refPath, required String selfiePath}) async {
    if (!enabled || workerId == null || refPath == null) return null;
    try {
      return await _compare(workerId, refPath, selfiePath).timeout(const Duration(seconds: 12));
    } catch (e) {
      debugPrint('⚠️ face match: $e');
      return null;
    }
  }

  static Future<double?> _compare(int workerId, String refPath, String selfiePath) async {
    final ref = await _reference(workerId, refPath);
    if (ref == null) return null;
    final selfie = await impl.faceEmbedding(selfiePath);
    if (selfie == null) return null;
    return score(ref, selfie);
  }

  static Future<List<double>?> _reference(int workerId, String refPath) async {
    final kept = await _load(workerId, refPath);
    if (kept != null) return kept;
    // نەبوو (ئەپ دووبارە دامەزرا، مۆبایلی نوێ): وێنەی سەرەکی دادەگرێت
    final ref = await impl.faceEmbeddingBytes(await AttendanceService.downloadFaceRef(refPath));
    if (ref != null) await _save(workerId, refPath, ref);
    return ref;
  }

  static Future<void> _save(int workerId, String refPath, List<double> e) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('$_kRef$workerId', jsonEncode({'path': refPath, 'e': e}));
  }

  static Future<List<double>?> _load(int workerId, String refPath) async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('$_kRef$workerId');
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      if (m['path'] != refPath) return null; // وێنەی سەرەکی گۆڕاوە
      return [for (final x in m['e'] as List) (x as num).toDouble()];
    } catch (_) {
      return null;
    }
  }
}
