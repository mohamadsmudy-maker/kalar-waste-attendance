// lib/screens/admin/purge_screen.dart
//
// 🗑 سڕینەوەی مانگە کۆنەکان (سەرپەرشتیار): بۆ بەتاڵکردنی جێگا لە سێرڤەر.
// پاراستن: تەنها مانگی داخراوی کۆنتر لە ٣ مانگ، تەنها دوای یەدەگێکی تەواو لە ٢٤ کاتژمێری ڕابردوودا،
// و دەبێت مانگەکە بنووسرێت (2025-07). مووچەی داخراو و دانی مووچە ناسڕدرێنەوە.
import 'package:flutter/material.dart';

import '../../services/purge_service.dart';
import '../../services/store_report.dart' show kuMonths;
import '../../theme.dart';
import '../../widgets/att_alert.dart';
import '../../widgets/pro_frame.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';
import 'backup_screen.dart';

class PurgeScreen extends StatefulWidget {
  const PurgeScreen({super.key});

  @override
  State<PurgeScreen> createState() => _PurgeScreenState();
}

class _PurgeScreenState extends State<PurgeScreen> {
  PurgeInfo? _info;
  String? _error;
  DateTime? _busy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final i = await PurgeService.loader();
      if (mounted) setState(() => _info = i);
    } catch (e) {
      debugPrint('⚠️ purge months: $e');
      if (mounted) setState(() => _error = friendlyError(e, 'نەتوانرا بار بکرێت'));
    }
  }

  static String _name(DateTime m) => '${kuMonths[m.month - 1]} ${m.year}';

  Future<void> _backup() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BackupScreen()));
    if (mounted) _load();
  }

  Future<void> _purge(PurgeMonth m) async {
    final typed = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (c, set) => AttAlert(
            icon: Icon(Icons.delete_forever_rounded, color: attRed),
            title: Text('سڕینەوەی ${_name(m.month)}؟'),
            content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                'ئامادەبوون، دەوام، شوێن، لێبڕین و مۆڵەتی ئەم مانگە بە یەکجاری لە سێرڤەر دەسڕدرێنەوە '
                '(${m.rows} ڕیزی ئامادەبوون). مووچەی داخراو دەمێنێت. '
                'تەنها لە فایلی یەدەگەکەدا دەمێننەوە.',
                style: const TextStyle(height: 1.5),
              ),
              const SizedBox(height: 12),
              Text('بۆ دڵنیابوون بنووسە: ${m.code}', style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              TextField(
                key: const Key('purge-confirm'),
                controller: typed,
                autofocus: true,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(hintText: m.code, border: const OutlineInputBorder()),
                onChanged: (_) => set(() {}),
              ),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('پاشگەزبوونەوە')),
              FilledButton(
                key: const Key('purge-go'),
                style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attRed)),
                onPressed: typed.text.trim() == m.code ? () => Navigator.pop(c, true) : null,
                child: const Text('سڕینەوە'),
              ),
            ],
          ),
        ),
      ),
    );
    // (لێرە dispose ناکرێت: دیالۆگەکە هێشتا خەریکی داخستنە)
    final confirm = typed.text.trim();
    if (ok != true || !mounted) return;
    setState(() => _busy = m.month);
    try {
      final r = await PurgeService.purge(m.month, confirm);
      if (!mounted) return;
      if (r['ok'] == true) {
        attSnack(context, '${_name(m.month)} سڕایەوە ✅ (${r['total'] ?? 0} ڕیز)');
      } else {
        attSnack(context, PurgeService.message('${r['error']}'), ok: false);
      }
      await _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'نەسڕایەوە'), ok: false);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Widget _backupState(PurgeInfo i) {
    final ok = i.backupFresh;
    final at = i.backupAt;
    return ProPanel(
      title: 'یەدەگ',
      icon: ok ? Icons.verified_rounded : Icons.gpp_maybe_rounded,
      color: ok ? AppColors.present : attRed,
      children: [
        ProLinkTile(
          key: const Key('purge-backup'),
          icon: ok ? Icons.check_circle_rounded : Icons.backup_rounded,
          color: ok ? AppColors.present : attRed,
          title: ok ? 'یەدەگی ئەمڕۆ هەیە' : 'سەرەتا یەدەگێکی تەواو بگرە',
          subtitle: at == null
              ? 'هێشتا هیچ یەدەگێک نەگیراوە. بێ یەدەگی ٢٤ کاتژمێری ڕابردوو هیچ شتێک ناسڕدرێتەوە.'
              : 'دوایین یەدەگ: ${attAgo(at, time: true)}${i.backupBy.isEmpty ? '' : ' • ${i.backupBy}'}',
          trailing: const Icon(Icons.chevron_left_rounded),
          onTap: _backup,
        ),
      ],
    );
  }

  Widget _month(PurgeMonth m, bool backupOk) {
    final busy = _busy == m.month;
    final why = m.allowed
        ? (backupOk ? 'دەتوانرێت بسڕدرێتەوە' : 'پێویستی بە یەدەگی ئەمڕۆیە')
        : !m.closed
            ? 'مووچەی دانەخراوە'
            : 'هێشتا نوێیە (کەمتر لە ٣ مانگ)';
    return ProLinkTile(
      key: ValueKey('purge-${m.code}'),
      icon: m.allowed ? Icons.delete_outline_rounded : Icons.lock_outline_rounded,
      color: m.allowed && backupOk ? attRed : AppColors.muted,
      title: _name(m.month),
      subtitle: '${m.rows} ڕیزی ئامادەبوون • $why',
      trailing: busy
          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4))
          : m.allowed && backupOk
              ? Icon(Icons.delete_forever_rounded, color: attRed)
              : null,
      onTap: m.allowed && backupOk && _busy == null ? () => _purge(m) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final i = _info;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: ProBar(title: const ProBarTitle('سڕینەوەی مانگە کۆنەکان')),
        body: _error != null
            ? attErrorView(_error!, _load)
            : i == null
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ProPage(maxWidth: ProWidth.form, children: [
                      const ProHint(
                        'بۆ بەتاڵکردنی جێگا لە سێرڤەر. تەنها مانگێک کە مووچەکەی داخراوە و لە ٣ مانگ کۆنترە دەسڕدرێتەوە. '
                        'پێش سڕینەوە دەبێت یەدەگێکی تەواو بگیرێت؛ داتاکان لەو فایلەدا دەمێننەوە.',
                        icon: Icons.shield_rounded,
                      ),
                      const SizedBox(height: 12),
                      _backupState(i),
                      const SizedBox(height: 12),
                      ProPanel(
                        title: 'مانگەکان',
                        icon: Icons.calendar_month_rounded,
                        children: i.months.isEmpty
                            ? [const ProLinkTile(icon: Icons.inbox_rounded, title: 'هیچ مانگێک نییە')]
                            : [for (final m in i.months) _month(m, i.backupFresh)],
                      ),
                    ]),
                  ),
      ),
    );
  }
}
