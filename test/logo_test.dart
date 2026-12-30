// test/logo_test.dart — هەر شوێنێک لۆگۆی خۆی: شاشە، PDF و باج، ئایکۆن
import 'dart:io';
import 'dart:ui' show instantiateImageCodec;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/admin_tools.dart';
import 'package:kalar_waste_attendance/theme.dart';

String _shown(WidgetTester t) => (t.widget<Image>(find.byType(Image)).image as AssetImage).assetName.split('/').last;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('small headers get the clear yellow mark, the login the gold one', (t) async {
    for (final (size, file) in const [(40.0, 'logo_yellow.png'), (64.0, 'logo_yellow.png'), (84.0, 'logo_gold.webp'), (640.0, 'logo_gold.webp')]) {
      await t.pumpWidget(MaterialApp(home: Center(child: AppLogo(size: size))));
      expect(_shown(t), file, reason: '$size');
    }
    await t.pumpWidget(const MaterialApp(home: Center(child: AppEmblem(white: true))));
    expect(_shown(t), 'logo_white.png');
    await t.pumpWidget(const MaterialApp(home: Center(child: AppEmblem())));
    expect(_shown(t), 'splash_emblem.webp');
  });

  test('every logo of the app is packed, square and sharp enough', () async {
    for (final (file, least) in [
      ('logo_yellow.png', 300), ('logo_gold.webp', 800), ('logo_white.png', 500), ('splash_emblem.webp', 500), //
      for (final k in PdfLogo.values) ('${k.file}.png', k == PdfLogo.mark ? 300 : 500),
    ]) {
      final data = await rootBundle.load('assets/images/$file');
      final image = (await (await instantiateImageCodec(data.buffer.asUint8List())).getNextFrame()).image;
      expect(image.width, image.height, reason: file);
      expect(image.width, greaterThanOrEqualTo(least), reason: file);
      image.dispose();
    }
  });

  test('every PDF logo loads', () async {
    for (final k in PdfLogo.values) {
      expect(await pdfLogo(k), isNotNull, reason: k.file);
    }
  });

  test('the Android icon has one green: old phones, new phones and notifications', () async {
    const res = 'android/app/src/main/res';
    final own = RegExp(r'name="ic_launcher_background">#(\w{6})<').firstMatch(File('$res/values/ic_launcher_background.xml').readAsStringSync())![1];
    final image = (await (await instantiateImageCodec(File('$res/mipmap-xxxhdpi/ic_launcher.png').readAsBytesSync())).getNextFrame()).image;
    final px = (await image.toByteData())!;
    final at = 4 * (image.width * 6 + image.width ~/ 2); // ناوەڕاستی لێواری سەرەوە: هیچ هێڵێکی تێدا نییە
    final green = [for (var i = 0; i < 3; i++) px.getUint8(at + i).toRadixString(16).padLeft(2, '0')].join().toUpperCase();
    expect(green, own);
    image.dispose();
  });
}
