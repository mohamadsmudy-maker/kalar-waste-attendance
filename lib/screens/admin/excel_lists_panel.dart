// lib/screens/admin/excel_lists_panel.dart
//
// 📥 «لیستەکان بە Excel» لە ڕێکخستن (تەنها ئەدمین): هەموو ئەو لیستانەی بە Excel نوێ دەکرێنەوە لە یەک شوێن.
// هەر لیستێک: دابەزاندنی لیستی ئێستا، نوێکردنەوە بە فایلێکی گۆڕدراو، و دوایین نوێکردنەوە (کەی و کێ).
// بۆ زۆنێکی نوێ: بەم ڕیزە پڕ دەکرێنەوە.
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/attendance_service.dart';
import '../../services/excel_import.dart';
import '../../services/file_export.dart';
import '../../services/import_lists.dart';
import '../../services/staff_import.dart';
import '../../theme.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';
import 'excel_import_screen.dart';
import 'staff_import_screen.dart';

/// پەڕەی جیا (لە «سیستەم» ی پانێڵەوە)
class ExcelListsScreen extends StatelessWidget {
  const ExcelListsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.paper,
        appBar: AppBar(title: const Text('لیستەکان بە Excel')),
        body: const ProPage(maxWidth: 900, children: [SizedBox(height: 16), ExcelListsPanel()]),
      );
}

/// لیستێک لەم بەشەدا
class ExcelList {
  const ExcelList(this.key, this.icon, this.title, this.columns, this.table);
  final String key;
  final IconData icon;
  final String title;

  /// چی تێدایە (بۆ ڕوونکردنەوە)
  final String columns;

  /// خشتەی audit_log ـەکەی (بۆ دوایین نوێکردنەوە)
  final String table;
}

const excelLists = [
  ExcelList('staff', Icons.groups_rounded, 'کارمەندان', 'ناو، پیشە، تیم، مووچەی هەر شەفتێک، مۆبایل، دۆخ', 'workers'),
  ExcelList(
    'private',
    Icons.badge_rounded,
    'زانیاری تایبەتی کارمەندان',
    'ژمارەی ناسنامە، لەدایکبوون، ناونیشان، کەسی پەیوەندی',
    'worker_private',
  ),
  ExcelList(
    'vehicles',
    Icons.local_shipping_rounded,
    'ئۆتۆمبێل و ئامێر',
    'ناو، تابلۆ، جۆر، شۆفێر، مۆدێل، ساڵ، ڕەنگ، شاسی، گازی مانگانە',
    'vehicles',
  ),
  ExcelList(
    'store',
    Icons.inventory_2_rounded,
    'کەرەستەکانی مەخزەن',
    'ناو، یەکە، جۆر، کەمترین بڕ، ماوەی بەکارهێنان، بڕی ئێستا',
    'store_items',
  ),
];

class ExcelListsPanel extends StatefulWidget {
  const ExcelListsPanel({super.key, this.lastLoader});

  /// بۆ تاقیکردنەوە: خشتە ← (کات، ناو)
  final Future<Map<String, (DateTime, String)>> Function()? lastLoader;

  @override
  State<ExcelListsPanel> createState() => _ExcelListsPanelState();
}

class _ExcelListsPanelState extends State<ExcelListsPanel> {
  Map<String, (DateTime, String)> _last = const {};
  String? _busy;

  @override
  void initState() {
    super.initState();
    _loadLast();
  }

  /// دوایین نوێکردنەوەی هەر لیستێک بە Excel (لە تۆماری گۆڕانکارییەکان)
  static Future<Map<String, (DateTime, String)>> _fetchLast() async {
    final rows =
        await Supabase.instance.client
                .from('audit_log')
                .select('tbl, at, actor_name')
                .like('summary', '%بە Excel%')
                .inFilter('tbl', [for (final l in excelLists) l.table])
                .order('at', ascending: false)
                .limit(40)
            as List;
    final out = <String, (DateTime, String)>{};
    for (final r in rows.cast<Map>()) {
      out.putIfAbsent('${r['tbl']}', () => (DateTime.parse('${r['at']}').toLocal(), '${r['actor_name'] ?? ''}'));
    }
    return out;
  }

  Future<void> _loadLast() async {
    try {
      final m = await (widget.lastLoader ?? _fetchLast)();
      if (mounted) setState(() => _last = m);
    } catch (_) {}
  }

  Future<ImportSpec> Function() _loader(String key) => switch (key) {
    'private' => ImportLists.private,
    'vehicles' => ImportLists.vehicles,
    _ => ImportLists.storeItems,
  };

  String _file(String key) => switch (key) {
    'staff' => 'نوێکردنەوەی_کارمەندان',
    'private' => 'زانیاری_تایبەتی',
    'vehicles' => 'نوێکردنەوەی_ئۆتۆمبێلەکان',
    _ => 'نوێکردنەوەی_مەخزەن',
  };

  Future<void> _download(ExcelList l) async {
    setState(() => _busy = l.key);
    try {
      final bytes = l.key == 'staff'
          ? buildStaffUpdateXlsx(
              workers: await AttendanceService.workers(includeInactive: true),
              teams: await AttendanceService.teams(),
              shifts: await AttendanceService.shifts(),
            )
          : buildImportTemplate(await _loader(l.key)());
      final now = DateTime.now();
      final path = await exportFile(bytes, '${_file(l.key)}_${now.year}-${now.month}-${now.day}.xlsx', subject: l.title);
      if (mounted && path != null) attSnack(context, 'پاشەکەوت کرا: $path');
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'دانەبەزی'), ok: false);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _update(ExcelList l) async {
    Widget page;
    if (l.key == 'staff') {
      setState(() => _busy = l.key);
      try {
        final teams = await AttendanceService.teams(), shifts = await AttendanceService.shifts();
        page = StaffImportScreen(teams: teams, shifts: shifts);
      } catch (e) {
        if (mounted) attSnack(context, friendlyError(e, 'نەکرایەوە'), ok: false);
        return;
      } finally {
        if (mounted) setState(() => _busy = null);
      }
    } else {
      page = ExcelImportScreen(title: '${l.title} بە Excel', load: _loader(l.key), file: _file(l.key));
    }
    if (!mounted) return;
    final done = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => page));
    if (done == true) _loadLast();
  }

  String _when(DateTime t) =>
      '${t.day}/${t.month}/${t.year} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const ProHint(
        'بۆ دەستپێکردنی زۆنێکی نوێ بەم ڕیزە پڕیان بکەرەوە. هەر لیستێک: دابەزێنە، لە Excel بیگۆڕە، پاشان «نوێکردنەوە». '
        'پێش تۆمارکردن هەموو گۆڕانکارییەک پیشانت دەدرێت.',
        icon: Icons.tips_and_updates_rounded,
      ),
      const SizedBox(height: 12),
      for (final (i, l) in excelLists.indexed) ...[if (i > 0) const SizedBox(height: 12), _card(i + 1, l)],
    ],
  );

  Widget _card(int n, ExcelList l) {
    final last = _last[l.table];
    final busy = _busy == l.key;
    final info = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppColors.brand.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Icon(l.icon, color: AppColors.brand),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$n. ${l.title}',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: AppColors.ink),
              ),
              const SizedBox(height: 2),
              Text(
                l.columns,
                style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, height: 1.5),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(last == null ? Icons.history_toggle_off_rounded : Icons.history_rounded, size: 15, color: AppColors.muted),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      last == null
                          ? 'هێشتا بە Excel نوێ نەکراوەتەوە'
                          : 'دوایین نوێکردنەوە: ${_when(last.$1)}${last.$2.isEmpty ? '' : ' — ${last.$2}'}',
                      key: ValueKey('excel-last-${l.key}'),
                      style: TextStyle(fontSize: AppText.xs, color: AppColors.muted, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
    final buttons = Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.end,
      children: [
        OutlinedButton.icon(
          key: ValueKey('excel-download-${l.key}'),
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: busy ? null : () => _download(l),
          icon: busy
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.download_rounded, size: 19),
          label: const Text('دابەزاندن', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        FilledButton.icon(
          key: ValueKey('excel-update-${l.key}'),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: busy ? null : () => _update(l),
          icon: const Icon(Icons.upload_file_rounded, size: 19),
          label: const Text('نوێکردنەوە', style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      ],
    );
    return ProCard(
      key: ValueKey('excel-list-${l.key}'),
      padding: const EdgeInsets.all(16),
      // پان: دوگمەکان لە تەنیشت نووسینەکە؛ تەسک: لە خوارەوە
      child: LayoutBuilder(
        builder: (context, c) => c.maxWidth >= 640
            ? Row(
                children: [
                  Expanded(child: info),
                  const SizedBox(width: 12),
                  buttons,
                ],
              )
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [info, const SizedBox(height: 12), buttons]),
      ),
    );
  }
}
