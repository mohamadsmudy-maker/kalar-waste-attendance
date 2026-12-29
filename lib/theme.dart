// lib/theme.dart
//
// 🎨 ڕووکاری ئەپ — «بەرەبەیانی شەقام»
//   سەوزی شارەوانی بۆ ناسنامە، پرتەقاڵی جلی ڕەنگاوڕەنگی کرێکاران (hi-vis) تەنها بۆ
//   گرنگترین کردار و ئاگاداری، ئاسفاڵتی تاریک بۆ لیستی لای سەرپەرشتیار.
//   فۆنت: Noto Kufi Arabic (سەردێڕ، وەک تابلۆی شەقام) + Vazirmatn (نووسین).
import 'services/app_settings.dart';
import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  /// 🌙 ڕەنگی تاریک: لە «ڕێکخستنەکان» دادەنرێت (AppSettings.applyBrightness)
  static bool dark = false;
  static Color _d(int light, int dark_) => Color(dark ? dark_ : light);

  /// سەوزی شارەوانی — ناسنامەی ئەپ
  static Color get brand => _d(0xFF14563C, 0xFF2F8F63); // سەوزی تۆخی لۆگۆکە (تاریک: کاڵتر بۆ خوێندنەوە)
  static const brandDeep = Color(0xFF0B3326);

  /// نووسین/ئایکۆنی سەوزی تۆخ (لە تاریکدا سەوزی کاڵ)
  static Color get deepText => _d(0xFF0B3326, 0xFFBFE8D2);

  /// سەوزی کاڵ بۆ پاشبنەمای ئایکۆن و چیپ
  static Color get mint => _d(0xFFE3F3E9, 0xFF1E3A2C);

  /// گرادیەنتی سەوز (سەرەوە، دوگمەی سەرەکی، splash)
  static const gradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [Color(0xFF1A6046), Color(0xFF14503A), Color(0xFF0B3326)],
  );

  /// سێبەری نەرمی کارتەکان
  static const softShadow = [BoxShadow(color: Color(0x140A3F24), blurRadius: 18, offset: Offset(0, 6))];

  /// ڕەنگەکانی لۆگۆکە (سەوزی تۆخ + ئاڵتوونی) — بۆ هەر شوێنێک لۆگۆکەی تێدایە
  static const emblemDeep = Color(0xFF0B3326);
  static const emblemMid = Color(0xFF14503A);
  static const gold = Color(0xFFD9B45A);
  static const goldSoft = Color(0xFFE9D9A6);
  static const emblemGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [Color(0xFF14503A), Color(0xFF0B3326), Color(0xFF06221A)],
  );

  /// پرتەقاڵی جلی کرێکاران — تەنها بۆ گرنگترین کردار
  static const hiVis = Color(0xFFF26B1D);

  /// هەمان پرتەقاڵی بۆ نووسین و ئایکۆنی بچووک (ڕێژەی جیاوازی ≥ 4.5)
  static Color get hiVisText => _d(0xFFA9430C, 0xFFEB7A35);

  /// ئاسفاڵت — لیستی لای سەرپەرشتیار
  static const asphalt = Color(0xFF0B3326);
  static const asphaltLine = Color(0xFF17463A);

  /// پاشبنەما و هێڵەکان
  static Color get paper => _d(0xFFF2F7F4, 0xFF0E1613);
  static Color get line => _d(0xFFE1EBE5, 0xFF2A3A32);

  /// ڕووی کارت و پەنجەرە (سپی / تاریک)
  static Color get surface => _d(0xFFFFFFFF, 0xFF18241F);
  /// پاشبنەمای کاڵی ناو کارتەکان (لە جیاتی ٦ خۆڵەمێشیی جیاواز)
  static Color get wash => _d(0xFFF2F5F3, 0xFF1F2D26);
  static Color get ink => _d(0xFF13221A, 0xFFE4EDE8);
  static Color get muted => _d(0xFF586D62, 0xFFA2B5AB); // لەسەر پاشبنەمای کاڵیش ≥ 4.5
  static Color get outlineStrong => _d(0xFFC6CFCA, 0xFF41554B);

  /// دۆخەکان
  static Color get present => _d(0xFF10803C, 0xFF3DBE73);
  static Color get absent => _d(0xFFC23B30, 0xFFF0695D);
  static Color get leave => _d(0xFF2D6BCF, 0xFF6B9BF0);

  /// ئاگادارکردنەوە (زەرد/پرتەقاڵی): لە جیاتی ٥ جۆری جیاوازی پێشوو
  static Color get warn => _d(0xFF8F5400, 0xFFF0B458);
  /// هەڵە و مەترسی (هەمان سووری «نەهاتوو»)
  static Color get danger => absent;
  /// زانیاری
  static Color get info => leave;
  /// گاز و سووتەمەنی (ڕەنگی پۆل، نەک ئاگادارکردنەوە)
  static Color get fuel => _d(0xFFB7791F, 0xFFE9B949);

  /// ڕەنگێکی کاڵی (پاستێل) پاشبنەما → لە تاریکدا هەمان ڕەنگ بەڵام تۆخ
  static Color soft(Color c) {
    if (!dark) return c;
    final h = HSLColor.fromColor(c);
    return h.withLightness(0.17).withSaturation((h.saturation * 0.45).clamp(0, 1)).toColor();
  }

  /// پاشبنەمایەک کە نووسینی سپی لەسەرە: تۆخ دەکرێت تا ڕێژەی جیاوازی بگاتە 4.5
  static Color fill(Color c) {
    var h = HSLColor.fromColor(c);
    // تاریک: سوور و پرتەقاڵیی زۆر توند لەسەر پاشبنەمای تۆخ چاو ماندوو دەکەن
    if (dark && h.saturation > .68) h = h.withSaturation(.68);
    while (1.05 / (h.toColor().computeLuminance() + .05) < 4.5 && h.lightness > .05) {
      h = h.withLightness((h.lightness - .02).clamp(0, 1));
    }
    return h.toColor().withValues(alpha: c.a);
  }

  /// نووسینی ڕەنگاوڕەنگی تۆخ (لەسەر پاستێل) → لە تاریکدا کاڵ
  static Color fg(Color c) => dark ? onTint(c) : c;

  /// نووسین لەسەر پاستێلی هەمان ڕەنگ (نیشانە، دوگمەی هێڵدار): ڕێژەی جیاوازی لانیکەم [min] دەبێت
  /// (نووسین 4.5، ئایکۆن 3). ڕووناک: تۆختر دەکرێت، تاریک: کاڵتر.
  static Color onTint(Color c, {double min = 4.5}) {
    final bg = Color.alphaBlend(c.withValues(alpha: .13), dark ? surface : paper).computeLuminance();
    var h = HSLColor.fromColor(c);
    if (dark && h.lightness < .6) h = h.withLightness(.72);
    double ratio() {
      final l = h.toColor().computeLuminance();
      return l > bg ? (l + .05) / (bg + .05) : (bg + .05) / (l + .05);
    }

    while (ratio() < min && h.lightness > .05 && h.lightness < .95) {
      h = h.withLightness((h.lightness + (dark ? .02 : -.02)).clamp(0, 1));
    }
    return h.toColor();
  }

  /// ئایکۆنی ئاڵتوونی لەسەر دوگمەی سەوز: لە تاریکدا سەوزەکە کاڵترە، بۆیە ئاڵتوونییەکەش کاڵترە
  static Color get goldOnBrand => dark ? goldSoft : gold;
}

/// 🔠 پلەکانی قەبارەی نووسین: هەموو شاشەکان تەنها ئەمانە بەکاردێنن
class AppText {
  AppText._();
  static const double micro = 9; // تەنها بۆ نیشانەی سەر نەخشە و چارتی بچووک
  static const double tiny = 10; // نووسینی سەر نیشانەکانی نەخشە
  static const double xs = 11;
  static const double sm = 12.5;
  static const double md = 14;
  static const double lg = 16;
  static const double xl = 18;
  static const double h2 = 22;
  static const double h1 = 28;
}

/// ⬜ پلەکانی گۆشە
class AppRadius {
  AppRadius._();
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 22;
}

/// ↔️ پلەکانی بۆشایی (هەنگاوی ٤)
class AppSpace {
  AppSpace._();
  static const double xxs = 4;
  static const double xs = 6;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
}

class AppTheme {
  AppTheme._();

  // فۆنتی کوردی هەمان فۆنتی ئەپی ڕێبەری کەلار (NRT)؛ هێما و ئیمۆجی کە تێیدا نین لە Vazirmatn وەردەگیرێن
  // ⚙️ لە «ڕێکخستنەکان» دەگۆڕدرێت (بنەڕەت: گۆران)
  // 🔢 ژمارە و پیتی لاتین لە فۆنتێکی بچووکی تایبەتەوە دێن؛ پیتە کوردییەکان لە فۆنتی هەڵبژێردراوەوە
  static const latin = 'KalarLatin';
  static String get body => AppSettings.font.value.ownLatin ? AppSettings.font.value.family : latin;
  static String get display => body;
  static List<String> get fallback {
    final f = AppSettings.font.value;
    return [if (!f.ownLatin) f.family, ...AppSettings.fallbackFor(f.family)];
  }

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF14563C), brightness: AppColors.dark ? Brightness.dark : Brightness.light).copyWith(
      primary: AppColors.brand,
      onPrimary: Colors.white,
      primaryContainer: AppColors.mint,
      onPrimaryContainer: AppColors.dark ? const Color(0xFFBFE8D2) : AppColors.brandDeep,
      secondary: AppColors.gold,
      onSecondary: AppColors.emblemDeep,
      secondaryContainer: AppColors.goldSoft,
      onSecondaryContainer: const Color(0xFF4A3A10),
      error: AppColors.absent,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.muted,
      outline: AppColors.dark ? const Color(0xFF5A6E64) : const Color(0xFFB9C3BE),
      outlineVariant: AppColors.line,
      surfaceContainerLowest: AppColors.surface,
      surfaceContainerLow: AppColors.dark ? const Color(0xFF1B2822) : const Color(0xFFF8FAF8),
      surfaceContainer: AppColors.dark ? const Color(0xFF203029) : const Color(0xFFF0F3F1),
      surfaceContainerHigh: AppColors.dark ? const Color(0xFF26372F) : const Color(0xFFE9EEEB),
    );

    TextStyle kufi(double size, FontWeight w, {double height = 1.35}) =>
        TextStyle(fontFamily: display, fontFamilyFallback: fallback, fontSize: size, fontWeight: w, height: height, color: AppColors.ink);

    final text = TextTheme(
      displaySmall: kufi(32, FontWeight.w800, height: 1.25),
      headlineMedium: kufi(26, FontWeight.w800, height: 1.3),
      headlineSmall: kufi(22, FontWeight.w800),
      titleLarge: kufi(19, FontWeight.w800),
      titleMedium: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, height: 1.45),
      titleSmall: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, height: 1.45),
      bodyLarge: const TextStyle(fontSize: 15.5, height: 1.6),
      bodyMedium: const TextStyle(fontSize: 14, height: 1.6),
      bodySmall: TextStyle(fontSize: 12.5, height: 1.55, color: AppColors.muted),
      labelLarge: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
      labelMedium: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
    ).apply(fontFamily: body, fontFamilyFallback: fallback, bodyColor: AppColors.ink, displayColor: AppColors.ink);

    // سەردێڕەکان Kufi بمێننەوە (apply فۆنتەکەی گۆڕی)
    final textTheme = text.copyWith(
      displaySmall: text.displaySmall!.copyWith(fontFamily: display),
      headlineMedium: text.headlineMedium!.copyWith(fontFamily: display),
      headlineSmall: text.headlineSmall!.copyWith(fontFamily: display),
      titleLarge: text.titleLarge!.copyWith(fontFamily: display),
    );

    const r10 = BorderRadius.all(Radius.circular(AppRadius.lg));

    return ThemeData(
      useMaterial3: true,
      brightness: AppColors.dark ? Brightness.dark : Brightness.light,
      colorScheme: scheme,
      fontFamily: body,
      fontFamilyFallback: fallback,
      textTheme: textTheme,
      scaffoldBackgroundColor: AppColors.paper,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.dark ? const Color(0xFF14231C) : AppColors.brand,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        // یەک سەرپەڕە بۆ هەموو ئەپەکە: هەمان سەوز، ناونیشان لە ناوەڕاست
        centerTitle: true,
        titleTextStyle: kufi(18.5, FontWeight.w800).copyWith(color: Colors.white),
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
      ),
      // ڕووکاری تەخت: هێڵێکی تەنک لەبری سێبەر
      // کارتی سپی، گۆشەی خڕ و سێبەرێکی نەرمی سەوز (وەک ڕێبەری کەلار)
      cardTheme: CardThemeData(
        // ڕەنگی «ماوس لەسەرە» لە گۆشە خڕەکان دەرناچێت
        clipBehavior: Clip.antiAlias,
        elevation: 3,
        color: AppColors.surface,
        shadowColor: Color(0x330A3F24),
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.symmetric(vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppRadius.xl))),
      ),
      dividerTheme: DividerThemeData(color: AppColors.line, thickness: 1, space: 20),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.fill(AppColors.brand),
          foregroundColor: Colors.white,
          minimumSize: const Size(64, 46),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: const RoundedRectangleBorder(borderRadius: r10),
          textStyle: TextStyle(fontFamily: body, fontFamilyFallback: fallback, fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.fg(AppColors.brand),
          minimumSize: const Size(64, 44),
          side: BorderSide(color: AppColors.outlineStrong),
          shape: const RoundedRectangleBorder(borderRadius: r10),
          textStyle: TextStyle(fontFamily: body, fontFamilyFallback: fallback, fontSize: 14.5, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.fg(AppColors.brand),
          shape: const RoundedRectangleBorder(borderRadius: r10),
          textStyle: TextStyle(fontFamily: body, fontFamilyFallback: fallback, fontSize: 14.5, fontWeight: FontWeight.w700),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.fill(AppColors.brand),
        foregroundColor: Colors.white,
        elevation: 2,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppRadius.lg))),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(borderRadius: r10, borderSide: BorderSide(color: AppColors.outlineStrong)),
        enabledBorder:
            OutlineInputBorder(borderRadius: r10, borderSide: BorderSide(color: AppColors.outlineStrong)),
        focusedBorder: OutlineInputBorder(borderRadius: r10, borderSide: BorderSide(color: AppColors.brand, width: 2)),
        labelStyle: TextStyle(color: AppColors.muted),
        prefixIconColor: AppColors.muted,
        // ژمارەی پیتەکان (17/120) لە هەموو خانەکان دەرناکەوێت؛ تەنها بۆشاییەکی بچووک دەمێنێت
        counterStyle: const TextStyle(fontSize: 1, height: 1, color: Colors.transparent),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.surface,
        selectedColor: AppColors.brand,
        secondarySelectedColor: AppColors.brand,
        labelStyle: TextStyle(
            fontFamily: body,
            fontFamilyFallback: fallback,
            fontWeight: FontWeight.w600,
            color: WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : AppColors.ink)),
        secondaryLabelStyle: TextStyle(fontFamily: body, fontFamilyFallback: fallback, fontWeight: FontWeight.w700, color: Colors.white),
        checkmarkColor: Colors.white,
        side: BorderSide(color: AppColors.line),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected) ? AppColors.fill(AppColors.brand) : AppColors.surface),
          foregroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected) ? Colors.white : AppColors.ink),
          iconColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected) ? Colors.white : AppColors.muted),
          side: WidgetStatePropertyAll(BorderSide(color: AppColors.outlineStrong)),
          textStyle: WidgetStatePropertyAll(TextStyle(fontFamily: body, fontFamilyFallback: fallback, fontWeight: FontWeight.w700)),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: Colors.white,
        unselectedLabelColor: Color(0xCCFFFFFF),
        indicatorColor: AppColors.gold,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: Colors.transparent,
        labelStyle: TextStyle(fontFamily: body, fontFamilyFallback: fallback, fontSize: 14.5, fontWeight: FontWeight.w800),
        unselectedLabelStyle: TextStyle(fontFamily: body, fontFamilyFallback: fallback, fontSize: 14.5, fontWeight: FontWeight.w600),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: AppColors.muted,
        titleTextStyle: TextStyle(fontFamily: body, fontFamilyFallback: fallback, fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.ink),
        subtitleTextStyle: TextStyle(fontFamily: body, fontFamilyFallback: fallback, fontSize: 13, height: 1.5, color: AppColors.muted),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : null),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.brand : null),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(26))),
        titleTextStyle: kufi(18, FontWeight.w800),
        constraints: const BoxConstraints(maxWidth: 520),
        barrierColor: const Color(0x8A0B1F17),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: AppColors.brand,
        headerForegroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(26))),
        dayShape: const WidgetStatePropertyAll(CircleBorder()),
        todayBorder: BorderSide(color: AppColors.brand, width: 1.4),
        dayBackgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.brand : null),
        yearBackgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.brand : null),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(26))),
        dialBackgroundColor: AppColors.wash,
        hourMinuteShape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppRadius.lg))),
      ),
      // مینیوی ⋮: گۆشەی نەرم و سێبەری سووک، وەک پەنجەرەکان
      popupMenuTheme: PopupMenuThemeData(
        color: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 10,
        shadowColor: const Color(0x400B1F17),
        menuPadding: const EdgeInsets.symmetric(vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: AppColors.line),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.asphalt,
        contentTextStyle: TextStyle(fontFamily: body, fontFamilyFallback: fallback, fontSize: 14.5, fontWeight: FontWeight.w600, color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: r10),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: AppColors.brand),
      // خوارەوەی مۆبایل: سپی، هێڵێکی تەنک، نیشانەی هەڵبژێردراو سەوزی کاڵ
      navigationBarTheme: NavigationBarThemeData(
        height: 70,
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: AppColors.mint,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
              fontFamily: body, fontFamilyFallback: fallback,
              fontSize: 12,
              fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
              color: s.contains(WidgetState.selected) ? (AppColors.dark ? const Color(0xFFBFE8D2) : AppColors.brandDeep) : AppColors.muted,
            )),
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
              size: 24,
              color: s.contains(WidgetState.selected) ? (AppColors.dark ? const Color(0xFFBFE8D2) : AppColors.brandDeep) : AppColors.muted,
            )),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl))),
      ),
      // گواستنەوەی نەرم لە نێوان شاشەکان (وەک ئەندرۆیدی نوێ)
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
      }),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: AppColors.asphalt, borderRadius: BorderRadius.all(Radius.circular(AppRadius.sm))),
        textStyle: TextStyle(fontFamily: body, fontFamilyFallback: fallback, color: Colors.white, fontSize: 12.5),
      ),
    );
  }
}

/// نیشانەی فەرمی (بازنەیی، ناوی تێدایە). چوار وێنەی فەرمی، هەریەکە بۆ شوێنی خۆی:
/// (زێڕینەکان گەڵای سەوزی زەیتوونییان هەیە؛ هەموویان لە یەک وێنەوە: tool/logo_assets.py و tool/splash_pieces.py)
///   • ئاسایی: هێڵی زێڕینی شەفاف بە نووسینەوە — تەنها بۆ شوێنی گەورە (≥ 100) و چاپ (ڕێنمایی).
///     لە شوێنی بچووکدا نووسینەکە ناخوێنرێتەوە: [AppLogo] بەکاربهێنە.
///   • [splash]: مەدالیای زێڕین لەسەر سەوز — شاشەی کردنەوە (چاوەڕوانیی وێب نەخشی کاڵی هەیە: web/icons/boot_emblem.webp).
///   • [white]: هێڵی سپی — نیشانەی ئاوی کاڵ لەسەر کارتە سەوزەکان.
///   • PDFـی سەر کاغەز: هێڵی سەوز لەسەر بازنەی سپی (logo_paper).
///   • ئایکۆنی ئەپ، ئاگادارکردنەوە و favicon: نیشانەی بێ نووسین (لە قەبارەی بچووکدا دەخوێنرێتەوە).
class AppEmblem extends StatelessWidget {
  const AppEmblem({super.key, this.size = 120, this.splash = false, this.white = false});

  final double size;
  final bool splash;
  final bool white;

  @override
  Widget build(BuildContext context) => Image.asset(
        splash
            ? 'assets/images/splash_emblem.webp'
            : white
                ? 'assets/images/logo_white.png'
                : 'assets/images/logo_full.png',
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        semanticLabel: 'ژینگەپارێزی کەلار',
      );
}

/// هەمان نیشانە بێ نووسین و بێ بازنە، زێڕین بە گەڵای سەوزەوە: بۆ سەرپەڕە سەوزەکان (ئەدمین، چوونەژوورەوە)
/// کە ناوەکە لە تەنیشتیەوە نووسراوە
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/images/logo_gold.png', // زێڕین و شەفاف، گەڵاکان سەوزی زەیتوونی
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        semanticLabel: 'ژینگەپارێزی کەلار',
      );
}
