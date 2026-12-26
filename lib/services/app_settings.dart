// lib/services/app_settings.dart
//
// ⚙️ ڕێکخستنەکانی ئەم ئامێرە: فۆنت، قەبارەی نووسین و ئاگادارکردنەوەکان.
// تەنها لەسەر ئەم مۆبایلە / کۆمپیوتەرە پاشەکەوت دەکرێن، کاری لە کەسانی تر ناکات.
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// فۆنتە بەردەستەکان (هەموویان لە ناو ئەپەکەدان، ئینتەرنێت پێویست نییە)
enum AppFont {
  goran('KGoran', 'گۆران', 'Unikurd Goran'),
  rabar('Rabar', 'ڕەبەر', 'Rabar'),
  vazir('Vazirmatn', 'وەزیر', 'Vazirmatn'),
  kufi('NotoKufiArabic', 'کوفی', 'Noto Kufi');

  const AppFont(this.family, this.label, this.latin);
  final String family;
  final String label;
  final String latin;

  /// گۆران و ڕەبەر یەک ئەستووریان هەیە و ژمارە و پیتە لاتینەکانیان زۆر گەورەن: ئەوانە لە KalarLatin وەردەگیرێن
  bool get ownLatin => this == vazir || this == kufi;
}

/// ڕەنگی ئەپ
enum AppThemeMode {
  light('ڕووناک', 'Light'),
  dark('تاریک', 'Dark'),
  system('وەک ئامێرەکە', 'System');

  const AppThemeMode(this.label, this.latin);
  final String label;
  final String latin;
}

/// قەبارەی نووسین
enum AppTextSize {
  small(0.9, 'بچووک'),
  normal(1.0, 'ئاسایی'),
  large(1.15, 'گەورە'),
  xlarge(1.3, 'زۆر گەورە');

  const AppTextSize(this.factor, this.label);
  final double factor;
  final String label;
}

class AppSettings {
  AppSettings._();

  static final font = ValueNotifier<AppFont>(AppFont.goran);
  static final textSize = ValueNotifier<AppTextSize>(AppTextSize.normal);
  static final themeMode = ValueNotifier<AppThemeMode>(AppThemeMode.light);

  /// ڕەنگی تاریک/ڕووناکی سیستەمی مۆبایل (بۆ «وەک ئامێرەکە»)
  static final platformDark = ValueNotifier<bool>(false);

  /// ئایا ئێستا ڕەنگی تاریک بەکاردێت؟
  static bool get isDark => switch (themeMode.value) {
    AppThemeMode.light => false,
    AppThemeMode.dark => true,
    AppThemeMode.system => platformDark.value,
  };

  /// ئاگادارکردنەوەی کاتی ناردنی لیست (چاودێر)
  static final supervisorReminders = ValueNotifier<bool>(true);

  /// ئاگادارکردنەوەی لێبڕین، ئیزافی، کەرەستە و وەڵامی داواکاری (کرێکار)
  static final workerNotices = ValueNotifier<bool>(true);

  /// کۆمپیوتەر: لیستی لای ڕاستی پانێڵی بەڕێوەبەر داخراوە (تەنها ئایکۆن)
  static final sideCollapsed = ValueNotifier<bool>(false);

  /// هەر گۆڕانکارییەکی ڕووکار (بۆ دووبارە کێشانەوەی ئەپەکە)
  static final Listenable look = Listenable.merge([font, textSize, themeMode, platformDark]);

  static const _kFont = 'settings.font';
  static const _kSize = 'settings.text_size';
  static const _kTheme = 'settings.theme';
  static const _kSup = 'settings.notify.supervisor';
  static const _kWorker = 'settings.notify.worker';
  static const _kSide = 'settings.side_collapsed';

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      font.value = AppFont.values.firstWhere((f) => f.name == p.getString(_kFont), orElse: () => AppFont.goran);
      textSize.value = AppTextSize.values.firstWhere(
        (s) => s.name == p.getString(_kSize),
        orElse: () => AppTextSize.normal,
      );
      themeMode.value = AppThemeMode.values.firstWhere(
        (m) => m.name == p.getString(_kTheme),
        orElse: () => AppThemeMode.light,
      );
      supervisorReminders.value = p.getBool(_kSup) ?? true;
      workerNotices.value = p.getBool(_kWorker) ?? true;
      sideCollapsed.value = p.getBool(_kSide) ?? false;
    } catch (e) {
      debugPrint('⚠️ settings: $e');
    }
  }

  static Future<void> _save(void Function(SharedPreferences p) write) async {
    try {
      write(await SharedPreferences.getInstance());
    } catch (e) {
      debugPrint('⚠️ settings save: $e');
    }
  }

  static Future<void> setFont(AppFont f) async {
    font.value = f;
    await _save((p) => p.setString(_kFont, f.name));
  }

  static Future<void> setTextSize(AppTextSize s) async {
    textSize.value = s;
    await _save((p) => p.setString(_kSize, s.name));
  }

  static Future<void> setThemeMode(AppThemeMode m) async {
    themeMode.value = m;
    await _save((p) => p.setString(_kTheme, m.name));
  }

  static Future<void> setSupervisorReminders(bool on) async {
    supervisorReminders.value = on;
    await _save((p) => p.setBool(_kSup, on));
  }

  static Future<void> setSideCollapsed(bool on) async {
    sideCollapsed.value = on;
    await _save((p) => p.setBool(_kSide, on));
  }

  static Future<void> setWorkerNotices(bool on) async {
    workerNotices.value = on;
    await _save((p) => p.setBool(_kWorker, on));
  }

  /// گەڕانەوە بۆ ڕێکخستنی بنەڕەت (ڕووکار)
  static Future<void> resetLook() async {
    await setFont(AppFont.goran);
    await setTextSize(AppTextSize.normal);
    await setThemeMode(AppThemeMode.light);
  }

  /// فۆنتە یەدەگەکان: فۆنتی هەڵبژێردراو لێیان لادەبرێت
  static List<String> fallbackFor(String family) => [
    for (final f in const ['KGoran', 'Rabar', 'Vazirmatn', 'NotoKufiArabic'])
      if (f != family) f,
  ];
}
