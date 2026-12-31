// lib/services/admin_tools.dart
//
// 🧰 ئامرازەکانی سەرپەرشتیار:
//   • 👥 ئەکاونت بۆ هەموو کرێکاران بە یەکجار + کارتی چاپکراو (ناو، ژمارە، پاسۆرد)
//   • 📲 نوێکردنەوەی ئەپ: سەرپەرشتیار APK بار دەکات، ئەپەکان خۆیان ئاگادار دەبن
//   • 🔔 ئاگادارییەکانی سەرپەرشتیار (داواکاری، GPSی ساختە، ئامادەنەبوونی نەنێردراو، ...)
//   • 🧾 پسوولەی مووچەی هەر کرێکارێک (PDF)
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'attendance_service.dart';
import 'file_export.dart';
import 'payroll_excel.dart';
import '../widgets/att_alert.dart';

SupabaseClient get _db => Supabase.instance.client;

/// ژمارەی build ـی ئەم ئەپە (build_release.ps1 دایدەنێت: --dart-define=APP_BUILD=...)
const appBuild = int.fromEnvironment('APP_BUILD');

/// فۆنتی PDF بۆ ڕاپۆرتەکانی تر
Future<pw.ThemeData> kurdishPdfTheme() => _pdfTheme();

/// لۆگۆی PDF، هەریەکە بۆ شوێنی خۆی (tool/logo_assets.py)
enum PdfLogo {
  /// سەوز، بە ناو و بازنەوە: سەر کاغەزی سپی (کارت، پسوولە، ڕاپۆرت)
  paper('logo_paper'),

  /// سەوز، تەنها نیشانەکە: شوێنی بچووک لەسەر کاغەز (کەمتر لە 36pt)، کە ناوی ناو بازنەکە ناخوێنرێتەوە
  mark('logo_paper_mark'),

  /// زەرد، بە ناو و بازنەوە: سەر شریتی سەوزی تۆخ (ڕووی باج، ڕێنمایی)
  onGreen('logo_on_green'),

  /// زێڕین بە گەڵای سەوز، بە ناو و بازنەوە: چاپی ڕەنگاوڕەنگ لەسەر سپی (پشتی باج)
  color('logo_full');

  const PdfLogo(this.file);

  final String file;
}

Future<pw.MemoryImage?> pdfLogo([PdfLogo kind = PdfLogo.paper]) async {
  try {
    return pw.MemoryImage((await rootBundle.load('assets/images/${kind.file}.png')).buffer.asUint8List());
  } catch (_) {
    return null;
  }
}

const _pdfGreen = PdfColor.fromInt(0xFF14563C); // سەوزی لۆگۆکە
const _pdfMint = PdfColor.fromInt(0xFFE3F3E9);
const _pdfMuted = PdfColor.fromInt(0xFF5E7368);

Future<pw.ThemeData> _pdfTheme() async {
  final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf'));
  return pw.ThemeData.withFont(base: regular, bold: bold);
}

// ═══════════════════════════════════════════════════════════════════
// 👥 ئەکاونتەکان
// ═══════════════════════════════════════════════════════════════════
class CreatedAccount {
  const CreatedAccount({
    required this.workerId,
    required this.name,
    required this.phone,
    required this.team,
    this.password,
    required this.status,
    this.qr,
  });

  final int workerId;
  final String name;
  final String phone;
  final String team;
  final String? password;

  /// 🔳 QR ی چوونەژوورەوە (تەنها کرێکار؛ تەنها کاتی دروستکردن دەزانرێت)
  final String? qr;

  CreatedAccount withQr(String? q) =>
      CreatedAccount(workerId: workerId, name: name, phone: phone, team: team, password: password, status: status, qr: q);

  /// created | linked | exists | bad_phone | taken
  final String status;

  factory CreatedAccount.fromMap(Map<String, dynamic> m) => CreatedAccount(
    workerId: (m['worker_id'] as num).toInt(),
    name: '${m['name'] ?? ''}',
    phone: '${m['phone'] ?? ''}',
    team: '${m['team'] ?? ''}',
    password: m['password'] as String?,
    status: '${m['status'] ?? 'created'}',
    qr: m['qr'] as String?,
  );
}

class AccountService {
  AccountService._();

  /// بۆ تاقیکردنەوە: لەبری Supabase
  @visibleForTesting
  static Future<Object?> Function(String fn, Map<String, dynamic> params)? debugRpc;

  static Future<Object?> _rpc(String fn, Map<String, dynamic> params) async =>
      debugRpc != null ? await debugRpc!(fn, params) : await _db.rpc(fn, params: params);

  /// [team] = null: هەموو تیمەکان
  /// [staff] = true: تەنها ستافی ئیدارە (تیم لەبەرچاو ناگیرێت)
  static Future<List<CreatedAccount>> createAll({String? team, bool staff = false}) async {
    final rows = await _db.rpc('admin_create_accounts',
        params: {'p_team': team, if (staff) 'p_staff': true}) as List;
    return [for (final r in rows) CreatedAccount.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// ئەکاونت بۆ یەک کەس (ستافی نوێ)
  static Future<CreatedAccount> createOne(int workerId) async {
    final rows = await _db.rpc('admin_create_account', params: {'p_worker': workerId}) as List;
    return CreatedAccount.fromMap(Map<String, dynamic>.from(rows.first as Map));
  }

  /// ئەکاونتی کەسێک: {login, role, device_bound} یان null
  static Future<Map<String, dynamic>?> accountOf(int workerId) async {
    final r = await _rpc('admin_worker_account', {'p_worker': workerId});
    return r == null ? null : Map<String, dynamic>.from(r as Map);
  }

  /// پاسۆردی نوێی هەڕەمەکی بۆ یەک کەس → پاسۆرد، یان 'no_account' / 'forbidden'.
  /// تەنها دوای ئەوەی سەرپەرشتیار خۆی «پاسۆردی نوێ» دادەگرێت و دووپاتی دەکاتەوە؛ هیچ شوێنێکی تر نابێت بانگی بکات.
  static Future<String> newPassword(int workerId) async =>
      '${await _rpc('admin_new_password', {'p_worker': workerId})}';

  /// QR بۆ ئەکاونتە تازەکان (کرێکار) زیاد دەکات؛ ئەگەر نەکرا، کارتەکە هەر بە پاسۆرد دەمێنێت
  static Future<List<CreatedAccount>> withQr(List<CreatedAccount> accounts) async {
    if (accounts.isEmpty) return accounts;
    try {
      final r = await _db.rpc('admin_login_qr', params: {'p_workers': [for (final a in accounts) a.workerId]});
      final m = {
        for (final x in (r as List? ?? const []))
          if (x is Map) (x['worker_id'] as num).toInt(): '${x['qr']}',
      };
      return [for (final a in accounts) a.withQr(m[a.workerId])];
    } catch (e) {
      debugPrint('⚠️ login qr: $e');
      return accounts;
    }
  }

  /// کارتی QR ـی نوێ بۆ کەسێک یان هەموو کرێکارانی تیمێک کە ئەکاونتیان هەیە.
  /// QR ـە کۆنەکان یەکسەر کار ناکەن. پاسۆردی کەس ناگۆڕێت.
  static Future<List<CreatedAccount>> qrCards({int? workerId, String? team}) async {
    final r = await _rpc('admin_qr_cards', {'p_worker': workerId, 'p_team': team});
    return [
      for (final x in (r as List? ?? const []))
        if (x is Map) CreatedAccount.fromMap(Map<String, dynamic>.from(x)),
    ];
  }

  /// هەڵوەشاندنەوەی QR (کارت ون بوو) — پاسۆرد وەک خۆی دەمێنێت
  static Future<String> revokeQr(int workerId) async =>
      '${await _db.rpc('admin_revoke_login_qr', params: {'p_worker': workerId})}';

  /// هەموو QR ـەکان هەڵدەوەشێنێتەوە (بۆ نموونە ئەگەر کارتەکان دزران) → ژمارەیان، -1 = ڕێگەپێنەدراو
  static Future<int> revokeAllQr() async =>
      ((await _db.rpc('admin_revoke_all_login_qr')) as num?)?.toInt() ?? 0;

  /// کارتی یەک کەس بە PDF (بۆ چاپ یان ناردن)
  static Future<String?> shareCard(CreatedAccount a, String teamName) async {
    final bytes = await slipsPdf([a], (_) => teamName);
    return exportFile(bytes, 'karti_${a.phone}.pdf', mime: 'application/pdf', subject: 'کارتی ئەکاونت — ${a.name}');
  }

  /// کارتی چاپکراو: ١٠ کارت لە هەر پەڕەیەکی A4 دا (بۆ بڕین)
  static Future<Uint8List> slipsPdf(List<CreatedAccount> accounts, String Function(String) teamName) async {
    final theme = await _pdfTheme();
    final logo = await pdfLogo(PdfLogo.mark);
    final doc = pw.Document(theme: theme);
    pw.Widget card(CreatedAccount a) => pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _pdfGreen, width: 1.2, style: pw.BorderStyle.dashed),
        borderRadius: pw.BorderRadius.circular(10),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          if (logo != null) pw.Image(logo, width: a.qr == null ? 44 : 30, height: a.qr == null ? 44 : 30),
          pw.SizedBox(width: 8),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'ژینگەپارێزی کەلار',
                  style: const pw.TextStyle(fontSize: 8, color: _pdfMuted),
                ),
                pw.Text(a.name, style: pw.TextStyle(fontSize: 12.5, fontWeight: pw.FontWeight.bold)),
                pw.Text(teamName(a.team), style: const pw.TextStyle(fontSize: 9, color: _pdfMuted)),
                pw.SizedBox(height: 5),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: pw.BoxDecoration(color: _pdfMint, borderRadius: pw.BorderRadius.circular(6)),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('ژمارەی مۆبایل:  ${a.phone}', style: pw.TextStyle(fontSize: a.qr == null ? 10.5 : 9)),
                      // کارتی QR ـی نوێ پاسۆردی لەسەر نییە: پاسۆردەکەی وەک خۆی ماوە
                      if (a.password != null)
                        pw.Text(
                          'پاسۆرد:  ${a.password}',
                          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _pdfGreen),
                        ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  a.qr == null
                      ? 'ئەپەکە بکەرەوە، ژمارە و پاسۆرد بنووسە، پاشان «چوونەژوورەوە». پاسۆردەکە بە کەس مەڵێ.'
                      : 'لە ئەپەکە دوگمەی QR دابگرە و ئەم کۆدە بخوێنەوە. کارتەکە بە کەس مەدە.',
                  style: const pw.TextStyle(fontSize: 7.5, color: _pdfMuted),
                ),
              ],
            ),
          ),
          if (a.qr != null) ...[
            pw.SizedBox(width: 6),
            pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              children: [
                pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium),
                  data: a.qr!,
                  width: 84,
                  height: 84,
                  drawText: false,
                ),
                pw.SizedBox(height: 2),
                pw.Text('بۆ چوونەژوورەوە', style: const pw.TextStyle(fontSize: 7, color: _pdfMuted)),
              ],
            ),
          ],
        ],
      ),
    );
    const perPage = 10;
    for (var p = 0; p < accounts.length; p += perPage) {
      final page = accounts.sublist(p, (p + perPage).clamp(0, accounts.length));
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(18),
          textDirection: pw.TextDirection.rtl,
          build: (_) => pw.Column(
            children: [
              // دوو کارت لە هەر ڕیزێکدا (GridView لە RTL دا ستوونی دووەم لە پەڕە دەردەکات)
              for (var r = 0; r < page.length; r += 2) ...[
                if (r > 0) pw.SizedBox(height: 8),
                pw.SizedBox(
                  height: 150,
                  child: pw.Row(
                    children: [
                      for (var k = r; k < r + 2; k++) ...[
                        if (k > r) pw.SizedBox(width: 8),
                        pw.Expanded(child: k < page.length ? card(page[k]) : pw.SizedBox()),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return doc.save();
  }
}

// ═══════════════════════════════════════════════════════════════════
// 📲 نوێکردنەوەی ئەپ
// ═══════════════════════════════════════════════════════════════════
class AppRelease {
  const AppRelease({required this.build, required this.path, this.notes = '', this.at});

  final int build;
  final String path;
  final String notes;
  final DateTime? at;

  static AppRelease? fromJson(Object? v) {
    if (v is! Map) return null;
    final b = (v['build'] as num?)?.toInt();
    final p = v['path'] as String?;
    if (b == null || p == null) return null;
    return AppRelease(build: b, path: p, notes: '${v['notes'] ?? ''}', at: DateTime.tryParse('${v['at'] ?? ''}'));
  }
}

class UpdateService {
  UpdateService._();

  static bool _asked = false;

  static Future<AppRelease?> latest() async => AppRelease.fromJson(await _db.rpc('latest_release'));

  /// لە ئەندرۆید: ئەگەر وەشانێکی نوێتر هەبێت، پەنجەرەیەک پیشان دەدات (یەکجار لە هەر کردنەوەیەک)
  static Future<void> checkAndPrompt(BuildContext context) async {
    if (_asked || kIsWeb || !Platform.isAndroid || appBuild <= 0) return;
    _asked = true;
    try {
      final r = await latest();
      if (r == null || r.build <= appBuild || !context.mounted) return;
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => Directionality(
          textDirection: TextDirection.rtl,
          child: AttAlert(
            icon: const Icon(Icons.system_update_rounded, size: 40),
            title: const Text('وەشانی نوێی ئەپ هەیە'),
            content: Text(
              '${r.notes.isEmpty ? '' : '${r.notes}\n\n'}'
              'دوای دابەزاندن فایلەکە بکەرەوە ← «Install / Update».\n'
              'ئەگەر پرسیاری ڕێگەپێدانی کرد: «Allow from this source» هەڵبکە.',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('دواتر')),
              FilledButton.icon(
                onPressed: () => Navigator.pop(c, true),
                icon: const Icon(Icons.download_rounded),
                label: const Text('دابەزاندن'),
              ),
            ],
          ),
        ),
      );
      if (go != true) return;
      final url = await _db.storage.from('releases').createSignedUrl(r.path, 3600);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('⚠️ update check: $e');
    }
  }

  /// ژمارەی build لە ناوی فایل: ghiyabat-karkaran-29612345.apk
  static int? buildFromName(String name) {
    final m = RegExp(r'(\d{5,})\.apk$').firstMatch(name);
    return m == null ? null : int.tryParse(m[1]!);
  }

  /// سەرپەرشتیار: بارکردنی APK و ناساندنی وەک دوایین وەشان (وەشانە کۆنەکان دەسڕدرێنەوە)
  static Future<String> publish(Uint8List bytes, int build, {String notes = ''}) async {
    final path = 'app-$build.apk';
    await _db.storage
        .from('releases')
        .uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(upsert: true, contentType: 'application/vnd.android.package-archive'),
        );
    final r = '${await _db.rpc('set_release', params: {'p_build': build, 'p_path': path, 'p_notes': notes})}';
    if (r == 'ok') {
      try {
        final old = await _db.storage.from('releases').list();
        final remove = [
          for (final f in old)
            if (f.name != path && f.name.endsWith('.apk')) f.name,
        ];
        if (remove.isNotEmpty) await _db.storage.from('releases').remove(remove);
      } catch (e) {
        debugPrint('⚠️ old releases: $e');
      }
    }
    return r;
  }
}

// ═══════════════════════════════════════════════════════════════════
// 🔔 ئاگادارییەکانی سەرپەرشتیار
// ═══════════════════════════════════════════════════════════════════
/// 📊 کورتەی ٧ ڕۆژی ڕابردوو (سەرپەرشتیار)
class WeeklyReport {
  const WeeklyReport({
    required this.from,
    required this.to,
    this.present = 0,
    this.absent = 0,
    this.topAbsent = const [],
    this.deductions = 0,
    this.deductionCount = 0,
    this.overtimeCount = 0,
    this.leaves = 0,
    this.complaints = 0,
  });

  final DateTime from, to;
  final int present, absent;
  final List<(int workerId, String name, int days)> topAbsent;
  final num deductions;
  final int deductionCount, overtimeCount, leaves, complaints;

  /// ڕێژەی ئامادەبوون (null = هیچ تۆمار نەکراوە)
  double? get rate => present + absent == 0 ? null : present / (present + absent);

  static WeeklyReport? fromJson(Object? v) {
    if (v is! Map) return null;
    int n(String k) => (v[k] as num?)?.toInt() ?? 0;
    return WeeklyReport(
      from: DateTime.tryParse('${v['from']}') ?? DateTime.now(),
      to: DateTime.tryParse('${v['to']}') ?? DateTime.now(),
      present: n('present'),
      absent: n('absent'),
      topAbsent: [
        for (final x in (v['top_absent'] as List? ?? const []))
          if (x is Map) ((x['worker_id'] as num?)?.toInt() ?? 0, '${x['name'] ?? ''}', (x['days'] as num?)?.toInt() ?? 0),
      ],
      deductions: (v['deductions'] as num?) ?? 0,
      deductionCount: n('deduction_count'),
      overtimeCount: n('overtime_count'),
      leaves: n('leaves'),
      complaints: n('complaints'),
    );
  }

  static Future<WeeklyReport?> load() async => fromJson(await _db.rpc('weekly_report'));
}

class AdminAlerts {
  const AdminAlerts(this.counts, this.notSubmitted);

  final Map<String, int> counts;
  final List<String> notSubmitted;

  static const labels = {
    'accounts': 'داواکاریی ئەکاونتی نوێ',
    'devices': 'داوای ڕێگەپێدانی مۆبایلی نوێ',
    'requests': 'داواکاریی زیادکردن/لابردن/چاککردن',
    'leaves': 'داوای مۆڵەت',
    'overtime': 'ئیزافیی چاوەڕوان',
    'faces': 'وێنەی سەرەکی',
    'complaints': 'سکاڵای کراوە',
    'staff_complaints': 'سکاڵای کارمەندان',
    'repairs': 'چاککردنەوەی ئۆتۆمبێل',
    'swaps': 'گۆڕینی ئۆتۆمبێلی چاوەڕوان',
    'lots': 'کەرەستەی کۆن لای چاودێران',
    'mocked': 'GPSی ساختە ئەمڕۆ',
    'missed_checks': 'پشکنینی لەناکاوی وەڵامنەدراو',
    'gps_off': 'لۆکەیشنیان کوژاندەوە لە کاتی کاردا',
    'together': 'دوو مۆبایل پێکەوە (پشکنینی هاوکات)',
    'silent': 'لە کاتی کاردا بێ شوێن (ماوەیەکی زۆر)',
    'outside': 'ئێستا لە دەرەوەی ناوچەی کارن',
    'expiring': 'بەڵگەنامەی بەسەرچوو/نزیک لە بەسەرچوون',
    'review': 'هاتن بۆ سەیرکردن (چاوەڕێی بڕیار)',
    'holds': 'شەفتێک کە کەم کەس دەستیان پێ کردووە (چاوەڕێی بڕیار)',
  };

  /// تەنها لە ئەپەکەدا دەردەکەون: هەموو ڕۆژێک چەندین دانە دەبن، بۆیە مۆبایل ئاگادار ناکەنەوە
  static const _quiet = {'review'};

  int get total => counts.values.fold(0, (a, b) => a + b) + notSubmitted.length;

  /// دێڕە کوردییەکان بۆ پیشاندان
  List<String> get lines => [
    for (final e in labels.entries)
      if ((counts[e.key] ?? 0) > 0) '${e.value}: ${counts[e.key]}',
    for (final t in notSubmitted) 'ئامادەنەبوون نەنێردراوە: $t',
  ];

  static AdminAlerts? fromJson(Object? v) {
    if (v is! Map) return null;
    return AdminAlerts(
      {for (final k in labels.keys) k: (v[k] as num?)?.toInt() ?? 0},
      [for (final t in (v['not_submitted'] as List? ?? const [])) '$t'],
    );
  }

  static Future<AdminAlerts?> load() async => fromJson(await _db.rpc('admin_alerts'));

  /// بڕیارێک لەسەر شتێکی چاوەڕوان درا، لە هەر پەڕەیەکەوە بێت: ژمارە سوورەکانی پانێڵ یەکسەر نوێ دەبنەوە،
  /// نەک دوای پشکنینی داهاتوو (٣ خولەک) یان دوگمەی نوێکردنەوە.
  static final ValueNotifier<int> decided = ValueNotifier(0);
  static void recount() => decided.value++;

  // ── ئاگادارکردنەوەی مۆبایل ─────────────────────────────────────────

  /// جۆرەکانی ئاگادارکردنەوە (هەر جۆرێک لە «کۆنترۆڵ» بۆ ئەم مۆبایلە هەڵدەکرێت/دەکوژێنرێتەوە)
  static const groups = {
    'accounts': ('داواکاریی ئەکاونت', 'کاتێک کەسێک لە ئەپەکە ئەکاونت دروست دەکات و چاوەڕێی پەسەندکردنە'),
    'devices': ('مۆبایلی نوێ', 'کاتێک کرێکارێک مۆبایلەکەی گۆڕیوە و داوای ڕێگەپێدان دەکات'),
    'requests': ('داواکاریی چاودێران', 'زیادکردن، لابردن و چاککردنی ئامادەبوون'),
    'leaves': ('داوای مۆڵەت', 'کاتێک کرێکار یان چاودێر داوای مۆڵەت دەکات'),
    'overtime': ('ئیزافیی پێشنیارکراو', 'ئیزافییەک کە چاودێر نووسیویەتی و پەسەندکردنی دەوێت'),
    'faces': ('وێنەی سەرەکی', 'وێنەی سەرەکیی نوێ بۆ پەسەندکردن'),
    'complaints': ('سکاڵای هاووڵاتیان', 'سکاڵای نوێ'),
    'staff_complaints': ('سکاڵای کارمەندان', 'کرێکار یان چاودێرێک سکاڵایەکی بۆ ناردوویت'),
    'repairs': ('چاککردنەوەی ئۆتۆمبێل', 'ئۆتۆمبێلێک کە پێویستی بە چاککردنەوەیە'),
    'field': ('ئاگادارییەکانی سەر کار', 'GPSی ساختە، لۆکەیشنی کوژاوە، پشکنینی وەڵامنەدراو، دوو مۆبایل پێکەوە، دەرەوەی ناوچە'),
    'not_submitted': ('ئامادەنەبوون نەنێردراوە', 'کاتێک چاودێرێک لە کاتی خۆیدا لیستەکەی نەناردووە'),
    'expiring': ('بەسەرچوونی بەڵگەنامە', 'مۆڵەتی شۆفێری، کارت… یەک مانگ پێش بەسەرچوون'),
    'weekly': ('کورتەی هەفتە', 'هەموو هەینییەک دوای 6ی ئێوارە: ئامادەبوون، ئامادەنەبوون و لێبڕینی هەفتە'),
    'monthly': ('کورتەی مانگ', 'ڕۆژی 1ی هەر مانگێک: ئامادەبوون، لێبڕین، چاککردنەوە، سووتەمەنی و مەخزەنی مانگی پێشوو'),
  };

  /// کلیلی خشتە → جۆر
  static String groupOf(String key) => switch (key) {
        'mocked' || 'missed_checks' || 'gps_off' || 'together' || 'silent' || 'outside' => 'field',
        _ => key,
      };

  /// ناونیشانی ئاگادارکردنەوە بۆ هەر کلیلێک
  static const _titles = {
    'requests': 'داواکاریی نوێی چاودێر',
    'leaves': 'داوای مۆڵەتی نوێ',
    'overtime': 'ئیزافیی نوێ بۆ پەسەندکردن',
    'faces': 'وێنەی سەرەکیی نوێ',
    'complaints': 'سکاڵای نوێی هاووڵاتی',
    'staff_complaints': 'سکاڵای نوێی کارمەند',
    'repairs': 'ئۆتۆمبێل پێویستی بە چاککردنەوەیە',
    'mocked': 'GPSی ساختە',
    'missed_checks': 'پشکنینی لەناکاو وەڵام نەدرایەوە',
    'gps_off': 'لۆکەیشن کوژێنرایەوە لە کاتی کاردا',
    'together': 'دوو مۆبایل پێکەوە',
    'silent': 'کرێکار ماوەیەکی زۆر بێ شوێنە',
    'outside': 'کرێکار لە دەرەوەی ناوچەی کارە',
    'expiring': 'بەڵگەنامەیەک خەریکە بەسەردەچێت',
    'holds': 'کەم کەس دەستیان بە کار کردووە',
  };

  /// کام ئاگادارکردنەوە نوێیە؟ تەنها کاتێک ژمارەیەک زیاد بووە (نەک کەم بوو، بۆ نموونە دوای پەسەندکردن).
  /// [before] null = یەکەم جار لەم مۆبایلە: هیچ ئاگادار ناکاتەوە.
  /// → (کلیل، ناونیشان، دەق)
  static List<(String, String, String)> diff(
    (Map<String, int>, Set<String>)? before,
    AdminAlerts now, {
    Set<String> off = const {},
  }) {
    if (before == null) return const [];
    final (counts, ns) = before;
    final out = <(String, String, String)>[];
    for (final k in labels.keys) {
      final c = now.counts[k] ?? 0, was = counts[k] ?? 0;
      if (c <= was || _quiet.contains(k) || off.contains(groupOf(k))) continue;
      final n = c - was;
      out.add((
        k,
        _titles[k] ?? labels[k]!,
        n == c ? (c == 1 ? 'یەک دانە چاوەڕێی تۆیە' : '$c دانە چاوەڕێی تۆن') : '$n دانەی نوێ • کۆی چاوەڕوان: $c',
      ));
    }
    final freshNs = [for (final t in now.notSubmitted) if (!ns.contains(t)) t];
    if (freshNs.isNotEmpty && !off.contains('not_submitted')) {
      out.add(('not_submitted', 'ئامادەنەبوون نەنێردراوە', freshNs.join('\n')));
    }
    return out;
  }

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static Timer? _timer;
  static const _kCounts = 'admin.alerts.counts';
  static const _kNs = 'admin.alerts.not_submitted';
  static const _kOff = 'admin.alerts.off';

  /// Firebase کار دەکات: سێرڤەر خۆی دەنێرێت، بۆیە ئاگادارکردنەوەی ناوخۆیی دووبارە ناکرێتەوە
  static bool remotePush = false;

  /// دەستلێدانی ئاگادارکردنەوە → کلیلەکەی (ئەپی سەرپەرشتیار بەشی پەیوەندیدار دەکاتەوە)
  static final ValueNotifier<String?> tapped = ValueNotifier(null);

  /// جۆرە کوژێنراوەکان لەم مۆبایلە
  static Future<Set<String>> offGroups() async =>
      (await SharedPreferences.getInstance()).getStringList(_kOff)?.toSet() ?? <String>{};

  static Future<void> setGroup(String group, bool on) async {
    final p = await SharedPreferences.getInstance();
    final off = p.getStringList(_kOff)?.toSet() ?? <String>{};
    on ? off.remove(group) : off.add(group);
    await p.setStringList(_kOff, off.toList());
  }

  /// هەر ٣ خولەک جارێک دەپشکنێت (تا ئەپی سەرپەرشتیار کراوە بێت یان لە پشتەوە بێت)؛ تەنها شتی نوێ ئاگادار دەکاتەوە
  static void startPolling(void Function(AdminAlerts) onUpdate) {
    _timer?.cancel();
    unawaited(_init());
    Future<void> tick() async {
      try {
        final a = await load();
        if (a == null) return;
        onUpdate(a);
        await _notifyNew(a);
      } catch (e) {
        debugPrint('⚠️ admin alerts: $e');
      }
    }

    tick();
    _timer = Timer.periodic(const Duration(minutes: 3), (_) => tick());
  }

  static void stopPolling() {
    _timer?.cancel();
    _timer = null;
  }

  static Future<void> ensureReady() => _init();

  static Future<void> _init() async {
    if (_ready || kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_stat_logo'),
          iOS: DarwinInitializationSettings(),
        ),
        onDidReceiveNotificationResponse: (r) => tapped.value = r.payload,
      );
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
      // کەناڵی ئاگادارکردنەوە پێشوەختە دروست دەکرێت، بۆ ئەوەی پەیامی Firebase ـیش
      // (کاتێک ئەپ داخراوە) بە دەنگ و گرنگیی بەرز بێت
      await android?.createNotificationChannel(const AndroidNotificationChannel(
        'admin_alerts',
        'ئاگادارییەکانی سەرپەرشتیار',
        importance: Importance.high,
      ));
      _ready = true;
      // ئەپەکە بە دەستلێدانی ئاگادارکردنەوە کرایەوە
      final launch = await _plugin.getNotificationAppLaunchDetails();
      final payload = launch?.notificationResponse?.payload;
      if (launch?.didNotificationLaunchApp == true && payload != null) tapped.value = payload;
    } catch (e) {
      debugPrint('⚠️ admin notifications init: $e');
    }
  }

  static Future<void> _notifyNew(AdminAlerts a) async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kCounts);
    (Map<String, int>, Set<String>)? before;
    if (raw != null) {
      final m = <String, int>{};
      for (final part in raw.split(',')) {
        final kv = part.split('=');
        if (kv.length == 2) m[kv[0]] = int.tryParse(kv[1]) ?? 0;
      }
      before = (m, p.getStringList(_kNs)?.toSet() ?? <String>{});
    }
    final off = p.getStringList(_kOff)?.toSet() ?? <String>{};
    final fresh = diff(before, a, off: off);
    await p.setString(_kCounts, [for (final e in a.counts.entries) '${e.key}=${e.value}'].join(','));
    await p.setStringList(_kNs, a.notSubmitted);
    if (fresh.isEmpty || remotePush) return;
    for (final (key, title, body) in fresh) {
      await showLocal(key, title, body);
    }
  }

  /// ئاگادارکردنەوەیەک لەسەر ئەم مۆبایلە (هەروەها بۆ پەیامی Firebase کاتێک ئەپ کراوەیە)
  static Future<void> showLocal(String key, String title, String body) async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    await _init();
    await _plugin.show(
        // هەر جۆرێک ئاگادارکردنەوەی خۆی، یەکتری ناسڕنەوە
        id: 7001 + labels.keys.toList().indexOf(key).clamp(0, 50) + (key == 'not_submitted' ? 60 : 0),
        title: title,
        body: body,
        payload: key,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'admin_alerts',
            'ئاگادارییەکانی سەرپەرشتیار',
            importance: Importance.high,
            priority: Priority.high,
            styleInformation: BigTextStyleInformation(''),
          ),
          iOS: DarwinNotificationDetails(presentSound: true),
        ),
      );
  }
}

// ═══════════════════════════════════════════════════════════════════
// 🧾 پسوولەی مووچە
// ═══════════════════════════════════════════════════════════════════
class PayslipPdf {
  PayslipPdf._();

  static String _m(num v) => AttendanceService.money(v);

  /// پسوولەی مووچە: A4ی پانی، دوو بە پانی و هەتا جێی بێتەوە بە درێژی
  /// پسوولەی سادە: ناو، پیشە، مووچەی مانگانە و کۆی وەرگیراو.
  /// A4ـی ستوونی، دوو بە پانی و هەتا جێی بێتەوە بە درێژی.
  static Future<Uint8List> build(
    List<PayrollRow> rows,
    DateTime month, {
    required String Function(String) teamName,
    required String Function(String) shiftName,
  }) async {
    final theme = await _pdfTheme();
    final logo = await pdfLogo(PdfLogo.mark);
    final doc = pw.Document(theme: theme);
    final ym = '${month.month}/${month.year}';
    pw.Widget slip(PayrollRow r) => pw.Container(
      padding: const pw.EdgeInsets.fromLTRB(8, 3, 8, 3),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _pdfGreen, width: 0.8),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
          if (logo != null) pw.Image(logo, width: 18, height: 18),
          pw.SizedBox(width: 5),
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(r.name, style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold), maxLines: 1),
              pw.Text(
                '${r.title.isEmpty ? '' : '${r.title} • '}${teamName(r.team)} • ${shiftName(r.shift)}',
                style: const pw.TextStyle(fontSize: 7, color: _pdfMuted),
                maxLines: 1,
              ),
            ]),
          ),
          pw.Text('مووچەی $ym', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: _pdfGreen)),
        ]),
        pw.SizedBox(height: 2),
        pw.Row(children: [
          pw.Text('مووچەی مانگانە: ', style: const pw.TextStyle(fontSize: 8.5, color: _pdfMuted)),
          pw.Text('${_m(r.monthlySalary)} د.', style: const pw.TextStyle(fontSize: 9)),
          pw.Spacer(),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: pw.BoxDecoration(color: _pdfMint, borderRadius: pw.BorderRadius.circular(4)),
            child: pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
              pw.Text('کۆی وەرگیراو: ', style: const pw.TextStyle(fontSize: 8.5, color: _pdfMuted)),
              pw.Text('${_m(r.net)} دینار',
                  style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: _pdfGreen)),
            ]),
          ),
        ]),
      ]),
    );
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        textDirection: pw.TextDirection.rtl,
        build: (_) => [
          pw.Table(
            columnWidths: const {0: pw.FlexColumnWidth(), 1: pw.FlexColumnWidth()},
            children: [
              for (var p = 0; p < rows.length; p += 2)
                pw.TableRow(
                  verticalAlignment: pw.TableCellVerticalAlignment.top,
                  children: [
                    for (final x in const [1, 0]) // یەکەم پسوولە لای ڕاست
                      pw.Padding(
                        padding: pw.EdgeInsets.only(left: x == 0 ? 5 : 0, right: x == 1 ? 5 : 0, bottom: 3),
                        child: p + x < rows.length ? slip(rows[p + x]) : pw.SizedBox(),
                      ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
    return doc.save();
  }

  static Future<String?> share(
    List<PayrollRow> rows,
    DateTime month, {
    required String Function(String) teamName,
    required String Function(String) shiftName,
  }) async {
    final bytes = await build(rows, month, teamName: teamName, shiftName: shiftName);
    return exportFile(
      bytes,
      'پسوولەی_مووچە_${month.year}-${month.month}.pdf',
      mime: 'application/pdf',
      subject: 'پسوولەی مووچە',
    );
  }
}
