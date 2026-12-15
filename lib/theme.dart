// lib/theme.dart
//
// 🎨 ڕووکاری ئەپ — «بەرەبەیانی شەقام»
//   سەوزی شارەوانی بۆ ناسنامە، پرتەقاڵی جلی ڕەنگاوڕەنگی کرێکاران (hi-vis) تەنها بۆ
//   گرنگترین کردار و ئاگاداری، ئاسفاڵتی تاریک بۆ لیستی لای ئەدمین.
//   فۆنت: Noto Kufi Arabic (سەردێڕ، وەک تابلۆی شەقام) + Vazirmatn (نووسین).
import 'services/app_settings.dart';
import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  /// سەوزی شارەوانی — ناسنامەی ئەپ
  static const brand = Color(0xFF14563C); // سەوزی تۆخی لۆگۆکە
  static const brandDeep = Color(0xFF0B3326);

  /// سەوزی کاڵ بۆ پاشبنەمای ئایکۆن و چیپ
  static const mint = Color(0xFFE3F3E9);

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

  /// ئاسفاڵت — لیستی لای ئەدمین
  static const asphalt = Color(0xFF0B3326);
  static const asphaltLine = Color(0xFF17463A);

  /// پاشبنەما و هێڵەکان
  static const paper = Color(0xFFF2F7F4);
  static const line = Color(0xFFE1EBE5);
  /// پاشبنەمای کاڵی ناو کارتەکان (لە جیاتی ٦ خۆڵەمێشیی جیاواز)
  static const wash = Color(0xFFF2F5F3);
  static const ink = Color(0xFF13221A);
  static const muted = Color(0xFF5E7368);
  static const outlineStrong = Color(0xFFC6CFCA);

  /// دۆخەکان
  static const present = Color(0xFF149046);
  static const absent = Color(0xFFC23B30);
  static const leave = Color(0xFF2D6BCF);
}

class AppTheme {
  AppTheme._();

  // فۆنتی کوردی هەمان فۆنتی ئەپی ڕێبەری کەلار (NRT)؛ هێما و ئیمۆجی کە تێیدا نین لە Vazirmatn وەردەگیرێن
  // ⚙️ لە «ڕێکخستنەکان» دەگۆڕدرێت (بنەڕەت: گۆران)
  static String get body => AppSettings.font.value.family;
  static String get display => body;
  static List<String> get fallback => AppSettings.fallbackFor(body);

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(seedColor: AppColors.brand).copyWith(
      primary: AppColors.brand,
      onPrimary: Colors.white,
      primaryContainer: AppColors.mint,
      onPrimaryContainer: AppColors.brandDeep,
      secondary: AppColors.gold,
      onSecondary: AppColors.emblemDeep,
      secondaryContainer: AppColors.goldSoft,
      onSecondaryContainer: const Color(0xFF4A3A10),
      error: AppColors.absent,
      surface: Colors.white,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.muted,
      outline: const Color(0xFFB9C3BE),
      outlineVariant: AppColors.line,
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF8FAF8),
      surfaceContainer: const Color(0xFFF0F3F1),
      surfaceContainerHigh: const Color(0xFFE9EEEB),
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
      bodySmall: const TextStyle(fontSize: 12.5, height: 1.55, color: AppColors.muted),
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

    const r10 = BorderRadius.all(Radius.circular(14));

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: body,
      fontFamilyFallback: fallback,
      textTheme: textTheme,
      scaffoldBackgroundColor: AppColors.paper,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.brand,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: kufi(18.5, FontWeight.w800).copyWith(color: Colors.white),
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
      ),
      // ڕووکاری تەخت: هێڵێکی تەنک لەبری سێبەر
      // کارتی سپی، گۆشەی خڕ و سێبەرێکی نەرمی سەوز (وەک ڕێبەری کەلار)
      cardTheme: const CardThemeData(
        elevation: 3,
        color: Colors.white,
        shadowColor: Color(0x330A3F24),
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.symmetric(vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(20))),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.line, thickness: 1, space: 20),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.brand,
          foregroundColor: Colors.white,
          minimumSize: const Size(64, 46),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: const RoundedRectangleBorder(borderRadius: r10),
          textStyle: TextStyle(fontFamily: body, fontFamilyFallback: fallback, fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.brand,
          minimumSize: const Size(64, 44),
          side: const BorderSide(color: AppColors.outlineStrong),
          shape: const RoundedRectangleBorder(borderRadius: r10),
          textStyle: TextStyle(fontFamily: body, fontFamilyFallback: fallback, fontSize: 14.5, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.brand,
          shape: const RoundedRectangleBorder(borderRadius: r10),
          textStyle: TextStyle(fontFamily: body, fontFamilyFallback: fallback, fontSize: 14.5, fontWeight: FontWeight.w700),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.gold,
        foregroundColor: AppColors.emblemDeep,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: const OutlineInputBorder(borderRadius: r10, borderSide: BorderSide(color: AppColors.outlineStrong)),
        enabledBorder:
            const OutlineInputBorder(borderRadius: r10, borderSide: BorderSide(color: AppColors.outlineStrong)),
        focusedBorder: const OutlineInputBorder(borderRadius: r10, borderSide: BorderSide(color: AppColors.brand, width: 2)),
        labelStyle: const TextStyle(color: AppColors.muted),
        prefixIconColor: AppColors.muted,
        // ژمارەی پیتەکان (17/120) لە هەموو خانەکان دەرناکەوێت؛ تەنها بۆشاییەکی بچووک دەمێنێت
        counterStyle: const TextStyle(fontSize: 1, height: 1, color: Colors.transparent),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: AppColors.brand,
        secondarySelectedColor: AppColors.brand,
        labelStyle: TextStyle(fontFamily: body, fontFamilyFallback: fallback, fontWeight: FontWeight.w600, color: AppColors.ink),
        secondaryLabelStyle: TextStyle(fontFamily: body, fontFamilyFallback: fallback, fontWeight: FontWeight.w700, color: Colors.white),
        checkmarkColor: Colors.white,
        side: const BorderSide(color: AppColors.line),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected) ? AppColors.brand : Colors.white),
          foregroundColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected) ? Colors.white : AppColors.ink),
          iconColor: WidgetStateProperty.resolveWith(
              (s) => s.contains(WidgetState.selected) ? Colors.white : AppColors.muted),
          side: const WidgetStatePropertyAll(BorderSide(color: AppColors.outlineStrong)),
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
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(26))),
        titleTextStyle: kufi(18, FontWeight.w800),
        constraints: const BoxConstraints(maxWidth: 520),
        barrierColor: const Color(0x8A0B1F17),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        headerBackgroundColor: AppColors.brand,
        headerForegroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(26))),
        dayShape: const WidgetStatePropertyAll(CircleBorder()),
        todayBorder: const BorderSide(color: AppColors.brand, width: 1.4),
        dayBackgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.brand : null),
        yearBackgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.brand : null),
      ),
      timePickerTheme: const TimePickerThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(26))),
        dialBackgroundColor: Color(0xFFF0F5F2),
        hourMinuteShape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(14))),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.asphalt,
        contentTextStyle: TextStyle(fontFamily: body, fontFamilyFallback: fallback, fontSize: 14.5, fontWeight: FontWeight.w600, color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: r10),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.brand),
      // خوارەوەی مۆبایل: سپی، هێڵێکی تەنک، نیشانەی هەڵبژێردراو سەوزی کاڵ
      navigationBarTheme: NavigationBarThemeData(
        height: 70,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: AppColors.mint,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
              fontFamily: body, fontFamilyFallback: fallback,
              fontSize: 12,
              fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
              color: s.contains(WidgetState.selected) ? AppColors.brandDeep : AppColors.muted,
            )),
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
              size: 24,
              color: s.contains(WidgetState.selected) ? AppColors.brandDeep : AppColors.muted,
            )),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
      ),
      // گواستنەوەی نەرم لە نێوان شاشەکان (وەک ئەندرۆیدی نوێ)
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
      }),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: AppColors.asphalt, borderRadius: BorderRadius.all(Radius.circular(8))),
        textStyle: TextStyle(fontFamily: body, fontFamilyFallback: fallback, color: Colors.white, fontSize: 12.5),
      ),
    );
  }
}

/// نیشانەی فەرمی (بازنەیی، ناوی تێدایە):
///   • ئاسایی: زێڕینی ڕووت لەسەر باکگراوندی سەوزی تۆخ (چوونەژوورەوە، ڕێنمایی).
///   • [splash]: مەدالیای زێڕینی مێتاڵی — شاشەی کردنەوە.
///   • [white]: هێڵی سپی — نیشانەی ئاوی کاڵ لەسەر کارتە سەوزەکان.
/// PDFـی سەر کاغەزی سپی لۆگۆی سەوز (logo_paper) بەکاردێنن، ئایکۆن و سەرپەڕەی ئەدمین AppLogo.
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

/// لۆگۆی ژینگەپارێزی کەلار: هەمان ئایکۆنی ئەپ (زێڕین لەسەر سەوزی تۆخ، چوارگۆشەی گۆشە خڕ)
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/images/logo_gold.png', // زەردی شەفاف
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        semanticLabel: 'ژینگەپارێزی کەلار',
      );
}
