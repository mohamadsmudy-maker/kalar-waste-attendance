// lib/services/my_places.dart
//
// 🗺️ شوێنەکانی کارم: لە کوێ دەست پێ دەکەم، لە کوێ کار دەکەم و لە کوێ کۆتایی پێ دەهێنم.
// تەنها ئەوەی سەرپەرشتیار بۆی داناوە. لەسەر مۆبایل هەڵدەگیرێت، بۆیە بێ ئینتەرنێتیش دیارە.
import 'package:flutter/foundation.dart';

import 'attendance_point_service.dart';
import 'attendance_service.dart';
import 'duty_service.dart' show WorkerShift;
import 'neighborhood_service.dart';

/// ڕیزێک: یەک جۆر شوێن. [shift] تەنها کاتێک دەنووسرێت کە شەفتەکانی شوێنی جیاوازیان هەیە
class MyPlaceRow {
  const MyPlaceRow(this.kind, this.places, {this.shift = '', this.moved = false});

  final PlaceKind kind;

  /// زیاتر لە یەک: چاودێری چەند تیم، یان گواستراوەتەوە (هەردوو تیم)؛ یەکێکیان بەسە
  final List<AttendancePoint> places;
  final String shift;

  /// ئەمڕۆ لە تیمێکی ترە: شوێنە ئاساییەکەی پیشان نادرێت، دەنا دەچێتە شوێنی هەڵە
  final bool moved;
}

class MyPlaces {
  const MyPlaces({this.send = const SendPlaces(), this.end, this.work = const MyWorkPlace()});

  final SendPlaces send;
  final AttendancePoint? end;
  final MyWorkPlace work;

  /// هەر سێ شوێنەکە؛ ئەوەی نەگەیشت وەک [old] دەمێنێتەوە
  static Future<MyPlaces> load([MyPlaces old = const MyPlaces()]) async {
    Future<T> keep<T>(Future<T> Function() ask, T last) async {
      try {
        return await ask();
      } catch (e) {
        debugPrint('⚠️ my places: $e');
        return last;
      }
    }

    final send = keep(() async => await AttendancePointService.mine() ?? const SendPlaces(), old.send);
    final end = keep(AttendancePointService.myEnd, old.end);
    final work = keep(AttendancePointService.myWork, old.work);
    await NeighborhoodService.load(); // ناوی گەڕەک بۆ ئەو شوێنانەی ناویان نەنووسراوە
    return MyPlaces(send: await send, end: await end, work: await work);
  }

  /// بە ڕیزی ڕۆژەکە: دەستپێکردن، کارکردن، کۆتایی
  List<MyPlaceRow> rows(List<WorkerShift> shifts, DateTime now) {
    String names(List<WorkerShift> some) => some.length == shifts.length ? '' : some.map((s) => s.name).join('، ');

    // شەفتەکانی هەمان شوێنیان هەیە لە یەک ڕیزدا
    final same = <String, List<WorkerShift>>{};
    for (final s in shifts) {
      if (send.known(s.key) case final p when p.isNotEmpty) {
        (same[p.map((x) => x.shapeKey).join('|')] ??= []).add(s);
      }
    }
    final today = work.day == AttendanceService.ymd(now);
    final away = [
      for (final s in shifts)
        if (today && work.moved.contains(s.key)) s,
    ];
    final stay = [
      for (final s in shifts)
        if (!away.contains(s)) s,
    ];
    return [
      for (final list in same.values) MyPlaceRow(PlaceKind.send, send.known(list.first.key), shift: names(list)),
      if (work.place case final p?) ...[
        if (stay.isNotEmpty || shifts.isEmpty) MyPlaceRow(PlaceKind.work, [p], shift: names(stay)),
        if (away.isNotEmpty) MyPlaceRow(PlaceKind.work, const [], shift: names(away), moved: true),
      ],
      if (end case final p?) MyPlaceRow(PlaceKind.end, [p]),
    ];
  }
}
