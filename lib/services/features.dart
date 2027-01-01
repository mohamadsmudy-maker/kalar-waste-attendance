// lib/services/features.dart
//
// 🎛️ سویچەکانی سەرپەرشتیار: هەموو تایبەتمەندییەک هەڵدەکرێت/دەکوژێنرێتەوە.
// سێرڤەر خۆی ئەمانە جێبەجێ دەکات (features() و set_features() لە SQL)؛
// ئەپەکە تەنها بەپێیان دوگمەکان پیشان دەدات یان دەیانشارێتەوە.
// کۆتا وەشان لە مۆبایل هەڵدەگیرێت، بۆ ئەوەی بێ ئینتەرنێتیش کار بکات.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class Features {
  const Features([this.values = const {}]);

  final Map<String, dynamic> values;

  /// هەمان بنەڕەتی سێرڤەر
  static const defaults = <String, dynamic>{
    // قۆناغی ١ (false): تەنها چاودێر ئامادەنەبوون دەنێرێت. قۆناغی ٢ (true): کرێکار خۆی دوگمەی کار دادەگرێت.
    'self_attendance': false,
    // ڕۆژی کار لە لیستی ئامادەبوونەوە (ئامادە + هەینی/پشوو + مۆڵەت)، نەک هەمیشە ٣٠؛
    'pay_by_days': true,
    // 📅 شەممە نەهات ← هەینی پێشووی غیابە و بێ پارەیە (جگە لە ناوبازاڕ)
    'saturday_takes_friday': true,
    'location_tracking': true,
    'location_interval': 20,
    'checkin_selfie': true,
    'random_checks': true,
    'random_checks_count': 2,
    'random_check_window': 10,
    'absence_deadline': true,
    'together_alerts': true,
    'mismatch_alerts': true,
    'supervisor_requests': true,
    'supervisor_adjustments': true,
    'supervisor_map': true,
    'worker_sees_money': true,
    'worker_sees_fines': true,
    'signup': true,
    'device_lock': true,
    'leave_requests': true,
    'leave_password': true,
    'face_reference': true,
    'liveness': true,
    'supervisor_tracking': true,
    'face_match': true,
    'face_match_min': 50,
    'rest_day_overtime': false,
    'block_mock_location': true,
    'selfie_keep_days': 60,
    'stationary_check': true,
    'stationary_minutes': 20,
    // ⏰ دوای چەند خولەک لە سەرەتای کار دوگمەکە دادەخرێت و دەبێتە ئامادەنەبوو
    // (ئەگەر late_is_absent کوژاوە بێت: تەنها لە «پێداچوونەوەی هاتن»دا «درەنگ»ە)
    'late_minutes': 30,
    'late_is_absent': true,
    // 🛟 ئەگەر لە ڕێژەیەک کەمتر دەستیان پێ کردبوو، کەس خۆکار بە ئامادەنەبوو نانووسرێت و بڕیار لای سەرپەرشتیارە
    'outage_guard': true,
    'outage_percent': 50,
    // 📱 مۆبایلی نوێ: ئەو ڕۆژە لە لیستی چاودێردا دەمێنێتەوە
    'new_phone_wait': true,
    // 🏁 دەوامی جێماو لە کۆتایی شەفتدا دادەخرێت
    'auto_end': true,
    // 🔔 بیرخستنەوەی کرێکار پێش سەرەتای کار
    'start_reminders': true,
    // 🤝 دەستپێکردن بۆ کەسێک کە مۆبایلی نییە، بە مۆبایلی چاودێر
    'start_by_supervisor': true,
    'detailed_tracking': true,
    'detailed_seconds': 45,
    'track_keep_days': 30,
    'stop_radius': 15,
    // 📱 قۆناغی ٢: ئەوەی ئەپەکەی ئامادەیە بە دوگمەی کار ئامادە دەبێت؛ هەموو کەسی تر لە لیستی چاودێردایە
    'phone_auto_attendance': false,
    // 📍 ئامادەبوون تەنها لە شوێنی ناردنی تیمەکەوە (یان شوێنی تایبەتی کەسەکە)
    'attendance_point': false,
    // 🏖 داوای مۆڵەتی کرێکار سەرەتا بۆ چاودێری تیمەکەی، پاشان بۆ سەرپەرشتیار
    'leave_via_supervisor': true,
    // چەند داواکاری مۆڵەت لە مانگێکدا؛ زیاتر لەوە تەنها سەرپەرشتیار، بە هۆکارەوە
    'leave_monthly': 2,
    // 💸 غەرامەی غیاب: دوای [absence_fine_days] ڕۆژ نەهاتن لە مانگێکدا، هەر ڕۆژێک [absence_fine_amount] دینار
    'absence_fine': true,
    'absence_fine_days': 3,
    'absence_fine_amount': 5000,
    // 📣 سکاڵای کارمەندان بۆ سەرپەرشتیار
    'staff_complaints': true,
    'complaint_voice': true,
    'complaint_photo': true,
    'complaints_per_day': 5,
    // 📦 QR ـی سەرپەرشتیار «بۆ لایەنی تر»
    'pickup_qr': true,
    // ⏱ چاودێر تا دەوامی خۆی دەست پێ نەکات، لیستی ئامادەبوونی کرێکاران ناکرێتەوە (وەک ئەپی شۆفێر)
    'supervisor_duty_first': true,
    // 🔁 ڕۆژی یەک جار: دەستپێکردنی دووەم نییە، و سڕینەوەی ئەپ لە کاتی کاردا = ئامادەنەبوو
    'one_start': true,
  };

  bool on(String key) => (values[key] ?? defaults[key]) == true;
  int number(String key) => ((values[key] ?? defaults[key]) as num?)?.toInt() ?? 0;

  /// قۆناغی ٢: کرێکار و شۆفێر خۆیان «دەستپێکردنی کار» دادەگرن (شوێن، سێلفی، پشکنین).
  /// قۆناغی ١ (بنەڕەت): تەنها چاودێر ئامادەنەبوونەکان نیشانە دەکات؛ ئەپی کرێکار دوگمەی کاری تێدا نییە.
  bool get selfAttendance => on('self_attendance');

  /// 📣 سکاڵا بۆ سەرپەرشتیار: دوگمەکە، دەنگ و وێنە، و ژمارەی ڕۆژانە
  bool get staffComplaints => on('staff_complaints');
  bool get complaintVoice => on('complaint_voice');
  bool get complaintPhoto => on('complaint_photo');
  int get complaintsPerDay => number('complaints_per_day').clamp(1, 20);

  /// 📦 QR ـی «بۆ لایەنی تر» (هەتاهەتاییە)
  bool get pickupQr => on('pickup_qr');
  bool get supervisorDutyFirst => on('supervisor_duty_first');

  /// 📱 قۆناغی ٢: ئامادەبوونی ئەوەی ئەپەکەی ئامادەیە لە دوگمەی «دەستپێکردنی کار»ەوە دێت، نەک لە لیستی چاودێر
  bool get phoneAutoAttendance => on('phone_auto_attendance');

  /// ⏰ دوای [lateMinutes] لە سەرەتای کار دوگمەکە دادەخرێت: ئەو کەسە ئامادەنەبووە، نەک «درەنگ»
  bool get lateIsAbsent => on('late_is_absent');
  int get lateMinutes => number('late_minutes').clamp(5, 240);

  /// 🔁 کرێکار و شۆفێر بۆ هەر شەفتێک لە ڕۆژێکدا تەنها یەک جار دەست پێ دەکەن
  bool get oneStart => on('one_start');

  /// 🔔 بیرخستنەوەی کرێکار: 15 خولەک پێش سەرەتای کار، و پێش داخستنی دوگمەکە
  bool get startReminders => on('start_reminders');

  /// 🤝 چاودێر بە مۆبایلی خۆی بۆ کەسێکی تر دەست پێ دەکات
  bool get startBySupervisor => on('start_by_supervisor');

  /// 📱 مۆبایلی نوێ: تا پەسەند دەکرێت لە لیستی چاودێردایە
  bool get newPhoneWait => on('new_phone_wait');

  /// 📍 تیمێک کە شوێنی ناردنی بۆ دانراوە، تەنها لەوێوە ئامادەبوون دەنێرێت
  bool get attendancePoint => on('attendance_point');

  /// 🧮 ڕۆژی کار لە لیستی ئامادەبوونەوە: ڕۆژی بێ لیست پارەی نییە
  bool get payByDays => on('pay_by_days');

  bool get locationTracking => on('location_tracking');
  Duration get locationInterval => Duration(minutes: number('location_interval').clamp(5, 120));
  bool get checkinSelfie => on('checkin_selfie');
  bool get randomChecks => on('random_checks');
  int get randomChecksCount => number('random_checks_count').clamp(1, 5);
  int get randomCheckWindow => number('random_check_window').clamp(3, 60);
  bool get supervisorRequests => on('supervisor_requests');
  bool get supervisorAdjustments => on('supervisor_adjustments');
  bool get supervisorMap => on('supervisor_map');
  bool get workerSeesMoney => on('worker_sees_money');
  bool get workerSeesFines => on('worker_sees_fines');
  bool get signup => on('signup');
  bool get deviceLock => on('device_lock');
  bool get faceReference => on('face_reference');
  bool get leaveRequests => on('leave_requests');
  bool get leavePassword => on('leave_password');
  bool get liveness => on('liveness');

  /// 🛣 دوای ناردنی غیابات، ڕێڕەوی چاودێر تا کۆتایی شەفت تۆمار دەکرێت
  bool get supervisorTracking => on('supervisor_tracking');

  /// 🤖 بەراوردی خۆکاری سێلفی بە وێنەی سەرەکی (لەسەر مۆبایل)
  bool get faceMatch => on('face_match');

  /// لە خوار ئەم نمرەیە ← «⚠️ لەوانەیە کەسێکی تر بێت»
  int get faceMatchMin => number('face_match_min').clamp(20, 95);

  /// کارکردن لە هەینی/پشوو = ئیزافی؟ (بنەڕەت: نا — هەینی بەشێکە لە ٣٠ ڕۆژەکە)
  bool get restDayOvertime => on('rest_day_overtime');

  /// ڕێگری لە GPSی ساختە (Fake GPS)
  bool get blockMockLocation => on('block_mock_location');

  /// مۆبایل [stationaryMinutes] خولەک لە یەک شوێن وەستا ← پشکنینی یەکسەر
  bool get stationaryCheck => on('stationary_check');
  int get stationaryMinutes => number('stationary_minutes').clamp(10, 120);

  /// 🛣 ڕێڕەوی ورد بەسەر کۆڵانەکاندا (هەر [detailedSeconds] چرکە)
  bool get detailedTracking => on('detailed_tracking');
  int get detailedSeconds => number('detailed_seconds').clamp(15, 300);

  /// 🏖 مۆڵەت بە ڕێگەی چاودێر
  bool get leaveViaSupervisor => on('leave_via_supervisor');
  int get leaveMonthly => number('leave_monthly').clamp(1, 10);

  /// 📅 شەممە هەینی دەبات: ئەوەی شەممە نەیەت، هەینی پێشووشی غیابە
  bool get saturdayTakesFriday => on('saturday_takes_friday');

  /// 💸 غەرامەی غیاب
  bool get absenceFine => on('absence_fine');
  int get absenceFineDays => number('absence_fine_days').clamp(1, 15);
  int get absenceFineAmount => number('absence_fine_amount').clamp(250, 100000);

  /// سێلفی دوای چەند ڕۆژ دەسڕدرێتەوە
  int get selfieKeepDays => number('selfie_keep_days').clamp(14, 365);

  Features copyWith(String key, Object value) => Features({...values, key: value});
}

class FeatureService {
  FeatureService._();

  static const _kCache = 'features.cache';

  /// دوایین سویچەکان؛ شاشەکان گوێی لێ دەگرن
  static final ValueNotifier<Features> current = ValueNotifier(const Features());

  /// دوایین سویچە هەڵگیراوەکان، بێ چاوەڕێکردنی سێرڤەر → false = هێشتا هیچ هەڵنەگیراوە
  static Future<bool> restore() async {
    final cached = (await SharedPreferences.getInstance()).getString(_kCache);
    if (cached == null) return false;
    try {
      current.value = Features(Map<String, dynamic>.from(jsonDecode(cached) as Map));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// لە سێرڤەر وەریدەگرێت؛ بێ ئینتەرنێت کۆتا وەشانی هەڵگیراو بەکاردێت.
  static Future<Features> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      final r = await Supabase.instance.client.rpc('features').timeout(const Duration(seconds: 10));
      if (r is Map) {
        current.value = Features(Map<String, dynamic>.from(r));
        await p.setString(_kCache, jsonEncode(current.value.values));
      }
    } catch (e) {
      debugPrint('⚠️ features offline: $e');
      await restore();
    }
    return current.value;
  }

  /// تەنها سەرپەرشتیار → 'ok' | 'forbidden'
  /// 📱 چالاککردنی ئامادەبوونی خۆکاری خاوەن مۆبایل (کاتی چالاککردن هەڵدەگیرێت)
  static Future<String> setPhoneAuto(bool on) async {
    final r = await Supabase.instance.client.rpc('set_phone_auto', params: {'p_on': on});
    if ('$r' == 'ok') await load();
    return '$r';
  }

  /// 💸 غەرامەی غیابی ئەم مانگە دووبارە دەژمێردرێتەوە (دوای گۆڕینی سویچ یان بڕ)
  static Future<void> refreshFines() async {
    try {
      await Supabase.instance.client.rpc('absence_fines_refresh');
    } catch (e) {
      debugPrint('⚠️ absence fines: $e');
    }
  }

  static Future<String> save(Map<String, dynamic> values) async {
    final r = await Supabase.instance.client.rpc('set_features', params: {'p_values': values});
    if ('$r' == 'ok') await load();
    return '$r';
  }
}
