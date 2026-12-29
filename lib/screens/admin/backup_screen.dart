// lib/screens/admin/backup_screen.dart
//
// 💾 یەدەگ (سەرپەرشتیار): دوایین یەدەگ کەی و لەلایەن کێ بووە، یەدەگی خۆکاری کۆمپیوتەر، و گرتنی یەدەگ ئێستا.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/attendance_service.dart';
import '../../services/backup_service.dart';
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';
import 'purge_screen.dart';
import 'readiness_screen.dart';

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  SafetyStatus? _safety;
  bool _loaded = false;
  String? _progress;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await SafetyStatus.load();
      if (mounted) setState(() => _safety = s);
    } catch (e) {
      debugPrint('⚠️ safety: $e');
    } finally {
      if (mounted) setState(() => _loaded = true);
    }
  }

  Future<void> _now() async {
    setState(() => _progress = 'ئامادەکردن…');
    void step(String table, int n) {
      if (mounted) setState(() => _progress = '$table: $n ڕیز');
    }

    try {
      if (AutoBackup.available) {
        final ok = await AutoBackup.run(onProgress: step);
        if (mounted) {
          attSnack(context, ok ? 'یەدەگ گیرا ✅' : 'یەدەگ نەگیرا: ${AutoBackup.state.value.error}', ok: ok);
        }
      } else {
        await _share(await Backup.build(onProgress: step));
      }
      await _load();
    } catch (e) {
      debugPrint('⚠️ backup: $e');
      if (mounted) attSnack(context, friendlyError(e, 'یەدەگ نەگیرا'), ok: false);
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  /// مۆبایل و وێب: فایلەکە لەگەڵ ئەپێکی تر هاوبەش دەکرێت (Drive، ئیمەیڵ…)
  Future<void> _share(BackupFile b) async {
    final name = 'kalar-${AttendanceService.ymd(DateTime.now())}.zip';
    final ShareResult r;
    if (kIsWeb) {
      r = await SharePlus.instance.share(ShareParams(
          files: [XFile.fromData(b.bytes, mimeType: 'application/zip', name: name)], fileNameOverrides: [name]));
    } else {
      final f = File('${(await getTemporaryDirectory()).path}/$name');
      await f.writeAsBytes(b.bytes, flush: true);
      r = await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'application/zip')], subject: name));
    }
    if (!mounted) return;
    if (!b.complete) {
      attSnack(context, 'یەدەگەکە تەواو نییە؛ نەهێنران: ${b.missing.join('، ')}', ok: false);
      return;
    }
    // تەنها ئەگەر بەڕاستی بۆ شوێنێک نێردرا
    if (r.status == ShareResultStatus.dismissed) return;
    await Backup.saved(b.rows, kIsWeb ? 'وێب' : 'مۆبایل').catchError((Object e) => debugPrint('⚠️ $e'));
    if (mounted) attSnack(context, 'یەدەگ گیرا ✅');
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: ProBar(title: const ProBarTitle('یەدەگ')),
          body: ProPage(maxWidth: ProWidth.form, children: [
            _hero(),
            const SizedBox(height: 14),
            FilledButton.icon(
              key: const Key('backup-now'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
              onPressed: _progress == null ? _now : null,
              icon: _progress == null
                  ? const Icon(Icons.backup_rounded)
                  : const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4)),
              label: Text(_progress ?? 'ئێستا یەدەگ بگرە',
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
            ),
            const SizedBox(height: 14),
            if (AutoBackup.available) _computer() else _phone(),
            const SizedBox(height: 12),
            ProPanel(title: 'جێگای سێرڤەر', icon: Icons.storage_rounded, children: [
              ProLinkTile(
                key: const Key('backup-purge'),
                icon: Icons.delete_sweep_rounded,
                danger: true,
                title: 'سڕینەوەی مانگە کۆنەکان',
                subtitle: 'دوای یەدەگ: ئامادەبوون و دەوامی مانگە داخراوە کۆنەکان لە سێرڤەر دەسڕێتەوە',
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () async {
                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PurgeScreen()));
                  if (mounted) _load();
                },
              ),
            ]),
            const SizedBox(height: 12),
            const ProHint(
              'فایلەکە ناو، ژمارە و مووچەی هەمووانی تێدایە: تەنها لە شوێنێکی پارێزراو هەڵیبگرە و بۆ کەسی مەنێرە. '
              'پاسۆردەکانی تێدا نییە.',
              icon: Icons.lock_outline_rounded,
            ),
          ]),
        ),
      );

  Widget _hero() {
    final b = _safety?.backup;
    final ok = _safety?.backupFresh ?? false;
    final (IconData icon, String title, String sub) = !_loaded
        ? (Icons.hourglass_top_rounded, 'پشکنین…', '')
        : _safety == null
            ? (Icons.cloud_off_rounded, 'دۆخی یەدەگ نەزانرا', 'ئینتەرنێت نییە، یان سێرڤەر هێشتا نوێ نەکراوەتەوە')
            : b == null
                ? (Icons.gpp_bad_rounded, 'هێشتا هیچ یەدەگێک نییە', 'یەکەم یەدەگ ئێستا بگرە: کەمتر لە خولەکێک دەخایەنێت')
                : (
                    ok ? Icons.verified_rounded : Icons.gpp_maybe_rounded,
                    ok ? 'داتاکان پارێزراون' : 'یەدەگەکە کۆن بووە',
                    'دوایین یەدەگ: ${attAgo(b.at, time: true)}${b.by.isEmpty ? '' : ' • ${b.by}'}'
                        '${b.where.isEmpty ? '' : ' • ${b.where}'}',
                  );
    final good = !_loaded || ok || _safety == null;
    return Container(
      key: const Key('backup-state'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: good ? AppColors.emblemGradient : null,
        color: good ? null : AppColors.fill(attRed),
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Row(children: [
        Icon(icon, color: Colors.white, size: 40),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: const TextStyle(color: Colors.white, fontSize: AppText.h2, height: 1.3, fontWeight: FontWeight.w900)),
            if (sub.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(sub, style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: AppText.md, height: 1.5)),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _computer() => ValueListenableBuilder(
        valueListenable: AutoBackup.state,
        builder: (context, s, _) => ProPanel(title: 'خۆکار لەسەر ئەم کۆمپیوتەرە', icon: Icons.computer_rounded, children: [
          ProSwitchTile(
            key: const Key('backup-auto'),
            icon: Icons.event_repeat_rounded,
            title: 'ڕۆژی جارێک',
            subtitle: !s.on
                ? 'کوژاوەتەوە. لە کۆمپیوتەرێکی هاوبەشدا باشترە وا بێت'
                : s.at == null
                    ? 'کاتێک ئەپەکە کراوە بێت، خۆی یەدەگ دەگرێت'
                    : 'دوایین جار: ${attAgo(s.at!, time: true)}. ${AutoBackup.keepDays} ڕۆژی دوایی و یەکەمی هەر مانگێک دەمێننەوە',
            value: s.on,
            onChanged: AutoBackup.setOn,
          ),
          if (s.error != null)
            ProLinkTile(icon: Icons.warning_amber_rounded, color: attRed, title: 'کێشەیەک هەیە', subtitle: s.error),
          if (s.folder != null)
            ProLinkTile(
              key: const Key('backup-folder'),
              icon: Icons.folder_open_rounded,
              title: 'کردنەوەی فۆڵدەر',
              subtitle: s.folder,
              trailing: const Icon(Icons.open_in_new_rounded, size: 20),
              onTap: () async {
                Directory(s.folder!).createSync(recursive: true);
                await launchUrl(Uri.directory(s.folder!));
              },
            ),
        ]),
      );

  Widget _phone() => const ProPanel(title: 'لەم ئامێرەدا', icon: Icons.phone_android_rounded, children: [
        ProLinkTile(
          icon: Icons.ios_share_rounded,
          title: 'فایلێکی zip دروست دەبێت',
          subtitle: 'بینێرە بۆ شوێنێکی خۆت (بۆ نموونە Google Drive). وێنەکانی تێدا نییە.',
        ),
        ProLinkTile(
          icon: Icons.computer_rounded,
          title: 'باشترین ڕێگا: ئەپی کۆمپیوتەر',
          subtitle: 'ڕۆژی جارێک خۆی یەدەگ دەگرێت، بە وێنە و بەڵگەنامەکانیشەوە',
        ),
      ]);
}
