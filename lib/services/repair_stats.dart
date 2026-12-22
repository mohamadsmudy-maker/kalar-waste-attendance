// lib/services/repair_stats.dart
//
// 📊 ئامارى داواکاری چاککردنەوە: جۆری کێشە، ئۆتۆمبێل، تێچوو، خێرایی وەرشە، کێشەی دووبارە.
// هەموو شتێک لە لیستی داواکارییەکانەوە دەژمێردرێت (بێ داتابەیسی زیاتر).
import 'repair_request_service.dart';

/// جۆرەکانی کێشە — هەمان وشەی دوگمە خێراکانی فۆرمی شۆفێر
const repairIssueTags = ['تایە', 'بریک', 'ماتۆڕ', 'کارەبا', 'پاتری', 'هایدرۆلیک', 'زەیت'];
const repairIssueOther = 'تر';

/// جۆر/جۆرەکانی کێشەیەک لە دەقەکەیەوە (چەند جۆر دەبێت؛ ئەگەر هیچ نەبوو «تر»)
Set<String> repairIssueOf(String description) {
  final s = {for (final t in repairIssueTags) if (description.contains(t)) t};
  return s.isEmpty ? {repairIssueOther} : s;
}

class VehicleTally {
  VehicleTally(this.vehicleId, this.name);

  final int vehicleId;
  final String name;
  int count = 0, open = 0;
  num cost = 0;
}

class RepeatIssue {
  const RepeatIssue(this.vehicleId, this.vehicle, this.tag, this.count);

  final int vehicleId, count;
  final String vehicle, tag;
}

class RepairStats {
  RepairStats._();

  /// [from] = null → هەموو کات
  factory RepairStats.compute(List<RepairRequest> all, {DateTime? from}) {
    final s = RepairStats._();
    final list = [for (final r in all) if (from == null || !r.createdAt.isBefore(from)) r];
    s.total = list.length;
    final veh = <int, VehicleTally>{};
    final seenMin = <int>[];
    final fixHours = <int>[];
    final perVehicleTag = <(int, String), int>{};
    for (final r in list) {
      final t = veh.putIfAbsent(r.vehicleId, () => VehicleTally(r.vehicleId, r.vehicle));
      t.count++;
      if (r.done) {
        s.done++;
        t.cost += r.cost ?? 0;
        s.cost += r.cost ?? 0;
        if (r.doneAt != null) fixHours.add(r.doneAt!.difference(r.createdAt).inHours);
      } else if (r.rejected) {
        s.rejected++;
        final k = repairRejectReasons[r.rejectReason] ?? 'تر';
        s.rejectReasons[k] = (s.rejectReasons[k] ?? 0) + 1;
      } else if (r.pending) {
        s.pending++;
        t.open++;
      } else {
        s.accepted++;
        t.open++;
      }
      if (r.seenAt != null) seenMin.add(r.seenAt!.difference(r.createdAt).inMinutes);
      for (final tag in repairIssueOf(r.description)) {
        s.byTag[tag] = (s.byTag[tag] ?? 0) + 1;
        perVehicleTag[(r.vehicleId, tag)] = (perVehicleTag[(r.vehicleId, tag)] ?? 0) + 1;
      }
      final m = '${r.createdAt.year}-${r.createdAt.month.toString().padLeft(2, '0')}';
      s.byMonth[m] = (s.byMonth[m] ?? 0) + 1;
    }
    s.byVehicle = veh.values.toList()..sort((a, b) => b.count.compareTo(a.count));
    s.byVehicleCost = [for (final v in veh.values) if (v.cost > 0) v]..sort((a, b) => b.cost.compareTo(a.cost));
    s.avgSeenMinutes = seenMin.isEmpty ? null : seenMin.reduce((a, b) => a + b) ~/ seenMin.length;
    s.avgFixHours = fixHours.isEmpty ? null : fixHours.reduce((a, b) => a + b) ~/ fixHours.length;
    s.repeats = [
      for (final e in perVehicleTag.entries)
        if (e.value >= 2 && e.key.$2 != repairIssueOther)
          RepeatIssue(e.key.$1, veh[e.key.$1]!.name, e.key.$2, e.value),
    ]..sort((a, b) => b.count.compareTo(a.count));
    return s;
  }

  int total = 0, pending = 0, accepted = 0, done = 0, rejected = 0;
  num cost = 0;

  /// تێکڕای خولەک لە ناردن تا بینینی وەرشە
  int? avgSeenMinutes;

  /// تێکڕای کاتژمێر لە ناردن تا چاککردنەوە
  int? avgFixHours;
  List<VehicleTally> byVehicle = const [];
  List<VehicleTally> byVehicleCost = const [];
  final Map<String, int> byTag = {};
  final Map<String, int> byMonth = {};
  final Map<String, int> rejectReasons = {};
  List<RepeatIssue> repeats = const [];
}
