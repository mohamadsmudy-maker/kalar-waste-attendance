// 🚛🏘️ گەڕەکی کاری ئۆتۆمبێلەکان بەپێی شەفت
import 'package:supabase_flutter/supabase_flutter.dart';

import 'offline_cache.dart';

SupabaseClient get _db => Supabase.instance.client;

/// ئۆتۆمبێلێک لە شەفتێکدا لە گەڕەکێک کار دەکات
class VehicleZone {
  const VehicleZone(this.vehicleId, this.shift, this.hood);

  final int vehicleId;
  final String shift;
  final String hood;

  factory VehicleZone.fromMap(Map<String, dynamic> m) =>
      VehicleZone((m['vehicle_id'] as num).toInt(), '${m['shift']}', '${m['hood']}');
}

class VehicleZoneService {
  VehicleZoneService._();

  static Future<List<VehicleZone>> all() async {
    final rows = await OfflineCache.fetch(
        'vehicle_zones', () => _db.from('vehicle_zones').select('vehicle_id, shift, hood').order('hood')) as List;
    return [for (final r in rows) VehicleZone.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// گەڕەکەکانی ئۆتۆمبێلێک لە شەفتێکدا جێگیر دەکات (کۆنەکان لادەبرێن)
  static Future<void> setVehicleShift(int vehicleId, String shift, Set<String> hoods) async {
    await _db.from('vehicle_zones').delete().eq('vehicle_id', vehicleId).eq('shift', shift);
    if (hoods.isEmpty) return;
    await _db.from('vehicle_zones').insert([
      for (final h in hoods) {'vehicle_id': vehicleId, 'shift': shift, 'hood': h},
    ]);
  }

  /// زیادکردن یان لابردنی یەک ئۆتۆمبێل لە گەڕەکێک
  static Future<void> toggle(int vehicleId, String shift, String hood, bool on) async {
    if (on) {
      await _db.from('vehicle_zones').upsert({'vehicle_id': vehicleId, 'shift': shift, 'hood': hood});
    } else {
      await _db.from('vehicle_zones').delete().eq('vehicle_id', vehicleId).eq('shift', shift).eq('hood', hood);
    }
  }
}

/// ڕەنگی هەر ئۆتۆمبێلێک لەسەر نەخشە
const vehicleZonePalette = [
  0xFF2E9E6B, 0xFF4F5BD5, 0xFFE08A2E, 0xFFD64550, 0xFF2F8FD8, 0xFFB5476B, 0xFF7A9A3A, 0xFF8E5BD6, 0xFF1F9AA0,
];

int vehicleZoneColor(int vehicleId) => vehicleZonePalette[vehicleId % vehicleZonePalette.length];
