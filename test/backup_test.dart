// test/backup_test.dart
//
// 💾 یەدەگ: هەموو خشتەکان، فایلێکی دروست، ڕۆژی جارێک، و هیچ شتێکی تر ناسڕێتەوە.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/backup_screen.dart';
import 'package:kalar_waste_attendance/screens/admin/readiness_screen.dart';
import 'package:kalar_waste_attendance/services/backup_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  late Directory dir;
  late Map<String, List<Map<String, Object?>>> db;
  late List<Map<String, Object>> files;
  late List<(int, String)> saved;
  late List<String> downloaded;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('kalar-backup-test');
    db = {
      'workers': [for (var i = 1; i <= 4500; i++) {'id': i, 'name': 'کرێکار $i'}],
      'closed_months': [{'month': '2026-11-01', 'payroll': [{'net': 300000}]}],
      'store_moves': [],
      '_accounts': [{'id': 'u1', 'email': 'a@b'}],
    };
    files = [];
    saved = [];
    downloaded = [];
    Backup.index = () async => {'tables': {for (final e in db.entries) e.key: e.value.length}, 'files': files};
    Backup.rows = (t, from, limit) async => db[t]!.skip(from).take(limit).toList();
    Backup.saved = (rows, where) async => saved.add((rows, where));
    Backup.download = (f) async {
      downloaded.add('${f.bucket}/${f.name}');
      return Uint8List.fromList(List.filled(f.size, 7));
    };
    AutoBackup.debugFolder = Directory('${dir.path}/Kalar-Backup');
    AutoBackup.clock = () => DateTime(2026, 12, 26, 8);
  });
  tearDown(() {
    AutoBackup.debugFolder = null;
    AutoBackup.clock = DateTime.now;
    dir.deleteSync(recursive: true);
  });

  File day(String d) => File('${AutoBackup.debugFolder!.path}/kalar-$d.zip');
  List<dynamic> table(File f, String name) =>
      jsonDecode(utf8.decode(ZipDecoder().decodeBytes(f.readAsBytesSync()).findFile('$name.json')!.content as List<int>)) as List;

  test('every row of every table is in the file', () async {
    expect(await AutoBackup.run(), isTrue);
    final f = day('2026-12-26');
    expect(table(f, 'workers').length, 4500, reason: 'more than one page');
    expect({for (final w in table(f, 'workers')) (w as Map)['id']}.length, 4500);
    expect(table(f, 'closed_months').single['payroll'][0]['net'], 300000);
    expect(table(f, 'store_moves'), isEmpty);
    expect(saved, [(4502, 'Kalar-Backup')], reason: 'the server knows a backup exists');
    expect(AutoBackup.debugFolder!.listSync().where((e) => e.path.endsWith('.part')), isEmpty);
  });

  test('once a day, by itself', () async {
    await AutoBackup.daily();
    await AutoBackup.daily();
    expect(saved.length, 1);
    AutoBackup.clock = () => DateTime(2026, 12, 27, 7);
    await AutoBackup.daily();
    expect(saved.length, 2);
    expect(day('2026-12-27').existsSync(), isTrue);
  });

  test('switched off on a shared computer: only by hand', () async {
    await AutoBackup.setOn(false);
    await AutoBackup.daily();
    expect(saved, isEmpty);
    expect(await AutoBackup.run(), isTrue);
    expect(saved.length, 1);
    await AutoBackup.setOn(true);
    AutoBackup.clock = () => DateTime(2026, 12, 27, 7);
    await AutoBackup.daily();
    expect(saved.length, 2);
  });

  test('a table that cannot be read: not called a backup, and yesterday stays', () async {
    await AutoBackup.run();
    AutoBackup.clock = () => DateTime(2026, 12, 27, 7);
    Backup.rows = (t, from, limit) async => t == 'closed_months'
        ? throw const PostgrestException(message: 'permission denied', code: '42501')
        : db[t]!.skip(from).take(limit).toList();
    expect(await AutoBackup.run(), isFalse);
    expect(AutoBackup.state.value.error, contains('closed_months'));
    expect(saved.length, 1);
    expect(day('2026-12-27').existsSync(), isFalse);
    expect(day('2026-12-26').existsSync(), isTrue);
    // نیوەکە هەڵدەگیرێت، بە ناوێکی تر، و دواتر کە تەواوەکە هات لادەبرێت
    expect(table(day('2026-12-27-incomplete'), 'workers').length, 4500);
    Backup.rows = (t, from, limit) async => db[t]!.skip(from).take(limit).toList();
    await AutoBackup.daily();
    expect(day('2026-12-27').existsSync(), isTrue);
    expect(day('2026-12-27-incomplete').existsSync(), isFalse);
  });

  test('no internet in the middle: tries again at the next check', () async {
    Backup.rows = (t, from, limit) async => throw const SocketException('Network is unreachable');
    await AutoBackup.daily();
    expect(saved, isEmpty);
    Backup.rows = (t, from, limit) async => db[t]!.skip(from).take(limit).toList();
    await AutoBackup.daily();
    expect(saved.length, 1);
  });

  test('old backups: thirty days and the first of every month stay, other files are never touched', () async {
    final d = AutoBackup.debugFolder!..createSync(recursive: true);
    for (final n in ['kalar-2026-09-03.zip', 'kalar-2026-09-20.zip', 'kalar-2026-11-02.zip', 'kalar-2026-11-20.zip',
        'kalar-2026-11-28.zip', 'kalar-2026-12-20.zip', 'مووچەی من.xlsx', 'kalar-old.zip', 'backup_2026-09-01.zip']) {
      File('${d.path}/$n').writeAsStringSync('x');
    }
    await AutoBackup.run();
    final left = {for (final f in d.listSync().whereType<File>()) f.uri.pathSegments.last};
    expect(left.contains('kalar-2026-09-20.zip'), isFalse);
    expect(left.contains('kalar-2026-11-20.zip'), isFalse);
    expect(left, containsAll([
      'kalar-2026-09-03.zip', 'kalar-2026-11-02.zip', 'kalar-2026-11-28.zip', 'kalar-2026-12-20.zip',
      'kalar-2026-12-26.zip', 'مووچەی من.xlsx', 'kalar-old.zip', 'backup_2026-09-01.zip',
    ]));
  });

  test('documents: only the new ones, and never outside the folder', () async {
    files = [
      {'bucket': 'worker_docs', 'name': '12/id front.jpg', 'size': 40},
      {'bucket': 'worker_docs', 'name': '../../evil.txt', 'size': 5},
      {'bucket': 'store', 'name': r'receipts\..\x.jpg', 'size': 5},
    ];
    await AutoBackup.run();
    expect(downloaded, ['worker_docs/12/id front.jpg']);
    expect(File('${AutoBackup.debugFolder!.path}/files/worker_docs/12/id front.jpg').lengthSync(), 40);
    files.add({'bucket': 'complaints', 'name': 'fines/3/1.jpg', 'size': 9});
    await AutoBackup.run();
    expect(downloaded, ['worker_docs/12/id front.jpg', 'complaints/fines/3/1.jpg']);
    expect(dir.listSync().map((e) => e.uri.pathSegments.where((s) => s.isNotEmpty).last), ['Kalar-Backup']);
  });

  test('the checklist: no backup, an old one, one admin', () {
    final now = DateTime(2026, 12, 26);
    ({DateTime at, String by, String where}) at(int days) => (at: now.subtract(Duration(days: days)), by: '', where: '');
    Map<String, int> items(SafetyStatus s) => {for (final i in s.items) i.key: i.count};
    expect(items(SafetyStatus(admins: 1, now: now)), {'no_backup': 1, 'one_admin': 1});
    expect(items(SafetyStatus(admins: 2, now: now, backup: at(2))), {'no_backup': 0, 'one_admin': 0});
    expect(items(SafetyStatus(admins: 2, now: now, backup: at(9)))['no_backup'], 1);
    final s = SafetyStatus.fromJson({'backup': {'at': '2026-12-25T05:00:00Z', 'by': 'هاوڕێ', 'where': 'Kalar-Backup'}, 'admins': 1, 'now': '2026-12-26T05:00:00Z'});
    expect((s.backup!.by, s.admins, s.backupFresh), ('هاوڕێ', 1, true));
  });

  testWidgets('the page says plainly when there is no backup, and takes one', (t) async {
    t.view.physicalSize = const Size(420, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var have = false;
    SafetyStatus.load = () async => SafetyStatus(
        admins: 1, backup: have ? (at: DateTime.now(), by: 'هاوڕێ', where: 'Kalar-Backup') : null);
    db = {'workers': [{'id': 1}]};
    Backup.saved = (_, _) async => have = true;
    await t.pumpWidget(const MaterialApp(home: BackupScreen()));
    await t.pump();
    await t.pump();
    expect(find.text('هێشتا هیچ یەدەگێک نییە'), findsOneWidget);
    await t.runAsync(() async {
      await t.tap(find.byKey(const Key('backup-now')));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('داتاکان پارێزراون'), findsOneWidget);
    expect(find.byKey(const Key('backup-folder')), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 5));
  });
}
