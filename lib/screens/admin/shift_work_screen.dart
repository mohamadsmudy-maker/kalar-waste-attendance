// lib/screens/admin/shift_work_screen.dart
//
// 🧰 کۆنترۆڵی شەفت (سەرپەرشتیار): ئێوارانی لە ناکاو (گەڵابە، تەنکەر…) و چەند ڕۆژێک لە
// شوێنێکی تر. هەر یەکە ڕیزێکی خۆی لە لیستی مووچەدا هەیە — نەک ئیزافی لەسەر شەفتی بەیانی.
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/server_clock.dart';
import '../../services/shift_work.dart';
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';
import 'shift_work_entry_screen.dart';
import 'shift_work_kinds.dart';

String shiftLabel(String k) => switch (k) { 'morning' => 'بەیانیان', 'evening' => 'ئێواران', _ => k };
IconData shiftIcon(String k) => k == 'evening' ? Icons.nights_stay_rounded : Icons.wb_sunny_rounded;
Color shiftColor(String k) => k == 'evening' ? AppColors.info : AppColors.warn;

class ShiftWorkScreen extends StatefulWidget {
  const ShiftWorkScreen({super.key, this.service = const ShiftWorkService(), this.today});

  final ShiftWorkService service;

  /// بۆ تاقیکردنەوە
  final DateTime? today;

  @override
  State<ShiftWorkScreen> createState() => _ShiftWorkScreenState();
}

class _ShiftWorkScreenState extends State<ShiftWorkScreen> {
  late final DateTime _today = DateUtils.dateOnly(widget.today ?? ServerClock.now());
  late DateTime _month = DateTime(_today.year, _today.month);
  ShiftMonth? _data;
  String? _error;
  String? _shift; // null = هەردوو شەفت
  bool _byPerson = false;
  bool _busy = false;
  int _req = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final req = ++_req;
    try {
      final d = await widget.service.month(_month);
      if (!mounted || req != _req) return;
      setState(() {
        _data = d;
        _error = null;
      });
    } catch (e) {
      if (mounted && req == _req) setState(() => _error = friendlyError(e, 'بار نەبوو'));
    }
  }

  void _shiftMonth(int d) {
    setState(() {
      _month = DateTime(_month.year, _month.month + d);
      _data = null;
      _error = null;
    });
    _load();
  }

  Future<void> _add() async {
    final saved = await Navigator.of(context).push<ShiftSavedResult>(MaterialPageRoute(
        builder: (_) => ShiftWorkEntryScreen(service: widget.service, today: _today, month: _month)));
    if (saved == null || !mounted) return;
    attSnack(context, saved.message);
    setState(() => _month = DateTime(saved.date.year, saved.date.month));
    await _load();
  }

  Future<void> _delete(List<ShiftEntry> rows, String what) async {
    if (_busy) return;
    final ok = await attConfirm(context,
        title: 'سڕینەوەی تۆمار',
        message: '$what\nپارەی ئەم ڕۆژانە لە لیستی مووچە دەردەچێت.',
        action: 'سڕینەوە');
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final r = await widget.service.delete([for (final e in rows) e.id]);
      if (!mounted) return;
      attSnack(context, r == 'ok' ? 'سڕایەوە' : (r == 'closed' ? 'مانگەکە داخراوە' : 'نەسڕایەوە'), ok: r == 'ok');
      await _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'نەسڕایەوە'), ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<ShiftEntry> get _rows => [
        for (final r in _data?.rows ?? const <ShiftEntry>[])
          if (_shift == null || r.shift == _shift) r,
      ];

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final canAdd = data != null && !data.closed;
    final desk = ProDesk.of(context);
    return Scaffold(
      appBar: ProBar(
        title: const ProBarTitle('کۆنترۆڵی شەفت', subtitle: 'ئێوارانی لە ناکاو و ڕۆژانی شوێنی تر'),
        actions: [
          IconButton(
            tooltip: 'جۆرەکانی کار و نرخ',
            onPressed: () => showWorkKinds(context, widget.service),
            icon: const Icon(Icons.tune_rounded),
          ),
          // کۆمپیوتەر: دوگمەکە لە سەرپەڕەدایە و هیچ کارتێک داناپۆشێت
          if (desk && canAdd) ...[
            const SizedBox(width: 6),
            FilledButton.icon(
              key: const ValueKey('shift-add'),
              onPressed: _add,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('تۆمارکردنی ئیش'),
            ),
            const SizedBox(width: 4),
          ],
        ],
      ),
      floatingActionButton: canAdd && !desk
          ? FloatingActionButton.extended(
              key: const ValueKey('shift-add'),
              backgroundColor: AppColors.fill(AppColors.brand),
              foregroundColor: Colors.white,
              onPressed: _add,
              icon: const Icon(Icons.add_rounded),
              label: const Text('تۆمارکردنی ئیش', style: TextStyle(fontWeight: FontWeight.w900)),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: LayoutBuilder(builder: (context, c) {
          final wide = c.maxWidth >= 860;
          final gap = SizedBox(height: wide ? 16 : 12);
          return ProPage(bottom: desk ? 28 : 100, children: [
            if (wide) _summary(data, wide: true) else _monthBar(data),
            gap,
            if (_error != null)
              attErrorView(_error!, _load, card: true)
            else if (data == null)
              const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
            else ...[
              if (!wide) ...[_summary(data), gap],
              if (data.closed) ...[
                AttSheetFrame.info('مانگەکە داخراوە: تەنها بینین. بۆ گۆڕین، سەرەتا بیکەرەوە.',
                    color: AppColors.warn, icon: Icons.lock_rounded),
                gap,
              ],
              if (data.rows.isEmpty) _empty(canAdd) else ..._list(data, wide),
            ],
          ]);
        }),
      ),
    );
  }

  Widget _monthBar(ShiftMonth? data, {bool onDark = false}) => ProMonthBar(
        month: _month,
        onShift: _shiftMonth,
        locked: data?.closed == true,
        canNext: !DateTime(_month.year, _month.month + 1).isAfter(_today),
        onDark: onDark,
      );

  /// کۆی مانگ. شاشەی پان: مانگ، پارە و ژمارەکان لە یەک ڕیزدان (کاتی بارکردنیش مانگەکە دیارە)
  Widget _summary(ShiftMonth? data, {bool wide = false}) {
    final rows = data?.rows ?? const <ShiftEntry>[];
    final evening = rows.where((r) => r.shift == 'evening').length;
    String n(int v) => data == null ? '—' : '$v';
    final stats = [
      ProHeroStat('کەس', n({for (final r in rows) r.workerId}.length), icon: Icons.groups_rounded),
      ProHeroStat('ڕۆژ', n({for (final r in rows) r.date}.length), icon: Icons.event_rounded),
      ProHeroStat('ئێواران', n(evening), icon: Icons.nights_stay_rounded),
      ProHeroStat('بەیانیان', n(rows.length - evening), icon: Icons.wb_sunny_rounded),
    ];
    final total = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      const Text('کۆی پارەی ئیشی شەفت لەم مانگەدا', style: TextStyle(color: ProHero.soft, fontSize: AppText.md)),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(data == null ? '—' : '${AttendanceService.money(data.money)}\u00A0د.',
            key: const ValueKey('shift-money'),
            maxLines: 1,
            style: TextStyle(
                fontFamily: AppTheme.display, color: Colors.white, fontSize: AppText.h1, fontWeight: FontWeight.w900, height: 1.4)),
      ),
    ]);
    if (!wide) {
      return ProHero(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          total,
          const SizedBox(height: 10),
          ProGrid(minWidth: 120, maxCols: 4, minCols: 2, gap: 8, even: true, children: stats),
        ]),
      );
    }
    return ProHero(
      mark: true,
      child: Row(children: [
        SizedBox(width: 260, child: _monthBar(data, onDark: true)),
        const SizedBox(width: 24),
        Expanded(flex: 4, child: total),
        const SizedBox(width: 16),
        Expanded(
          flex: 6,
          child: Row(children: [
            for (final (i, x) in stats.indexed) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: x)],
          ]),
        ),
      ]),
    );
  }

  Widget _empty(bool canAdd) => ProCard(
        padding: const EdgeInsets.all(24),
        child: Column(children: [
          const ProIcon(Icons.swap_horiz_rounded, size: 56),
          const SizedBox(height: 12),
          const Text('لەم مانگەدا هیچ تۆمار نەکراوە',
              textAlign: TextAlign.center, style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900)),
          const SizedBox(height: 16),
          ProGrid(minWidth: 380, maxCols: 2, gap: 16, children: [
            _hint(Icons.nights_stay_rounded, AppColors.info, 'ئێوارانی لە ناکاو',
                'گەڵابە یان تەنکەر بە ئێوارە دەچێت: ڕیزێکی خۆی لە لیستی ئێواران دەگرێت.'),
            _hint(Icons.swap_horiz_rounded, AppColors.warn, 'چەند ڕۆژێک لە شوێنێکی تر',
                'بۆ نموونە 4 ڕۆژ کابیسە و ئەوانی تر سەر جادە: هەر یەکە بە نرخی خۆی. '
                    'ئەگەر چاودێر بە «جێگرەوە دابنێ» هێنابێتی، خۆی لێرە دەردەکەوێت.'),
          ]),
          if (canAdd) ...[
            const SizedBox(height: 20),
            FilledButton.icon(onPressed: _add, icon: const Icon(Icons.add_rounded), label: const Text('تۆمارکردنی ئیش')),
          ],
        ]),
      );

  Widget _hint(IconData icon, Color color, String title, String text) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(text, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, height: 1.5)),
            ]),
          ),
        ],
      );

  List<Widget> _list(ShiftMonth data, bool wide) {
    final rows = _rows;
    final view = SegmentedButton<bool>(
      segments: const [
        ButtonSegment(value: false, label: Text('ڕۆژ بە ڕۆژ'), icon: Icon(Icons.view_day_rounded)),
        ButtonSegment(value: true, label: Text('کەس بە کەس'), icon: Icon(Icons.person_rounded)),
      ],
      selected: {_byPerson},
      onSelectionChanged: (s) => setState(() => _byPerson = s.first),
    );
    final shifts = ProFilterRow(filters: [
      for (final (k, label) in const [(null, 'هەردوو شەفت'), ('evening', 'ئێواران'), ('morning', 'بەیانیان')])
        ProPill(
          icon: k == null ? Icons.apps_rounded : shiftIcon(k),
          label: label,
          selected: _shift == k,
          onTap: () => setState(() => _shift = k),
        ),
    ]);
    return [
      if (wide)
        Row(children: [Expanded(child: shifts), const SizedBox(width: 16), view])
      else ...[
        view,
        const SizedBox(height: 10),
        shifts,
      ],
      const SizedBox(height: 14),
      if (rows.isEmpty)
        attEmptyView(Icons.filter_alt_off_rounded, 'هیچ تۆمارێک بۆ ئەم فلتەرە نییە', card: true)
      else
        attCardGrid(_byPerson ? _people(rows) : _days(data, rows), gap: wide ? 16 : 12, minWidth: 420, even: true),
    ];
  }

  /// هەر ڕۆژێک یەک کارت: کارەکانی ئەو ڕۆژە لە ژێر یەکدان
  List<Widget> _days(ShiftMonth data, List<ShiftEntry> rows) {
    final byDay = <DateTime, List<ShiftEntry>>{};
    for (final r in rows) {
      byDay.putIfAbsent(r.date, () => []).add(r);
    }
    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final d in days)
        ProCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Text('${attWeekday(d)} ${d.day}/${d.month}',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
              ),
              Text('${byDay[d]!.length} کەس', style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
            ]),
            for (final g in _groups(byDay[d]!)) ...[
              const SizedBox(height: 10),
              Divider(height: 1, color: AppColors.line),
              const SizedBox(height: 12),
              _group(data, g),
            ],
          ]),
        ),
    ];
  }

  /// کەسانێک کە هەمان شەفت، ناونیشان، نرخ و سەیارەیان هەیە (جێگرەوەکان بە جیا)
  List<List<ShiftEntry>> _groups(List<ShiftEntry> rows) {
    final by = <(String, String, num, String?, bool), List<ShiftEntry>>{};
    for (final r in rows) {
      by.putIfAbsent((r.shift, r.title, r.salary, r.vehicleLabel, r.auto), () => []).add(r);
    }
    return by.values.toList()
      ..sort((a, b) {
        final c = a.first.shift.compareTo(b.first.shift);
        return c != 0 ? c : a.first.title.compareTo(b.first.title);
      });
  }

  Widget _group(ShiftMonth data, List<ShiftEntry> g) {
    final first = g.first;
    final color = shiftColor(first.shift);
    final closed = data.closed;
    final notes = {for (final r in g) if (r.note != null) r.note!};
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          ProIcon(shiftIcon(first.shift), color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(first.title, style: const TextStyle(fontWeight: FontWeight.w900)),
              Text(
                  '${shiftLabel(first.shift)} • ${AttendanceService.money(first.salary)} / مانگ'
                  '${first.vehicleLabel == null ? '' : ' • ${first.vehicleLabel}'}',
                  style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
            ]),
          ),
          if (first.auto)
            ProTag('جێگرەوە', key: ValueKey('shift-auto-${first.id}'), icon: Icons.swap_horiz_rounded, color: AppColors.warn)
          else if (!closed && g.length > 1)
            IconButton(
              tooltip: 'سڕینەوەی هەموویان',
              onPressed: _busy ? null : () => _delete(g, '${first.title}: ${g.length} کەس، ${first.date.day}/${first.date.month}'),
              icon: Icon(Icons.delete_sweep_rounded, color: AppColors.muted),
            ),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final r in g)
            InputChip(
              key: ValueKey('shift-chip-${r.id}'),
              label: Text(r.name),
              avatar: Icon(r.job == 'driver' ? Icons.local_shipping_rounded : Icons.person_rounded, size: 16),
              deleteButtonTooltipMessage: 'سڕینەوە',
              onDeleted: closed || _busy || r.auto
                  ? null
                  : () => _delete([r], '${r.name} — ${r.title}، ${r.date.day}/${r.date.month}'),
              onPressed: () => _info(r),
            ),
        ]),
        if (notes.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(notes.join('، '), style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
        ],
      ]);
  }

  void _info(ShiftEntry r) => attShowInfo(
      context,
      r.name,
      '${r.title} — ${shiftLabel(r.shift)}\n${attWeekday(r.date)} ${r.date.day}/${r.date.month}/${r.date.year}\n'
      'مووچەی مانگانە: ${AttendanceService.money(r.salary)} د.'
      '${r.vehicleLabel == null ? '' : '\nسەیارە: ${r.vehicleLabel}'}'
      '${r.note == null ? '' : '\n${r.note}'}'
      '${r.by == null ? '' : '\nتۆمارکەر: ${r.by}'}'
      '${r.auto ? '\n\nخۆکار لە لیستی ئامادەبوونەوە هاتووە. بۆ گۆڕینی کارەکە یان نرخەکەی، '
              'هەمان ڕۆژ بە «تۆمارکردنی ئیش» تۆمار بکە.' : ''}');

  List<Widget> _people(List<ShiftEntry> rows) {
    final totals = ShiftMonth(rows: rows).totals;
    final byPerson = <int, List<ShiftTotal>>{};
    for (final t in totals) {
      byPerson.putIfAbsent(t.workerId, () => []).add(t);
    }
    int money(List<ShiftTotal> l) => l.fold(0, (a, t) => a + t.money);
    final people = byPerson.values.toList()..sort((a, b) => money(b).compareTo(money(a)));
    return [
      for (final list in people)
        ProCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Text(list.first.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
              ),
              const SizedBox(width: 12),
              Text('${AttendanceService.money(money(list))} د.',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: AppColors.fg(AppColors.brand))),
            ]),
            for (final t in list) ...[
              const SizedBox(height: 10),
              Divider(height: 1, color: AppColors.line),
              const SizedBox(height: 10),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(shiftIcon(t.shift), size: 18, color: AppColors.fg(shiftColor(t.shift))),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${t.title}${t.auto ? ' (جێگرەوە)' : ''} — ${t.days.length} ڕۆژ × ${AttendanceService.money(t.salary)} ÷ 30'
                        ' = ${AttendanceService.money(t.money)}'),
                    Text('ڕۆژانی ${[for (final d in t.days) d.day].join('، ')}',
                        style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                  ]),
                ),
              ]),
            ],
          ]),
        ),
    ];
  }
}
