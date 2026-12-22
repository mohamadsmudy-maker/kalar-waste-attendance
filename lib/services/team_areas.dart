// lib/services/team_areas.dart
//
// 🗺 ناوچەی کاری هەر تیمێک (چوارچێوەیەک لەسەر نەخشە) و ئەو کرێکارانەی دەچنە دەرەوەی (سەرپەرشتیار).
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'attendance_service.dart';

/// ناوچەی کاری تیمێک
class TeamArea {
  const TeamArea(this.team, this.points, {this.updatedAt, this.updatedBy = ''});

  final String team;
  final List<LatLng> points;
  final DateTime? updatedAt;
  final String updatedBy;

  static TeamArea fromMap(Map m) => TeamArea(
    '${m['team']}',
    [
      for (final p in (m['points'] as List? ?? const []))
        if (p is List && p.length == 2) LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()),
    ],
    updatedAt: DateTime.tryParse('${m['updated_at']}')?.toLocal(),
    updatedBy: '${m['updated_by'] ?? ''}',
  );
}

/// کرێکارێک کە لەو ڕۆژەدا لە دەرەوەی ناوچەی تیمەکەی بووە
class OutsideItem {
  const OutsideItem({
    required this.workerId,
    required this.name,
    required this.team,
    required this.outPoints,
    required this.totalPoints,
    this.firstOut,
    this.lastOut,
    this.nowOutside = false,
    this.lat,
    this.lng,
  });

  final int workerId;
  final String name;
  final String team;
  final int outPoints;
  final int totalPoints;
  final DateTime? firstOut;
  final DateTime? lastOut;

  /// ئێستا (دوایین شوێنی) لە دەرەوەیە
  final bool nowOutside;
  final double? lat;
  final double? lng;

  /// چەند لە سەدی شوێنەکانی لە دەرەوە بووە
  int get percent => totalPoints == 0 ? 0 : (outPoints * 100 / totalPoints).round();

  static OutsideItem fromMap(Map m) => OutsideItem(
    workerId: (m['worker_id'] as num).toInt(),
    name: '${m['name'] ?? ''}',
    team: '${m['team'] ?? ''}',
    outPoints: (m['out_points'] as num?)?.toInt() ?? 0,
    totalPoints: (m['total_points'] as num?)?.toInt() ?? 0,
    firstOut: DateTime.tryParse('${m['first_out']}')?.toLocal(),
    lastOut: DateTime.tryParse('${m['last_out']}')?.toLocal(),
    nowOutside: m['now_outside'] == true,
    lat: (m['lat'] as num?)?.toDouble(),
    lng: (m['lng'] as num?)?.toDouble(),
  );
}

class TeamAreas {
  TeamAreas._();

  static SupabaseClient get _db => Supabase.instance.client;

  static Future<List<TeamArea>> list() async {
    final r = await _db.rpc('team_areas_list');
    return [for (final m in (r as List? ?? const [])) TeamArea.fromMap(m as Map)];
  }

  /// [points] بەتاڵ = سڕینەوە. → 'ok' | 'invalid' | 'forbidden'
  static Future<String> save(String team, List<LatLng> points) async =>
      '${await _db.rpc('save_team_area', params: {
        'p_team': team,
        'p_points': [
          for (final p in points) [p.latitude, p.longitude],
        ],
      })}';

  static Future<List<OutsideItem>> outside(DateTime date) async {
    final r = await _db.rpc('outside_area', params: {'p_date': AttendanceService.ymd(date)}) as List;
    return [for (final m in r) OutsideItem.fromMap(m as Map)];
  }
}
