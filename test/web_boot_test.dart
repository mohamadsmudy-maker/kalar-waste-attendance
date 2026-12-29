// test/web_boot_test.dart — چاوەڕوانیی وێب (web/index.html) و سپلاشی ناو ئەپ دەبێت یەک وێنە بن
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show instantiateImageCodec;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/main.dart' show desktopTextScale;
import 'package:kalar_waste_attendance/screens/home_gate.dart';
import 'package:kalar_waste_attendance/theme.dart';
import 'package:kalar_waste_attendance/widgets/splash_emblem.dart';

final _html = File('web/index.html').readAsStringSync();

String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// بەرزیی [cls] لە CSS، لەگەڵ یاساکانی پانیی شاشە
double _height(String cls, double width) {
  final base = RegExp('\n    #boot \\.$cls\\{[^}]*?height:(\\d+)px').firstMatch(_html)!;
  var h = double.parse(base[1]!);
  for (final m in RegExp(r'@media \(min-width:(\d+)px\)\{(.*)\}\n').allMatches(_html)) {
    final own = RegExp('#boot \\.$cls\\{height:(\\d+)px').firstMatch(m[2]!);
    if (own != null && width >= int.parse(m[1]!)) h = double.parse(own[1]!);
  }
  return h;
}

Future<void> _font(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$f').readAsBytesSync())));
  }
  await l.load();
}

void main() {
  test('a phone draws the page at its own width from the first moment', () {
    expect(_html, contains('<meta name="viewport" content="width=device-width, initial-scale=1.0'));
    expect(_html.indexOf('name="viewport"'), lessThan(_html.indexOf('<body>')));
  });

  test('every file the page asks for is really there', () {
    for (final m in RegExp(r'(?:href="|src="|url\()(assets/[^")]+|icons/[^")]+)').allMatches(_html)) {
      final f = m[1]!;
      // لە build دا سامانەکانی ئەپ لەژێر assets/ دان
      expect(File(f.startsWith('assets/') ? f.substring('assets/'.length) : 'web/$f').existsSync(), isTrue, reason: f);
    }
  });

  test('the icon has no visible square around it while the installed app opens', () async {
    final manifest = jsonDecode(File('web/manifest.json').readAsStringSync()) as Map<String, dynamic>;
    for (final icon in (manifest['icons'] as List).cast<Map<String, dynamic>>()) {
      final codec = await instantiateImageCodec(File('web/${icon['src']}').readAsBytesSync());
      final image = (await codec.getNextFrame()).image;
      final px = (await image.toByteData())!;
      final corner = Color.fromARGB(255, px.getUint8(0), px.getUint8(1), px.getUint8(2));
      expect(_hex(corner), manifest['background_color'], reason: '${icon['src']}');
      expect('${image.width}x${image.height}', icon['sizes']);
      image.dispose();
    }
  });

  testWidgets('the waiting page and the splash share one picture on every screen', (t) async {
    await _font('KGoran', ['KGoran.ttf']);
    await _font('KalarLatin', [for (final w in const ['Regular', 'Medium', 'Bold', 'ExtraBold']) 'KalarLatin-$w.ttf']);
    addTearDown(t.view.reset);
    t.view.devicePixelRatio = 1;
    for (final screen in const [
      Size(320, 640), Size(360, 733), Size(364, 760), Size(365, 760), Size(412, 870), Size(585, 900), Size(586, 900),
      Size(780, 360), Size(899, 700), Size(900, 700), Size(1366, 768), Size(1920, 1080), //
    ]) {
      t.view.physicalSize = screen;
      await t.pumpWidget(MaterialApp(
        key: ValueKey(screen),
        theme: AppTheme.light(),
        home: MediaQuery(
          data: MediaQueryData(size: screen, textScaler: TextScaler.linear(screen.width >= 900 ? desktopTextScale : 1)),
          child: const SplashView(status: 'دۆخ'),
        ),
      ));
      for (var i = 0; i < 40 && find.byType(SplashEmblem).evaluate().isEmpty; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
        await t.pump();
      }
      // هەمان ژمێرکارییەکانی CSS: لۆگۆ، ٢٨، ناو، ٤٠، خاڵەکان (٨)، ١٦، دۆخ — هەمووی لە ناوەڕاست
      final logo = math.min(screen.width * .80, screen.height * .48).clamp(150.0, 420.0);
      final name = _height('name', screen.width), status = _height('status', screen.width);
      final top = (screen.height - (logo + 28 + name + 40 + 8 + 16 + status)) / 2;
      final ring = t.getRect(find.byType(SplashEmblem));
      expect(ring.top, closeTo(top, 1), reason: 'logo on $screen');
      expect(ring.height, closeTo(logo, .5), reason: 'logo on $screen');
      expect(t.getRect(find.text('دۆخ')).bottom, closeTo(top + logo + 28 + name + 40 + 8 + 16 + status, 1), reason: 'status on $screen');
    }
    final sky = t.widget<DecoratedBox>(find.descendant(of: find.byType(SplashView), matching: find.byType(DecoratedBox)).first);
    final colours = ((sky.decoration as BoxDecoration).gradient! as LinearGradient).colors.map(_hex).join(',');
    expect(RegExp(RegExp.escape(colours)).allMatches(_html), hasLength(2), reason: 'the same green behind both: $colours');
    await t.pumpWidget(const SizedBox());
  });
}
