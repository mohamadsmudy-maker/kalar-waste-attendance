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
}
