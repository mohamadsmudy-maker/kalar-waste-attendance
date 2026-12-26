import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kalar_waste_attendance/services/auth_service.dart';
import 'package:kalar_waste_attendance/services/connectivity.dart';
import 'package:kalar_waste_attendance/services/offline_cache.dart';
import 'package:kalar_waste_attendance/services/offline_http.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

String _jwt(String sub, DateTime exp) {
  String b(Map m) => base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return '${b({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${b({'sub': sub, 'role': 'authenticated', 'exp': exp.millisecondsSinceEpoch ~/ 1000})}.c2ln';
}

Map<String, dynamic> _session(DateTime exp, {String refresh = 'r1'}) => {
      'access_token': _jwt('u1', exp),
      'expires_in': 3600,
      'refresh_token': refresh,
      'token_type': 'bearer',
      'user': {'id': 'u1', 'aud': 'authenticated', 'app_metadata': {}, 'user_metadata': {}, 'created_at': '2026-01-01T00:00:00Z'},
    };

/// وەک Supabase.initialize: دانیشتن لە هەمان client ـەوە
({SupabaseClient db, OfflineHttpClient http}) _client(http.Client net) {
  late final SupabaseClient db;
  final c = OfflineHttpClient(net, const Duration(seconds: 20), (token) {
    final s = db.auth.currentSession;
    return s?.refreshToken == token ? s!.toJson() : null;
  });
  db = SupabaseClient('https://x.supabase.co', 'anon', httpClient: c, authOptions: const AuthClientOptions(autoRefreshToken: false));
  return (db: db, http: c);
}

http.Response _json(Object? body, http.Request r, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'}, request: r);

final _fresh = DateTime.now().add(const Duration(hours: 1));
final _expired = DateTime.now().subtract(const Duration(hours: 8));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    OfflineHttpClient.memoryStore = {};
    OfflineCache.offline.value = false;
  });
  tearDown(() {
    AppConnectivity.stop();
    OfflineCache.offline.value = false;
  });

  test('the token expired overnight and there is no internet: saved pages still open, and fast', () async {
    var online = true;
    final net = MockClient((r) async {
      if (!online) throw const SocketException('Failed host lookup');
      return _json([{'id': 7}], r);
    });
    final (:db, http: _) = _client(net);
    addTearDown(db.dispose);
    await db.auth.setInitialSession(jsonEncode(_session(_fresh)));
    await db.rpc('my_today');

    online = false;
    await db.auth.setInitialSession(jsonEncode(_session(_expired)));
    final sw = Stopwatch()..start();
    expect(await db.rpc('my_today'), [{'id': 7}]);
    expect(sw.elapsed, lessThan(const Duration(seconds: 1)));
    expect(db.auth.currentSession, isNotNull, reason: 'still signed in');
  }, timeout: const Timeout(Duration(seconds: 40)));

  test('an expired token never reaches the server, so a kept job is not counted as rejected', () async {
    var online = true;
    final sent = <String>[];
    final net = MockClient((r) async {
      if (!online) throw const SocketException('Failed host lookup');
      sent.add('${r.url.path} ${r.headers['Authorization'] == 'Bearer ${_jwt('u1', _expired)}' ? 'old' : 'ok'}');
      return r.url.path == '/auth/v1/token' ? _json(_session(_fresh, refresh: 'r2'), r) : _json('ok', r);
    });
    final (:db, http: _) = _client(net);
    addTearDown(db.dispose);
    await db.auth.setInitialSession(jsonEncode(_session(_expired)));

    online = false;
    await expectLater(db.rpc('submit_attendance'), throwsA(predicate((e) => isNetworkError(e!), 'a network error')));
    online = true;
    // هێشتا نازانین ئینتەرنێت گەڕاوەتەوە: کلیلە کۆنەکە نانێردرێت
    await expectLater(db.rpc('submit_attendance'), throwsA(predicate((e) => isNetworkError(e!), 'a network error')));
    expect(sent, isEmpty);

    OfflineCache.offline.value = false;
    expect(await db.rpc('submit_attendance'), 'ok');
    expect(sent, ['/auth/v1/token ok', '/rest/v1/rpc/submit_attendance ok']);
    expect(db.auth.currentSession!.refreshToken, 'r2');
  });

  test('the login key: a request that hangs on a dead network does not block the next one', () async {
    var dead = true;
    var refreshes = 0;
    final net = MockClient((r) {
      if (r.url.path == '/auth/v1/token') refreshes++;
      if (dead) return Completer<http.Response>().future;
      return Future.value(r.url.path == '/auth/v1/token' ? _json(_session(_fresh, refresh: 'r2'), r) : _json(['new'], r));
    });
    final (:db, http: _) = _client(net);
    addTearDown(db.dispose);
    await db.auth.setInitialSession(jsonEncode(_session(_expired)));
    AppConnectivity.start(ask: () async => !dead);
    final page = db.rpc('my_today').then<Object?>((r) => r, onError: (Object e) => isNetworkError(e));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await AppConnectivity.check();
    expect((OfflineCache.offline.value, refreshes), (true, 1));
    expect(await page, isTrue, reason: 'nothing saved: told at once that there is no internet');

    dead = false;
    await AppConnectivity.retry();
    expect(await db.rpc('my_today'), ['new']);
    expect((OfflineCache.offline.value, refreshes, db.auth.currentSession!.refreshToken), (false, 2, 'r2'));
  });

  test('one failed request does not leave the app showing old data for ever', () async {
    var online = true;
    var answer = 'old';
    final net = MockClient((r) async {
      if (!online) throw const SocketException('Connection reset');
      return _json([answer], r);
    });
    final c = OfflineHttpClient(net);
    final url = Uri.parse('https://x.supabase.co/rest/v1/teams?select=*');
    await c.get(url);
    await Future<void>.delayed(Duration.zero);

    online = false;
    expect((await c.get(url)).body, contains('old'));
    expect(OfflineCache.offline.value, isTrue);

    AppConnectivity.start(ask: () => OfflineHttpClient.ask(net, 'https://x.supabase.co', 'anon'));
    online = true;
    answer = 'new';
    expect((await c.get(url)).body, contains('old'), reason: 'at once, while the server is asked');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(OfflineCache.offline.value, isFalse);
    expect((await c.get(url)).body, contains('new'));
  });

  test('nobody touches the phone: the internet coming back is still noticed', () async {
    var online = false;
    AppConnectivity.start(ask: () async => online);
    OfflineCache.offline.value = true;
    online = true;
    await Future<void>.delayed(const Duration(milliseconds: 2300));
    expect(OfflineCache.offline.value, isFalse);
  });

  testWidgets('slow internet: the saved copy after 8 seconds, then the answer without asking again', (t) async {
    var delay = Duration.zero;
    var asked = 0;
    final net = MockClient((r) async {
      final n = ++asked;
      await Future<void>.delayed(delay);
      return _json(['answer $n'], r);
    });
    final c = OfflineHttpClient(net);
    final url = Uri.parse('https://x.supabase.co/rest/v1/teams?select=*');
    String? shown;
    void load() => c.get(url).then((r) => shown = r.body);
    load();
    await t.pump(Duration.zero);
    expect(shown, contains('answer 1'));

    delay = const Duration(seconds: 11);
    shown = null;
    load();
    await t.pump(const Duration(seconds: 7));
    expect(shown, isNull);
    await t.pump(const Duration(seconds: 1));
    expect((shown, OfflineCache.offline.value), ('["answer 1"]', true));
    await t.pump(const Duration(seconds: 3));
    expect(OfflineCache.offline.value, isFalse, reason: 'the late answer shows that the server is there');
    load(); // پەڕەکە خۆی نوێ دەبێتەوە
    await t.pump(Duration.zero);
    expect((shown, asked), ('["answer 2"]', 2));
    load(); // دواتر: بە شێوەی ئاسایی لە سێرڤەر
    await t.pump(const Duration(seconds: 20));
    expect(asked, 3);
  });

  test('the network changes while an old check still hangs: asked again at once', () async {
    var alive = false;
    AppConnectivity.start(ask: () => alive ? Future.value(true) : Completer<bool>().future);
    OfflineCache.offline.value = true;
    unawaited(AppConnectivity.check());
    alive = true;
    final sw = Stopwatch()..start();
    expect(await AppConnectivity.retry(), isTrue);
    expect((OfflineCache.offline.value, AppConnectivity.checking.value), (false, false));
    expect(sw.elapsed, lessThan(const Duration(seconds: 1)));
  });

  test('wifi without internet: a page waiting for the server is released with its saved copy', () async {
    var dead = false;
    final net = MockClient((r) => dead ? Completer<http.Response>().future : Future.value(_json(['x'], r)));
    final c = OfflineHttpClient(net);
    final url = Uri.parse('https://x.supabase.co/rest/v1/teams?select=*');
    await c.get(url);
    await Future<void>.delayed(Duration.zero);

    dead = true;
    AppConnectivity.start(ask: () async => false);
    final sw = Stopwatch()..start();
    final page = c.get(url);
    await AppConnectivity.check();
    expect((await page).body, contains('x'));
    // کارێکی نوێ: چاوەڕێی پەیوەندییەکی مردوو ناکات
    await expectLater(c.post(Uri.parse('https://x.supabase.co/rest/v1/rpc/store_issue'), body: '{}'),
        throwsA(isA<http.ClientException>()));
    expect(sw.elapsed, lessThan(const Duration(seconds: 2)));
  });

  test('the same session is not written to the phone again and again while offline', () async {
    const key = 'sb-x-auth-token'; // دەبێت هەر ئەوەی بنەڕەتیی پاکێجەکە بێت، دەنا هەمووان دەچنە دەرەوە
    SharedPreferences.setMockInitialValues({key: 'a'});
    final s = SessionStorage('https://x.supabase.co');
    await s.initialize();
    expect(await s.accessToken(), 'a');
    final p = await SharedPreferences.getInstance();
    await s.persistSession('b');
    expect(p.getString(key), 'b');
    await p.setString(key, 'untouched');
    await s.persistSession('b');
    expect(p.getString(key), 'untouched');
    await s.removePersistedSession();
    await s.persistSession('b');
    expect(p.getString(key), 'b', reason: 'signing in again with the same session is kept');
  });

  test('the server itself is down (503): the saved copy is shown and nothing is counted as rejected', () async {
    var up = true;
    final net = MockClient((r) async => up ? _json(['x'], r) : _json({'message': 'no connection'}, r, 503));
    final c = OfflineHttpClient(net);
    final url = Uri.parse('https://x.supabase.co/rest/v1/teams?select=*');
    await c.get(url);
    await Future<void>.delayed(Duration.zero);
    up = false;
    expect((await c.get(url)).body, contains('x'));
    OfflineCache.offline.value = false;
    await expectLater(c.post(Uri.parse('https://x.supabase.co/rest/v1/rpc/store_issue'), body: '{}'),
        throwsA(predicate((e) => isNetworkError(e!))));
    expect(await OfflineHttpClient.ask(net, 'https://x.supabase.co', 'anon'), isFalse);
  });
}
