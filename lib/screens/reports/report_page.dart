// lib/screens/reports/report_page.dart
//
// 📄 پەڕەی هاوبەشی ڕاپۆرت: ماوە، بارکردن، هەڵە، PDF و Excel ـی هەمان خشتەکان.
// هەر ڕاپۆرتێک تەنها داتا، شێوە (left/right) و خشتەکانی خۆی دەدات.
import 'package:flutter/material.dart';

import '../../services/file_export.dart';
import '../../services/hub_pdf.dart';
import '../../services/store_report.dart' show ReportRange, ReportSpan;
import '../../services/xlsx_writer.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import 'report_kit.dart';

/// ناوەڕۆکی فایلی ڕاپۆرت (PDF و Excel هەمان خشتە)
class ReportDoc {
  const ReportDoc({this.kpis = const [], this.attention = const [], this.tables = const []});
  final List<HubPdfKpi> kpis;
  final List<String> attention;
  final List<HubPdfTable> tables;

  /// هەر خشتەیەک پەڕەیەکی Excel؛ ژمارەکان وەک ژمارە دەنووسرێن
  List<XSheet> sheets(String heading) => [
    for (final t in tables)
      if (t.rows.isNotEmpty) _sheet(heading, t),
  ];

  static final _number = RegExp(r'^-?\d[\d,]*(\.\d+)?$');

  static XSheet _sheet(String heading, HubPdfTable t) {
    final sh = XSheet(t.title);
    sh.add([XCell('${t.title} — $heading', XStyle.title)], height: 26);
    sh.merge(1, 0, t.head.length - 1);
    sh.add([for (final h in t.head) XCell(h, XStyle.header)]);
    for (final r in t.rows) {
      sh.add([
        for (final v in r)
          _number.hasMatch(v)
              ? XCell(num.parse(v.replaceAll(',', '')), v.contains('.') ? XStyle.cell : XStyle.money)
              : XCell(v, XStyle.name),
      ]);
    }
    for (var i = 0; i < t.head.length; i++) {
      final longest = t.rows.fold<int>(t.head[i].length, (a, r) => r[i].length > a ? r[i].length : a);
      sh.widths[i] = (longest + 5).clamp(12, 48).toDouble();
    }
    return sh;
  }
}

class ReportPage<T> extends StatefulWidget {
  const ReportPage({
    super.key,
    required this.title,
    required this.subtitle,
    required this.load,
    required this.left,
    required this.right,
    required this.doc,
    this.initial,
    this.period = true,
  });

  final String title, subtitle;
  final Future<T> Function(ReportRange range) load;
  final List<Widget> Function(BuildContext context, T data) left, right;
  final ReportDoc Function(T data) doc;
  final ReportRange? initial;

  /// false: ڕاپۆرتی «ئێستا» (بێ هەفتە/مانگ/ساڵ)
  final bool period;

  @override
  State<ReportPage<T>> createState() => _ReportPageState<T>();
}

class _ReportPageState<T> extends State<ReportPage<T>> {
  late ReportRange _range = widget.initial ?? ReportRange.of(ReportSpan.month, DateTime.now());
  T? _data;
  Object? _error;
  int _seq = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final my = ++_seq;
    setState(() => _error = null);
    try {
      final d = await widget.load(_range);
      if (mounted && my == _seq) setState(() => _data = d);
    } catch (e) {
      if (!mounted || my != _seq) return;
      setState(() => _error = e);
      if (_data != null) attSnack(context, friendlyError(e, 'نوێ نەکرایەوە'), ok: false);
    }
  }

  void _go(ReportRange r) {
    setState(() {
      _range = r;
      _data = null;
    });
    _load();
  }

  String get _heading {
    final n = DateTime.now();
    return widget.period ? _range.label : '${n.day}/${n.month}/${n.year}';
  }

  Future<void> _export({required bool pdf}) async {
    final d = _data;
    if (d == null || _busy) return;
    setState(() => _busy = true);
    try {
      final doc = widget.doc(d);
      final sheets = doc.sheets(_heading);
      if (!pdf && sheets.isEmpty) {
        attSnack(context, 'لەم ماوەیەدا هیچ داتایەک نییە', ok: false);
        return;
      }
      final name = '${widget.title.replaceAll(' ', '-')}-${ReportRange.iso(widget.period ? _range.from : DateTime.now())}';
      final saved = pdf
          ? await exportFile(
              await HubPdf.build(
                heading: widget.title,
                period: _heading,
                kpis: doc.kpis,
                attention: doc.attention,
                tables: doc.tables,
              ),
              '$name.pdf',
              mime: 'application/pdf',
              subject: widget.title,
            )
          : await exportFile(buildXlsx(sheets), '$name.xlsx', subject: widget.title);
      if (saved != null && mounted) attSnack(context, 'پاشەکەوت کرا: $saved');
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'فایلەکە دروست نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final off = d == null || _busy;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.wash,
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w900)),
              Text(
                widget.subtitle,
                style: TextStyle(color: Colors.white.withValues(alpha: .65), fontSize: AppText.sm),
              ),
            ],
          ),
          actions: [
            IconButton(
              key: const Key('report-pdf'),
              tooltip: 'PDF',
              onPressed: off ? null : () => _export(pdf: true),
              icon: const Icon(Icons.picture_as_pdf_rounded),
            ),
            IconButton(
              key: const Key('report-excel'),
              tooltip: 'Excel',
              onPressed: off ? null : () => _export(pdf: false),
              icon: const Icon(Icons.table_view_rounded),
            ),
            IconButton(tooltip: 'نوێکردنەوە', onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
          ],
        ),
        body: Column(
          children: [
            if (widget.period) ReportPeriodBar(range: _range, onChange: _go),
            if (_busy) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: d == null
                  ? (_error != null
                        ? attErrorView(friendlyError(_error!, 'نەتوانرا بار بکرێت'), _load)
                        : const Center(child: CircularProgressIndicator()))
                  : ReportLayout(onRefresh: _load, left: widget.left(context, d), right: widget.right(context, d)),
            ),
          ],
        ),
      ),
    );
  }
}

/// ڕیزێکی پێوەر: ناو، ڕێژە و هێڵ
class ReportMeter extends StatelessWidget {
  const ReportMeter({
    super.key,
    required this.label,
    required this.value,
    required this.share,
    required this.color,
    this.sub = '',
    this.onTap,
  });
  final String label, value, sub;
  final double share;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(AppRadius.sm),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800))),
              const SizedBox(width: 8),
              Text(value, style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.fg(color))),
            ],
          ),
          if (sub.isNotEmpty) Text(sub, style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              minHeight: 7,
              value: share.clamp(0, 1).toDouble(),
              backgroundColor: AppColors.line,
              color: color,
            ),
          ),
        ],
      ),
    ),
  );
}

/// خانەی ژمارە لە کارتێکدا (دوو لە هەر ڕیزێک)
class ReportFacts extends StatelessWidget {
  const ReportFacts(this.facts, {super.key});

  /// (ناو، ژمارە، ڕەنگ)
  final List<(String, String, Color?)> facts;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (label, value, color) in facts)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(child: Text(label, style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600))),
              const SizedBox(width: 8),
              Text(
                value,
                style: TextStyle(fontWeight: FontWeight.w900, color: color == null ? AppColors.ink : AppColors.fg(color)),
              ),
            ],
          ),
        ),
    ],
  );
}

/// یەک لیست لە ناو کارتی «وردەکاری»
class ReportList {
  const ReportList(this.title, this.icon, this.length, this.search, this.row, this.empty);
  final String title, empty;
  final IconData icon;
  final int length;

  /// نووسینی گەڕان بۆ ڕیزی i
  final String Function(int i) search;
  final Widget Function(int i) row;
}

/// کارتی «وردەکاری»: تاب، گەڕان، و ٣٠ ڕیزی یەکەم + «هەمووی»
class ReportLists extends StatefulWidget {
  const ReportLists({super.key, required this.lists, this.hint = 'گەڕان بە ناو'});
  final List<ReportList> lists;
  final String hint;

  @override
  State<ReportLists> createState() => _ReportListsState();
}

class _ReportListsState extends State<ReportLists> {
  static const _first = 30;
  final _q = TextEditingController();
  int _tab = 0;
  bool _all = false;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.lists[_tab];
    final q = _q.text.trim().toLowerCase();
    final hits = [
      for (var i = 0; i < l.length; i++)
        if (q.isEmpty || l.search(i).toLowerCase().contains(q)) i,
    ];
    final show = _all ? hits : hits.take(_first).toList();
    return ReportCard(
      title: 'وردەکاری',
      icon: Icons.list_alt_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReportTabs<int>(
            tabs: [for (final (i, x) in widget.lists.indexed) (i, x.title, x.icon, x.length)],
            value: _tab,
            onChanged: (t) => setState(() {
              _tab = t;
              _all = false;
            }),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('report-search'),
            controller: _q,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              isDense: true,
              hintText: widget.hint,
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: AppColors.wash,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (hits.isEmpty) ReportEmpty(q.isEmpty ? l.empty : 'هیچ نەدۆزرایەوە'),
          for (final i in show) l.row(i),
          if (hits.length > show.length)
            TextButton(
              key: const Key('report-all'),
              onPressed: () => setState(() => _all = true),
              child: Text('هەمووی نیشان بدە (${hits.length})'),
            ),
        ],
      ),
    );
  }
}
