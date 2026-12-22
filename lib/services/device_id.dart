// lib/services/device_id.dart
//
// 📱 ناسنامەی ئەم مۆبایلە: ژمارەیەکی هەڕەمەکی کە یەکجار دروست دەکرێت و لە
// مۆبایلەکەدا هەڵدەگیرێت. سێرڤەر ئەکاونتی کرێکار بەم ناسنامەیەوە دەبەستێتەوە
// (یەک ئەکاونت بۆ یەک مۆبایل). ئەگەر ئەپەکە بسڕێتەوە ناسنامەیەکی نوێ دروست
// دەبێت و سەرپەرشتیار دەبێت «ڕێگە بە مۆبایلی نوێ بدات».
import 'package:shared_preferences/shared_preferences.dart';

import 'duty_service.dart';

class DeviceId {
  DeviceId._();

  static const _key = 'device.id';
  static String? _cached;

  static Future<String> get() async {
    if (_cached != null) return _cached!;
    final p = await SharedPreferences.getInstance();
    var id = p.getString(_key);
    if (id == null || id.length < 16) {
      id = DutyService.newId();
      await p.setString(_key, id);
    }
    return _cached = id;
  }
}
