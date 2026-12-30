import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kalar_waste_attendance/services/offline_cache.dart';
import 'package:kalar_waste_attendance/services/offline_http.dart';
import 'package:kalar_waste_attendance/services/read_rpcs.g.dart';

String _jwt(String sub) {
  String b(Map m) => base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return 'Bearer ${b({'alg': 'HS256'})}.${b({'sub': sub, 'role': 'authenticated'})}.sig';
}

void main() {
  setUp(() {
    OfflineHttpClient.memoryStore = {};
    OfflineCache.offline.value = false;
  });

  test('read requests are cached and served offline; writes never are', () async {
    var online = true;
    var calls = 0;
    final inner = MockClient((r) async {
      calls++;
      if (!online) throw const SocketException('Failed host lookup');
      return http.Response('[{"id":1,"name":"کاروان"}]', 200, headers: {'content-type': 'application/json'});
    });
    final c = OfflineHttpClient(inner);
    final url = Uri.parse('https://x.supabase.co/rest/v1/workers?select=*');
    final h = {'Authorization': _jwt('u1')};

    expect((await c.get(url, headers: h)).body, contains('کاروان'));
    expect(OfflineCache.offline.value, isFalse);
    await Future<void>.delayed(Duration.zero);

    online = false;
    final r = await c.get(url, headers: h);
    expect(r.statusCode, 200);
    expect(r.body, contains('کاروان'));
    expect(OfflineCache.offline.value, isTrue);

    // بەکارهێنەرێکی تر زانیاریی ئەم کەسە نابینێت
    await expectLater(c.get(url, headers: {'Authorization': _jwt('u2')}), throwsA(isA<SocketException>()));

    // read-only rpc هەڵدەگیرێت، rpc ی نووسین نا
    online = true;
    final rpc = Uri.parse('https://x.supabase.co/rest/v1/rpc/my_today');
    await c.post(rpc, headers: h, body: '{}');
    await Future<void>.delayed(Duration.zero);
    online = false;
    expect((await c.post(rpc, headers: h, body: '{}')).statusCode, 200);
    final write = Uri.parse('https://x.supabase.co/rest/v1/rpc/store_issue');
    await expectLater(c.post(write, headers: h, body: '{}'), throwsA(isA<SocketException>()));
    await expectLater(c.post(Uri.parse('https://x.supabase.co/rest/v1/adjustments'), headers: h, body: '{}'),
        throwsA(isA<SocketException>()));
    expect(calls, greaterThan(4));
  });

  test('classification', () {
    http.Request req(String m, String p) => http.Request(m, Uri.parse('https://x.supabase.co$p'));
    expect(OfflineHttpClient.isReadRequest(req('GET', '/rest/v1/teams')), isTrue);
    expect(OfflineHttpClient.isReadRequest(req('POST', '/rest/v1/rpc/payroll')), isTrue);
    expect(OfflineHttpClient.isReadRequest(req('POST', '/rest/v1/rpc/submit_attendance')), isFalse);
    expect(OfflineHttpClient.isReadRequest(req('PATCH', '/rest/v1/teams')), isFalse);
    expect(OfflineHttpClient.isReadRequest(req('GET', '/auth/v1/user')), isFalse);
  });

  // فەنکشنێکی نووسین لە لیستەکەدا: بێ ئینتەرنێت وەڵامی کۆن دەدرێتەوە و کارەکە «کراو» دەردەکەوێت بەڵام نەکراوە
  test('the generated list holds no function that writes', () {
    final def = RegExp(r'create (?:or replace )?function public\.(\w+)\s*\((.*?)\bas\s+\$', caseSensitive: false, dotAll: true);
    final readOnly = RegExp(r'\b(stable|immutable)\b', caseSensitive: false);
    final reads = <String, bool>{}; // دوایین پێناسەی هەر فەنکشنێک
    final files = Directory('supabase/migrations').listSync().whereType<File>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    for (final f in files) {
      for (final m in def.allMatches(f.readAsStringSync())) {
        reads[m.group(1)!] = readOnly.hasMatch(m.group(2)!);
      }
    }
    for (final f in ['submit_attendance', 'submit_my_attendance', 'store_issue', 'save_send_place']) {
      expect(reads[f], isFalse, reason: f);
    }
    expect([for (final f in readOnlyRpcs) if (reads[f] != true) f], isEmpty);
  });
}
