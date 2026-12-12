// test/doc_print_test.dart
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:kalar_waste_attendance/screens/doc_print.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/documents_pdf.dart';

WorkerDocument _d(String id, String title, {String rel = '', String person = ''}) =>
    WorkerDocument(id: id, title: title, path: id, relation: rel, person: person);

Uint8List _jpg() {
  final im = img.Image(width: 856, height: 540);
  img.fill(im, color: img.ColorRgb8(90, 140, 200));
  return Uint8List.fromList(img.encodeJpg(im));
}

void main() {
  test('document kinds: base titles, common ones first, counted per owner', () {
    expect(docBaseTitle('کارتی نیشتمانی - پێشەوە'), 'کارتی نیشتمانی');
    expect(docBaseTitle('کارتی دەنگدان - پشتەوە'), 'کارتی دەنگدان');
    final kinds = docKinds([
      _d('1', 'بڕوانامە'),
      _d('2', 'کارتی دەنگدان - پێشەوە'),
      _d('3', 'کارتی نیشتمانی - پێشەوە'),
      _d('4', 'کارتی نیشتمانی - پشتەوە'),
      _d('5', 'کارتی نیشتمانی - پێشەوە', rel: 'child', person: 'سارا'),
    ]);
    expect(kinds.map((k) => k.$1).toList(), ['کارتی نیشتمانی', 'کارتی دەنگدان', 'بڕوانامە']);
    expect(kinds.first.$2, 2, reason: 'his own card and his child\'s card');
  });

  testWidgets('bulk picker: kinds, scope and team', (t) async {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 2.75;
    addTearDown(t.view.reset);
    DocPrintChoice? got;
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => Scaffold(
          body: TextButton(
            onPressed: () async => got = await showDocPrintPicker(c,
                kinds: const [('کارتی نیشتمانی', 120), ('کارتی دەنگدان', 40), ('کارتی زانیاری', 80)],
                teams: const [AttTeam(key: 'street', name: 'سەر جادە'), AttTeam(key: 'market', name: 'ناوبازاڕ')]),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text('بۆ کێ؟'), findsOneWidget);
    // تەنها کارتی نیشتمانی و دەنگدان
    await t.tap(find.byKey(const ValueKey('kind-کارتی زانیاری')));
    await t.tap(find.byKey(const ValueKey('scope-worker')));
    await t.pumpAndSettle();
    expect(find.text('دروستکردنی PDF • 2 جۆر'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('scope-team')));
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(find.byKey(const ValueKey('doc-print-go'))).onPressed, isNull,
        reason: 'a team must be picked');
    await t.tap(find.byKey(const ValueKey('team-market')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('doc-print-go')));
    await t.pumpAndSettle();
    expect(got!.kinds, {'کارتی نیشتمانی', 'کارتی دەنگدان'});
    expect(got!.scope, 'team');
    expect(got!.team, 'market');
    expect(got!.family, isFalse);
    expect(t.takeException(), isNull);
  });

  test('many people in one PDF', () async {
    final b = _jpg();
    final people = [
      for (final n in ['ئەحمەد', 'سەلام', 'کاروان'])
        PrintPerson(
          name: n,
          owners: DocumentsPdf.group(
              [_d('$n-f', 'کارتی نیشتمانی - پێشەوە'), _d('$n-b', 'کارتی نیشتمانی - پشتەوە')], {'$n-f': b, '$n-b': b}),
        ),
    ];
    final pdf = await DocumentsPdf.buildMany(people);
    final text = String.fromCharCodes(pdf);
    expect(RegExp(r'/Type\s*/Page[^s]').allMatches(text).length, 3, reason: 'each person starts a new page');
  });
}

