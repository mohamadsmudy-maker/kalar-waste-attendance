// test/less_data_test.dart
//
// 🗜 سێلفی بچووک پێش ناردن، و پرسیاری کەمتر لە سێرڤەر.
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:kalar_waste_attendance/services/announcement_service.dart';
import 'package:kalar_waste_attendance/services/photo_shrink.dart';
import 'package:kalar_waste_attendance/services/push_service.dart';
import 'package:kalar_waste_attendance/services/worker_notices.dart';
import 'package:kalar_waste_attendance/widgets/announcement_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// وێنەیەک وەک هی کامێرا: ڕەنگی نەرم + ژاوەژاو
Uint8List _photo(int w, int h, {int quality = 95, int? orientation}) {
  final r = Random(3), im = img.Image(width: w, height: h);
  for (final p in im) {
    final n = r.nextInt(9);
    final face = pow(p.x - w / 2, 2) + pow(p.y - h / 2, 2) < pow(min(w, h) / 3, 2);
    p.setRgb((face ? 190 : 60 + 90 * p.x ~/ w) + n, (face ? 140 : 90 + 60 * p.y ~/ h) + n, (face ? 110 : 120) + n);
  }
  if (orientation != null) im.exif.imageIfd.orientation = orientation;
  return img.encodeJpg(im, quality: quality);
}

void main() {
  group('selfie', () {
    test('about a third of the size, still a clear face', () {
      final big = _photo(720, 480);
      final small = shrinkSelfieSync(big);
      expect(small.length, lessThan(big.length ~/ 3));
      final im = img.decodeJpg(small)!;
      expect((im.width, im.height), (640, 427));
      // ناوەڕاستی وێنەکە هەر ڕەنگی ڕووخسارە
      final c = im.getPixel(320, 213);
      expect((c.r - 194).abs() < 10 && (c.g - 144).abs() < 10 && (c.b - 114).abs() < 12, isTrue, reason: '$c');
    });

    test('a photo the camera marked as turned is sent the right way up', () {
      final im = img.decodeJpg(shrinkSelfieSync(_photo(720, 480, orientation: 6)))!;
      expect((im.width, im.height), (427, 640));
      expect(im.exif.imageIfd.hasOrientation && im.exif.imageIfd.orientation != 1, isFalse);
    });

    test('never bigger, never lost', () {
      final tiny = _photo(200, 150, quality: 20);
      expect(shrinkSelfieSync(tiny).length, lessThanOrEqualTo(tiny.length));
      final broken = Uint8List.fromList([1, 2, 3, 4]);
      expect(shrinkSelfieSync(broken), broken);
    });
  });

  test('how often a phone asks for notices', () {
    expect(WorkerNotices.every(push: true, onScreen: false), isNull, reason: 'the server sends them by itself');
    expect(WorkerNotices.every(push: true, onScreen: true), const Duration(minutes: 15));
    expect(WorkerNotices.every(push: false, onScreen: true), const Duration(minutes: 3));
    expect(WorkerNotices.every(push: false, onScreen: false), const Duration(minutes: 10));
  });

  testWidgets('a push while the app is open refreshes at once; in the background nobody asks', (t) async {
    SharedPreferences.setMockInitialValues({});
    var asked = 0;
    AnnouncementService.debugMine = () async {
      asked++;
      return const [];
    };
    addTearDown(() => AnnouncementService.debugMine = null);
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: AnnouncementBar())));
    await t.pump();
    expect(asked, 1);
    PushService.received.value++;
    await t.pump();
    expect(asked, 2);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await t.pump(const Duration(minutes: 60));
    expect(asked, 2, reason: 'pocket: no questions');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(asked, 3, reason: 'back on the screen: fresh at once');
    await t.pumpWidget(const SizedBox());
    PushService.received.value++;
    expect(asked, 3);
  });
}
