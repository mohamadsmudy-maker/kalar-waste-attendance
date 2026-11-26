// lib/services/auth_service.dart
//
// 🔐 چوونەژوورەوە بە ژمارەی مۆبایل و پاسۆرد.
// Supabase Auth ئیمەیڵ دەوێت، بۆیە ژمارەکە دەکرێتە ئیمەیڵێکی ناوخۆیی
// (07701234567 ← 07701234567@kalar-waste.app). هیچ ئیمەیڵێک نانێردرێت؛
// لە Supabase ← Authentication ← Providers ← Email، «Confirm email» بکوژێنەوە.
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  AuthService._();

  static const _domain = 'kalar-waste.app';

  static GoTrueClient get _auth => Supabase.instance.client.auth;

  /// "+964 770 123 4567" / "0770-123-4567" → "07701234567"؛ null ئەگەر هەڵە بێت
  static String? normalizePhone(String input) {
    final western = input.replaceAllMapped(RegExp('[٠-٩۰-۹]'), (m) {
      final c = m[0]!.codeUnitAt(0);
      return '${c >= 0x06F0 ? c - 0x06F0 : c - 0x0660}';
    });
    var d = western.replaceAll(RegExp(r'\D'), '');
    if (d.startsWith('00964')) d = d.substring(5);
    if (d.startsWith('964')) d = d.substring(3);
    if (d.length == 10 && d.startsWith('7')) d = '0$d';
    return RegExp(r'^07\d{9}$').hasMatch(d) ? d : null;
  }

  static String emailFor(String phone) => '$phone@$_domain';

  static bool get signedIn => _auth.currentSession != null;

  static Stream<AuthState> get changes => _auth.onAuthStateChange;

  static Future<void> signIn(String phone, String password) =>
      _auth.signInWithPassword(email: emailFor(phone), password: password);

  /// ئەکاونتی نوێ؛ هەتا ئەدمین ڕۆڵی پێ نەدات هیچ نابینێت.
  static Future<void> signUp(String phone, String password, String name) async {
    final r = await _auth.signUp(
      email: emailFor(phone),
      password: password,
      data: {'name': name.trim(), 'phone': phone},
    );
    if (r.session == null) {
      // «Confirm email» هێشتا چالاکە؛ ئەکاونتەکە دروست بوو بەڵام چوونەژوورەوە ناکرێت
      throw const AuthException('email_not_confirmed');
    }
  }

  static Future<void> signOut() => _auth.signOut();

  /// دووبارە پشکنینی پاسۆردی بەکارهێنەری ئێستا (بۆ کارە گرنگەکان، وەک جێهێشتنی کار)
  /// true = ڕاستە، false = هەڵەیە. ئەگەر ئینتەرنێت نەبێت هەڵە (exception) دەدات.
  static Future<bool> verifyPassword(String password) async {
    final email = _auth.currentUser?.email;
    if (email == null || password.isEmpty) return false;
    try {
      await _auth.signInWithPassword(email: email, password: password);
      return true;
    } on AuthException catch (e) {
      final m = '${e.code ?? ''} ${e.message}'.toLowerCase();
      if (m.contains('invalid') || m.contains('credentials')) return false;
      rethrow;
    }
  }

  /// پەیامی کوردی بۆ هەڵەی Supabase Auth
  static String message(Object e) {
    final m = e is AuthException ? '${e.code ?? ''} ${e.message}'.toLowerCase() : '$e'.toLowerCase();
    if (m.contains('invalid login') || m.contains('invalid_credentials')) return 'ژمارە یان پاسۆرد هەڵەیە';
    if (m.contains('already registered') || m.contains('user_already_exists')) {
      return 'ئەم ژمارەیە پێشتر تۆمار کراوە — بچۆ ژوورەوە';
    }
    if (m.contains('email_not_confirmed') || m.contains('not confirmed')) {
      return 'ئەکاونت دروست کرا، بەڵام لە Supabase «Confirm email» دەبێت بکوژێنرێتەوە';
    }
    if (m.contains('password')) return 'پاسۆرد دەبێت لانیکەم ٦ پیت بێت';
    if (m.contains('socket') || m.contains('network') || m.contains('failed host')) return 'ئینتەرنێت نییە';
    return 'هەڵەیەک ڕوویدا';
  }
}
