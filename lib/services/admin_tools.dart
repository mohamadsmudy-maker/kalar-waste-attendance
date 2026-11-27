// lib/services/admin_tools.dart
//
// 🧰 ئامرازەکانی ئەدمین:
//   • 👥 ئەکاونت بۆ هەموو کرێکاران بە یەکجار + کارتی چاپکراو (ناو، ژمارە، پاسۆرد)
//   • 📲 نوێکردنەوەی ئەپ: ئەدمین APK بار دەکات، ئەپەکان خۆیان ئاگادار دەبن
//   • 🔔 ئاگادارییەکانی ئەدمین (داواکاری، GPSی ساختە، ئامادەنەبوونی نەنێردراو، ...)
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

SupabaseClient get _db => Supabase.instance.client;

/// ژمارەی build ـی ئەم ئەپە (build_release.ps1 دایدەنێت: --dart-define=APP_BUILD=...)
const appBuild = int.fromEnvironment('APP_BUILD');

const _pdfGreen = PdfColor.fromInt(0xFF0A7C3E);
const _pdfMint = PdfColor.fromInt(0xFFE3F3E9);
const _pdfMuted = PdfColor.fromInt(0xFF5E7368);

Future<pw.ThemeData> _pdfTheme() async {
  final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'));
  final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf'));
  return pw.ThemeData.withFont(base: regular, bold: bold);
}

Future<pw.MemoryImage?> _logo() async {
  try {
    return pw.MemoryImage((await rootBundle.load('assets/images/logo.png')).buffer.asUint8List());
  } catch (_) {
    return null;
  }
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
  });

  final int workerId;
  final String name;
  final String phone;
  final String team;
  final String? password;

  /// created | linked | exists | bad_phone | taken
  final String status;

  factory CreatedAccount.fromMap(Map<String, dynamic> m) => CreatedAccount(
    workerId: (m['worker_id'] as num).toInt(),
    name: '${m['name'] ?? ''}',
    phone: '${m['phone'] ?? ''}',
    team: '${m['team'] ?? ''}',
    password: m['password'] as String?,
    status: '${m['status'] ?? ''}',
  );
}

class AccountService {
  AccountService._();

  /// [team] = null: هەموو تیمەکان
  static Future<List<CreatedAccount>> createAll({String? team}) async {
    final rows = await _db.rpc('admin_create_accounts', params: {'p_team': team}) as List;
    return [for (final r in rows) CreatedAccount.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// کارتی چاپکراو: ١٠ کارت لە هەر پەڕەیەکی A4 دا (بۆ بڕین)
  static Future<Uint8List> slipsPdf(List<CreatedAccount> accounts, String Function(String) teamName) async {
    final theme = await _pdfTheme();
    final logo = await _logo();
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
          if (logo != null) pw.Image(logo, width: 44, height: 44),
          pw.SizedBox(width: 8),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'ئامادەبوونی کرێکاران — ژینگەپارێزی کەلار',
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
                      pw.Text('ژمارەی مۆبایل:  ${a.phone}', style: const pw.TextStyle(fontSize: 10.5)),
                      pw.Text(
                        'پاسۆرد:  ${a.password ?? '—'}',
                        style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _pdfGreen),
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'ئەپەکە بکەرەوە، ژمارە و پاسۆرد بنووسە، پاشان «چوونەژوورەوە». پاسۆردەکە بە کەس مەڵێ.',
                  style: const pw.TextStyle(fontSize: 7.5, color: _pdfMuted),
                ),
              ],
            ),
          ),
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
          child: AlertDialog(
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

  /// ئەدمین: بارکردنی APK و ناساندنی وەک دوایین وەشان (وەشانە کۆنەکان دەسڕدرێنەوە)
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
// 🔔 ئاگادارییەکانی ئەدمین
// ═══════════════════════════════════════════════════════════════════
class AdminAlerts {
  const AdminAlerts(this.counts, this.notSubmitted);

  final Map<String, int> counts;
  final List<String> notSubmitted;

  static const labels = {
    'requests': 'داواکاریی زیادکردن/لابردن',
    'leaves': 'داوای مۆڵەت',
    'overtime': 'ئیزافیی چاوەڕوان',
    'faces': 'وێنەی سەرەکی',
    'complaints': 'سکاڵای کراوە',
    'repairs': 'چاککردنەوەی سەیارە',
    'mocked': 'GPSی ساختە ئەمڕۆ',
    'missed_checks': 'پشکنینی لەناکاوی وەڵامنەدراو',
    'gps_off': 'لۆکەیشنیان کوژاندەوە لە کاتی کاردا',
    'together': 'دوو مۆبایل پێکەوە (پشکنینی هاوکات)',
    'silent': 'لە کاتی کاردا بێ شوێن (ماوەیەکی زۆر)',
  };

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

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static Timer? _timer;
  static const _kSeen = 'admin.alerts.seen';

  /// هەر ٥ خولەک جارێک دەپشکنێت (تا ئەپی ئەدمین کراوە بێت)؛ تەنها شتی نوێ ئاگادار دەکاتەوە
  static void startPolling(void Function(AdminAlerts) onUpdate) {
    _timer?.cancel();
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
    _timer = Timer.periodic(const Duration(minutes: 5), (_) => tick());
  }

  static void stopPolling() {
    _timer?.cancel();
    _timer = null;
  }

  static Future<void> _notifyNew(AdminAlerts a) async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    final p = await SharedPreferences.getInstance();
    final seen = p.getStringList(_kSeen)?.toSet() ?? <String>{};
    final now = a.lines.toSet();
    final fresh = now.difference(seen);
    await p.setStringList(_kSeen, now.toList());
    if (fresh.isEmpty) return;
    if (!_ready) {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(),
        ),
      );
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _ready = true;
    }
    await _plugin.show(
      id: 7001,
      title: 'ئامادەبوونی کرێکاران — ئاگاداری',
      body: fresh.join('\n'),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'admin_alerts',
          'ئاگادارییەکانی ئەدمین',
          importance: Importance.high,
          priority: Priority.high,
          styleInformation: BigTextStyleInformation(''),
        ),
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

  /// سێ پسوولە لە هەر پەڕەیەکی A4 دا
  static Future<Uint8List> build(
    List<PayrollRow> rows,
    DateTime month, {
    required String Function(String) teamName,
    required String Function(String) shiftName,
  }) async {
    final theme = await _pdfTheme();
    final logo = await _logo();
    final doc = pw.Document(theme: theme);
    final ym = '${month.month}/${month.year}';
    pw.Widget line(String label, String value, {PdfColor? color, bool bold = false}) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        children: [
          pw.Expanded(
            child: pw.Text(label, style: const pw.TextStyle(fontSize: 10, color: _pdfMuted)),
          ),
          pw.Text(
            value,
            style: pw.TextStyle(
              fontSize: bold ? 12.5 : 10.5,
              color: color,
              fontWeight: bold ? pw.FontWeight.bold : null,
            ),
          ),
        ],
      ),
    );
    pw.Widget slip(PayrollRow r) => pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _pdfGreen, width: 1.2),
        borderRadius: pw.BorderRadius.circular(10),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            children: [
              if (logo != null) pw.Image(logo, width: 38, height: 38),
              pw.SizedBox(width: 8),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'پسوولەی مووچەی مانگی $ym',
                      style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: _pdfGreen),
                    ),
                    pw.Text(
                      'بەڕێوەبەرایەتی خۆڵ و خاشاکی کەلار',
                      style: const pw.TextStyle(fontSize: 8.5, color: _pdfMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          pw.Divider(color: _pdfMint, thickness: 1.2),
          pw.Text(r.name, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          pw.Text(
            '${r.title.isEmpty ? '' : '${r.title} • '}${teamName(r.team)} • ${shiftName(r.shift)}',
            style: const pw.TextStyle(fontSize: 9.5, color: _pdfMuted),
          ),
          pw.SizedBox(height: 6),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  children: [
                    line('مووچەی مانگانە', _m(r.monthlySalary)),
                    line('ڕۆژانی کار', '${r.workDays} ڕۆژ'),
                    line('ڕۆژانی ئامادەنەبوون', '${r.daysAbsent} ڕۆژ'),
                    if (r.daysLeave > 0) line('مۆڵەت', '${r.daysLeave} ڕۆژ'),
                  ],
                ),
              ),
              pw.SizedBox(width: 16),
              pw.Expanded(
                child: pw.Column(
                  children: [
                    if (r.overtimeDays > 0) line('ڕۆژانی ئیزافی', '${r.overtimeDays}'),
                    if (r.overtime > 0) line('ئیزافی و پاداشت', '+${_m(r.overtime)}', color: _pdfGreen),
                    if (r.food > 0) line('دەرماڵەی خواردن', '+${_m(r.food)}', color: _pdfGreen),
                    if (r.deductions > 0) line('لێبڕین', '−${_m(r.deductions)}', color: PdfColors.red700),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: pw.BoxDecoration(color: _pdfMint, borderRadius: pw.BorderRadius.circular(6)),
            child: line('کۆی وەرگیراو', '${_m(r.net)} دینار', color: _pdfGreen, bold: true),
          ),
          if (r.notes.isNotEmpty) ...[
            pw.SizedBox(height: 4),
            pw.Text('تێبینی: ${r.notes}', style: const pw.TextStyle(fontSize: 8.5, color: _pdfMuted), maxLines: 3),
          ],
          pw.Spacer(),
          pw.Row(
            children: [
              pw.Expanded(child: pw.Text('واژۆی وەرگر: ..................', style: const pw.TextStyle(fontSize: 9))),
              pw.Text('واژۆی ژمێریار: ..................', style: const pw.TextStyle(fontSize: 9)),
            ],
          ),
        ],
      ),
    );
    for (var p = 0; p < rows.length; p += 3) {
      final page = rows.sublist(p, (p + 3).clamp(0, rows.length));
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(20),
          textDirection: pw.TextDirection.rtl,
          build: (_) => pw.Column(
            children: [
              for (final (i, r) in page.indexed) ...[if (i > 0) pw.SizedBox(height: 12), pw.Expanded(child: slip(r))],
              for (var k = page.length; k < 3; k++) ...[pw.SizedBox(height: 12), pw.Expanded(child: pw.SizedBox())],
            ],
          ),
        ),
      );
    }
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
