// test/face_review_test.dart
//
// 🧑‍⚖️ خۆناساندن: کەسەکان بەپێی گرووپ ڕیز دەکرێن (چاودێران، بازاڕ، جادە، کابیسە، شۆفێران، ئیدارە).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/face_review_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';

PendingFace _f(int id, String name, String team, String job, [String status = 'approved']) =>
    PendingFace(workerId: id, name: name, team: team, faceRef: 'x', job: job, status: status);

void main() {
  testWidgets('faces are grouped by role and team, in a fixed order', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 6000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MaterialApp(
      home: FaceReviewScreen(
        isAdmin: true,
        teams: const [AttTeam(key: 'street', name: 'کرێکارانی سەر جادە'), AttTeam(key: 'market', name: 'ناوبازاڕ')],
        loader: () async => [
          _f(1, 'کارمەند', 'street', 'staff'),
          _f(2, 'شۆفێر', 'compactor', 'driver'),
          _f(3, 'کرێکاری جادە', 'street', 'worker'),
          _f(4, 'چاودێر', 'supervisors', 'supervisor'),
          _f(5, 'کرێکاری بازاڕ', 'market', 'worker', 'pending'),
          _f(6, 'کرێکاری کابیسە', 'compactor', 'worker'),
        ],
      ),
    ));
    await t.pumpAndSettle();
    // یەکەمجار تەنها چاوەڕێکان دەردەکەون؛ «هەموو» هەڵبژێرە
    await t.tap(find.text('هەموو').first);
    await t.pumpAndSettle();

    const order = ['چاودێرەکان', 'کرێکارانی بازاڕ', 'کرێکارانی جادە', 'کرێکارانی کابیسە', 'شۆفێران', 'ئیدارە'];
    final ys = [for (final h in order) t.getTopLeft(find.descendant(of: find.byType(CustomScrollView), matching: find.text(h)).last).dy];
    for (var i = 1; i < ys.length; i++) {
      expect(ys[i] > ys[i - 1], isTrue, reason: '${order[i]} comes after ${order[i - 1]}');
    }

    // دوگمەی گرووپ: تەنها شۆفێران
    final chip = find.descendant(of: find.byKey(const Key('face-groups')), matching: find.text('شۆفێران'));
    await t.dragUntilVisible(chip, find.byKey(const Key('face-groups')), const Offset(200, 0));
    await t.pumpAndSettle();
    await t.tap(chip);
    await t.pumpAndSettle();
    expect(find.text('شۆفێر'), findsOneWidget);
    expect(find.text('کرێکاری جادە'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('computer: the few waiting photos share one grid, with the group on each card', (t) async {
    await t.binding.setSurfaceSize(const Size(1300, 2400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MaterialApp(
      home: FaceReviewScreen(
        isAdmin: true,
        loader: () async => [
          _f(1, 'شۆفێر', 'compactor', 'driver', 'pending'),
          _f(2, 'کرێکاری بازاڕ', 'market', 'worker', 'pending'),
          _f(3, 'کرێکاری جادە', 'street', 'worker'),
        ],
      ),
    ));
    // وێنەکان لە تاقیکردنەوەدا بار نابن، بۆیە pumpAndSettle نا
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    double top(int id) => t.getTopLeft(find.byKey(Key('face-open-$id'))).dy;
    expect(top(1), top(2), reason: 'one row, not one group under the other');
    expect(find.byKey(const Key('face-open-3')), findsNothing, reason: 'already approved');

    // «هەموو»: هەر گرووپێک ناونیشانی خۆی
    await t.tap(find.text('هەموو').first);
    await settle();
    expect(top(1), greaterThan(top(2)));
    expect(t.takeException(), isNull);
  });

  testWidgets('tapping a photo opens its details page with month stats and actions', (t) async {
    await t.binding.setSurfaceSize(const Size(1300, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final d = DateTime(2026, 12, 1);
    await t.pumpWidget(MaterialApp(
      home: FaceReviewScreen(
        isAdmin: true,
        loader: () async => [_f(7, 'ئاراز حسن', 'supervisors', 'supervisor', 'pending')],
        monthLoader: (_, _) async => [
          DayStatus(day: d, shift: 'morning', status: 'present'),
          DayStatus(day: d.add(const Duration(days: 1)), shift: 'morning', status: 'present'),
          DayStatus(day: d.add(const Duration(days: 2)), shift: 'morning', status: 'absent'),
        ],
      ),
    ));
    // وێنەکان لە تاقیکردنەوەدا بار نابن (بازنەی چاوەڕێ دەسووڕێتەوە)، بۆیە pumpAndSettle نا
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    await t.tap(find.byKey(const Key('face-open-7')));
    await settle();
    expect(find.byKey(const Key('face-ref-big')), findsOneWidget);
    expect(find.byKey(const Key('face-photo-big')), findsOneWidget);
    final month = find.byKey(const Key('face-month'));
    expect(find.descendant(of: month, matching: find.text('2')), findsOneWidget); // هاتوو
    expect(find.descendant(of: month, matching: find.text('1')), findsOneWidget); // نەهاتوو
    expect(find.byKey(const Key('face-approve')), findsOneWidget);
    expect(find.byKey(const Key('face-reject')), findsOneWidget);
    expect(find.byKey(const Key('face-profile')), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
