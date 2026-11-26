// lib/main.dart
//
// 🧹 غیاباتی کرێکارانی خۆڵ و خاشاکی کەلار
//
// کلیلەکانی Supabase لە کاتی build دا دەدرێن:
//   flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=...
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'screens/home_gate.dart';

const _url = String.fromEnvironment('SUPABASE_URL');
const _key = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (_url.isNotEmpty && _key.isNotEmpty) {
    await Supabase.initialize(url: _url, publishableKey: _key);
  }
  runApp(const WasteAttendanceApp(configured: _url != '' && _key != ''));
}

class WasteAttendanceApp extends StatelessWidget {
  const WasteAttendanceApp({super.key, this.configured = true});

  final bool configured;

  static const seed = Color(0xFF0F9D7A);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'غیاباتی کرێکاران',
      debugShowCheckedModeBanner: false,
      // کوردی لە Flutter دا نییە؛ عەرەبی بۆ ئاراستەی ڕاست-بۆ-چەپ و ڕۆژژمێر
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(colorSchemeSeed: seed, useMaterial3: true),
      darkTheme: ThemeData(colorSchemeSeed: seed, useMaterial3: true, brightness: Brightness.dark),
      home: configured
          ? const HomeGate()
          : const Scaffold(
              body: Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'SUPABASE_URL و SUPABASE_ANON_KEY دانەنراون.\nبڕوانە README.md',
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                  ),
                ),
              ),
            ),
    );
  }
}
