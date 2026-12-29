// lib/services/auth_service.dart
//
// 🔐 چوونەژوورەوە بە ژمارەی مۆبایل و پاسۆرد.
// Supabase Auth ئیمەیڵ دەوێت، بۆیە ژمارەکە دەکرێتە ئیمەیڵێکی ناوخۆیی
// (07701234567 ← 07701234567@kalar-waste.app). هیچ ئیمەیڵێک نانێردرێت؛
// لە Supabase ← Authentication ← Providers ← Email، «Confirm email» بکوژێنەوە.
import 'package:supabase_flutter/supabase_flutter.dart';

import 'digits.dart';
import 'my_starts.dart';
import 'offline_cache.dart';
import 'push_service.dart';
import 'start_reminders.dart';

/// دانیشتنی چوونەژوورەوە، وەک بنەڕەتی Supabase. بێ ئینتەرنێت پاکێجەکە هەر ١٠ چرکە جارێک
/// هەمان دانیشتن دەداتەوە؛ لێرە تەنها کاتێک دەنووسرێت کە گۆڕابێت.
class SessionStorage extends SharedPreferencesLocalStorage {
  /// ناوەکە دەبێت هەر ئەوەی بنەڕەتی بێت، دەنا هەمووان دەچنە دەرەوە
  SessionStorage(String url) : super(persistSessionKey: 'sb-${Uri.parse(url).host.split('.').first}-auth-token');

  String? _last;

  @override
  Future<void> persistSession(String persistSessionString) async {
    if (persistSessionString == _last) return;
    _last = persistSessionString;
    await super.persistSession(persistSessionString);
  }

  @override
  Future<void> removePersistedSession() async {
    _last = null;
    await super.removePersistedSession();
  }
}

class AuthService {
  AuthService._();

  static const _domain = 'kalar-waste.app';

  static GoTrueClient get _auth => Supabase.instance.client.auth;

  /// "+964 770 123 4567" / "0770-123-4567" → "07701234567"؛ null ئەگەر هەڵە بێت
  static String? normalizePhone(String input) {
    var d = latinDigits(input).replaceAll(RegExp(r'\D'), '');
    if (d.startsWith('00964')) d = d.substring(5);
    if (d.startsWith('964')) d = d.substring(3);
    if (d.length == 10 && d.startsWith('7')) d = '0$d';
    return RegExp(r'^07\d{9}$').hasMatch(d) ? d : null;
  }

  static String emailFor(String phone) => '$phone@$_domain';

  static bool get signedIn => _auth.currentSession != null;

  static Stream<AuthState> get changes => _auth.onAuthStateChange;

  static Future<void> signIn(String phone, String password) => _withPassword(emailFor(phone), password);

  static bool _wrongPassword(AuthException e) {
    final m = '${e.code ?? ''} ${e.message}'.toLowerCase();
    return m.contains('invalid') || m.contains('credentials');
  }

  /// پاسۆردەکە وەک نووسراوە. ئەگەر هەڵە بوو و ژمارەی کوردیی تێدابوو، بە لاتینیش دەپشکنرێت:
  /// پاسۆردی سەر کارت بە «123» چاپکراوە، بەڵام کیبۆردی کوردی «١٢٣» دەنووسێت.
  static Future<void> _withPassword(String email, String password) async {
    try {
      await _auth.signInWithPassword(email: email, password: password);
    } on AuthException catch (e) {
      final latin = latinDigits(password);
      if (latin == password || !_wrongPassword(e)) rethrow;
      await _auth.signInWithPassword(email: email, password: latin);
    }
  }

  /// 🔳 چوونەژوورەوە بە QR ی سەر کارتی کرێکار (Edge function «qr-login»).
  /// → null = سەرکەوتوو، 'invalid' = کارتەکە کۆنە/هەڵەیە، 'network' = ئینتەرنێت نییە
  static Future<String?> signInWithQr(String qr) async {
    if (!isLoginQr(qr)) return 'invalid';
    try {
      final r = await Supabase.instance.client.functions.invoke('qr-login', body: {'qr': qr.trim()});
      final hash = r.data is Map ? (r.data as Map)['token_hash'] as String? : null;
      if (hash == null) return 'invalid';
      await _auth.verifyOTP(type: OtpType.email, tokenHash: hash);
      return null;
    } on FunctionException catch (e) {
      return e.status == 400 || e.status == 401 ? 'invalid' : 'network';
    } on AuthException {
      return 'invalid';
    } catch (_) {
      return 'network';
    }
  }

  /// شێوەی QR ی کارت: KWA1: + ٣٢ پیت
  static bool isLoginQr(String s) => RegExp(r'^KWA1:[A-Za-z0-9_-]{32}$').hasMatch(s.trim());

  /// ئەکاونتی نوێ؛ هەتا سەرپەرشتیار ڕۆڵی پێ نەدات هیچ نابینێت.
  static Future<void> signUp(String phone, String password, String name) async {
    final r = await _auth.signUp(
      email: emailFor(phone),
      password: latinDigits(password),
      data: {'name': name.trim(), 'phone': phone},
    );
    if (r.session == null) {
      // «Confirm email» هێشتا چالاکە؛ ئەکاونتەکە دروست بوو بەڵام چوونەژوورەوە ناکرێت
      throw const AuthException('email_not_confirmed');
    }
  }

  static Future<void> signOut() async {
    // زانیاریی هەڵگیراوی ئەم بەکارهێنەرە (بێ ئینتەرنێت) دەسڕدرێتەوە
    await OfflineCache.clearUser();
    // کاتەکان و بیرخستنەوەکانی ئەم کەسە لەسەر مۆبایلەکە نامێننەوە
    MyStarts.current.value = null;
    await StartReminders.clear();
    // ئەم مۆبایلە ئیتر ئاگادارکردنەوەی سەرپەرشتیار وەرناگرێت
    await PushService.stop();
    await _auth.signOut();
  }

  /// دووبارە پشکنینی پاسۆردی بەکارهێنەری ئێستا (بۆ کارە گرنگەکان، وەک جێهێشتنی کار)
  /// true = ڕاستە، false = هەڵەیە. ئەگەر ئینتەرنێت نەبێت هەڵە (exception) دەدات.
  static Future<bool> verifyPassword(String password) async {
    final email = _auth.currentUser?.email;
    if (email == null || password.isEmpty) return false;
    try {
      await _withPassword(email, password);
      return true;
    } on AuthException catch (e) {
      if (_wrongPassword(e)) return false;
      rethrow;
    }
  }

  /// 🔑 گۆڕینی پاسۆردی خۆی: سەرەتا پاسۆردی ئێستا دەپشکنرێت.
  /// → 'ok' | 'wrong' (پاسۆردی ئێستا هەڵەیە) | 'weak' | 'same' | 'network'
  static Future<String> changePassword(String current, String next) async {
    try {
      if (!await verifyPassword(current)) return 'wrong';
      if (latinDigits(current) == latinDigits(next)) return 'same';
      await _auth.updateUser(UserAttributes(password: latinDigits(next)));
      return 'ok';
    } on AuthException catch (e) {
      final m = '${e.code ?? ''} ${e.message}'.toLowerCase();
      if (m.contains('same')) return 'same';
      if (m.contains('weak') || m.contains('pwned') || m.contains('leaked') || m.contains('characters')) return 'weak';
      return 'network';
    } catch (_) {
      return 'network';
    }
  }

  /// ئەم ژمارەیە ئەکاونتی هەیە (زۆرجار سەرپەرشتیار بە کارت دروستی کردووە)
  static bool alreadyExists(Object e) {
    final m = e is AuthException ? '${e.code ?? ''} ${e.message}'.toLowerCase() : '$e'.toLowerCase();
    return m.contains('already registered') || m.contains('user_already_exists');
  }

  /// پەیامی کوردی بۆ هەڵەی Supabase Auth
  static String message(Object e) {
    final m = e is AuthException ? '${e.code ?? ''} ${e.message}'.toLowerCase() : '$e'.toLowerCase();
    if (m.contains('invalid login') || m.contains('invalid_credentials')) return 'ژمارە یان پاسۆرد هەڵەیە';
    if (m.contains('already registered') || m.contains('user_already_exists')) {
      return 'ئەکاونتت پێشتر بۆ دروست کراوە — بە پاسۆردی سەر کارتەکەت بچۆ ژوورەوە';
    }
    if (m.contains('email_not_confirmed') || m.contains('not confirmed')) {
      return 'ئەکاونت دروست کرا، بەڵام لە Supabase «Confirm email» دەبێت بکوژێنرێتەوە';
    }
    if (m.contains('email_provider_disabled') || m.contains('email logins are disabled') || m.contains('email signups are disabled')) {
      return 'لە Supabase چوونەژوورەوە بە Email کوژاوەتەوە: Authentication ← Sign In / Providers ← Email ← «Enable Email provider» هەڵبکە (تەنها «Confirm email» بکوژێنەوە)';
    }
    if (m.contains('rate limit') || m.contains('over_email_send_rate_limit')) {
      return 'Supabase ئیمەیڵ نانێرێت: لە Authentication ← Sign In / Providers ← Email، «Confirm email» بکوژێنەوە، پاشان چەند خولەکێک چاوەڕێ بکە';
    }
    if (m.contains('invalid api key') || m.contains('no api key') || m.contains('jwt') || m.contains('apikey')) {
      return 'کلیلی Supabase هەڵەیە: لە supabase_config.json کلیلی anon / publishable دابنێ';
    }
    if (m.contains('database error') || m.contains('unexpected_failure')) {
      return 'داتابەیس ئامادە نییە: فایلی migration (attendance.sql) لە Supabase ← SQL Editor ڕەن بکە';
    }
    if (m.contains('signup') && (m.contains('disabled') || m.contains('not allowed'))) {
      return 'دروستکردنی ئەکاونت لە Supabase ناچالاکە: Authentication ← Sign In / Providers ← «Allow new users to sign up» هەڵبکە';
    }
    if (m.contains('email_address_invalid') || m.contains('email address') && m.contains('invalid')) {
      return 'Supabase هەوڵی ناردنی ئیمەیڵ دەدات: لە Authentication ← Sign In / Providers ← Email، «Confirm email» بکوژێنەوە';
    }
    if (m.contains('weak_password') || m.contains('password should') || m.contains('password must')) {
      return 'پاسۆرد دەبێت لانیکەم 6 پیت بێت';
    }
    if (m.contains('socket') || m.contains('network') || m.contains('failed host') || m.contains('clientexception')) {
      return 'ئینتەرنێت نییە، یان SUPABASE_URL هەڵەیە';
    }
    // نەناسراو: هۆکارە ڕاستەقینەکەش پیشان بدە بۆ چارەسەرکردن
    final raw = e is AuthException ? '${e.code ?? ''} ${e.message}'.trim() : '$e';
    return 'هەڵەیەک ڕوویدا: ${raw.length > 160 ? raw.substring(0, 160) : raw}';
  }
}
