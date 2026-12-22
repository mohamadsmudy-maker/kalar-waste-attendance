// lib/services/mfa_service.dart
//
// 🔐 پاراستنی دوو هەنگاوی (2FA) بۆ سەرپەرشتیار: کۆدی ٦ ژمارەیی لە Google Authenticator.
// سێرڤەر (is_admin) سەرپەرشتیارێک کە 2FA ـی چالاکە بێ کۆدەکە وەک سەرپەرشتیار ناناسێت.
import 'package:supabase_flutter/supabase_flutter.dart';

class MfaSetup {
  const MfaSetup(this.factorId, this.uri, this.secret);
  final String factorId;
  final String uri;
  final String secret;
}

class Mfa {
  Mfa._();

  static GoTrueMFAApi get _api => Supabase.instance.client.auth.mfa;

  /// ئەم دانیشتنە پێویستی بە کۆدی 2FA ـە؟ (2FA چالاکە بەڵام هێشتا کۆد نەنووسراوە)
  static bool Function() needsCode = () {
    try {
      final l = _api.getAuthenticatorAssuranceLevel();
      return l.nextLevel == AuthenticatorAssuranceLevels.aal2 && l.currentLevel != AuthenticatorAssuranceLevels.aal2;
    } catch (_) {
      return false;
    }
  };

  /// ئایدیی فاکتەری TOTP ـی پشتڕاستکراوە (null = 2FA چالاک نییە)
  static Future<String?> Function() factor = () async {
    final f = await _api.listFactors();
    return f.totp.isEmpty ? null : f.totp.first.id;
  };

  /// دەستپێکردنی چالاککردن: QR و کلیلی نهێنی بۆ Google Authenticator
  static Future<MfaSetup> Function() enroll = () async {
    // هەر فاکتەرێکی تەواونەکراوی پێشوو لادەبرێت (ئەگەرنا enroll هەڵە دەدات)
    final all = await _api.listFactors();
    for (final f in all.all.where((f) => f.status != FactorStatus.verified)) {
      try {
        await _api.unenroll(f.id);
      } catch (_) {}
    }
    final r = await _api.enroll(
      factorType: FactorType.totp,
      issuer: 'Kalar Attendance',
      friendlyName: 'admin-${DateTime.now().millisecondsSinceEpoch}',
    );
    return MfaSetup(r.id, r.totp!.uri, r.totp!.secret);
  };

  /// کۆدەکە دەپشکنێت. true = دروستە (دانیشتنەکە دەبێتە aal2)
  static Future<bool> Function(String factorId, String code) verify = (factorId, code) async {
    try {
      await _api.challengeAndVerify(factorId: factorId, code: code.trim());
      return true;
    } on AuthException {
      return false;
    }
  };

  /// کوژاندنەوەی 2FA (پێویستی بە دانیشتنی aal2 ـە)
  static Future<void> Function(String factorId) disable = (factorId) async {
    await _api.unenroll(factorId);
    await Supabase.instance.client.auth.refreshSession();
  };
}
