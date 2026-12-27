// lib/screens/admin/shift_work_screen.dart
//
// 🧰 کۆنترۆڵی شەفت (سەرپەرشتیار): ئێوارانی لە ناکاو (گەڵابە، تەنکەر…) و چەند ڕۆژێک لە
// شوێنێکی تر. هەر یەکە ڕیزێکی خۆی لە لیستی مووچەدا هەیە — نەک ئیزافی لەسەر شەفتی بەیانی.
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/server_clock.dart';
import '../../services/shift_work.dart';
import '../../theme.dart';
import '../../widgets/pro_ui.dart' show ProTag;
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('کۆنترۆڵی شەفت'),
        actions: [
          IconButton(
            tooltip: 'جۆرەکانی کار و نرخ',
            onPressed: () => showWorkKinds(context, widget.service),
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      floatingActionButton: canAdd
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
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 100),
              children: [
                _monthBar(data),
                const SizedBox(height: 10),
                if (_error != null)
                  attErrorView(_error!, _load)
                else if (data == null)
                  const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
                else ...[
                  _summary(data),
                  if (data.closed) ...[
                    const SizedBox(height: 10),
                    AttSheetFrame.info('مانگەکە داخراوە: تەنها بینین. بۆ گۆڕین، سەرەتا بیکەرەوە.',
                        color: AppColors.warn, icon: Icons.lock_rounded),
                  ],
                  const SizedBox(height: 12),
                  if (data.rows.isEmpty) _empty(canAdd) else ..._list(data),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _monthBar(ShiftMonth? data) {
    final next = DateTime(_month.year, _month.month + 1);
    return Container(
      height: 50,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(children: [
        IconButton(tooltip: 'مانگی پێشوو', onPressed: () => _shiftMonth(-1), icon: const Icon(Icons.chevron_right_rounded)),
        Expanded(
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(data?.closed == true ? Icons.lock_rounded : Icons.calendar_month_rounded, size: 18, color: AppColors.brand),
            const SizedBox(width: 6),
            Text('مانگی ${_month.month}/${_month.year}',
                style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900)),
          ]),
        ),
        IconButton(
            tooltip: 'مانگی دواتر',
            onPressed: next.isAfter(_today) ? null : () => _shiftMonth(1),
            icon: const Icon(Icons.chevron_left_rounded)),
      ]),
    );
  }

  Widget _summary(ShiftMonth data) {
    final people = {for (final r in data.rows) r.workerId}.length;
    final days = {for (final r in data.rows) r.date}.length;
    final evening = data.rows.where((r) => r.shift == 'evening').length;
    final morning = data.rows.length - evening;
    Widget stat(String label, int value, IconData icon) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            decoration: BoxDecoration(
              color: const Color(0x1AFFFFFF),
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: const Color(0x29FFFFFF)),
            ),
            child: Column(children: [
              Icon(icon, size: 16, color: AppColors.goldSoft),
              const SizedBox(height: 2),
              Text('$value', style: const TextStyle(color: Colors.white, fontSize: AppText.xl, fontWeight: FontWeight.w900)),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.xs, height: 1.3)),
              ),
            ]),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(AppRadius.xl), gradient: AppColors.gradient),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('کۆی پارەی ئیشی شەفت لەم مانگەدا', style: TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.md)),
        Text('${AttendanceService.money(data.money)}\u00A0د.',
            key: const ValueKey('shift-money'),
            style: TextStyle(
                fontFamily: AppTheme.display, color: Colors.white, fontSize: AppText.h1, fontWeight: FontWeight.w900, height: 1.4)),
        const SizedBox(height: 10),
        Row(children: [
          stat('کەس', people, Icons.groups_rounded),
          const SizedBox(width: 8),
          stat('ڕۆژ', days, Icons.event_rounded),
          const SizedBox(width: 8),
          stat('ئێواران', evening, Icons.nights_stay_rounded),
          const SizedBox(width: 8),
          stat('بەیانیان', morning, Icons.wb_sunny_rounded),
        ]),
      ]),
    );
  }

  Widget _empty(bool canAdd) => Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(children: [
          Icon(Icons.swap_horiz_rounded, size: 46, color: AppColors.brand),
          const SizedBox(height: 8),
          const Text('لەم مانگەدا هیچ تۆمار نەکراوە',
              textAlign: TextAlign.center, style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900)),
          const SizedBox(height: 12),
          _hint(Icons.nights_stay_rounded, AppColors.info, 'ئێوارانی لە ناکاو',
              'گەڵابە یان تەنکەر بە ئێوارە دەچێت: ڕیزێکی خۆی لە لیستی ئێواران دەگرێت.'),
          const SizedBox(height: 8),
          _hint(Icons.swap_horiz_rounded, AppColors.warn, 'چەند ڕۆژێک لە شوێنێکی تر',
              'بۆ نموونە 4 ڕۆژ کابیسە و ئەوانی تر سەر جادە: هەر یەکە بە نرخی خۆی. '
                  'ئەگەر چاودێر بە «جێگرەوە دابنێ» هێنابێتی، خۆی لێرە دەردەکەوێت.'),
          if (canAdd) ...[
            const SizedBox(height: 16),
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

  List<Widget> _list(ShiftMonth data) {
    final rows = _rows;
    return [
      SegmentedButton<bool>(
        segments: const [
          ButtonSegment(value: false, label: Text('ڕۆژ بە ڕۆژ'), icon: Icon(Icons.view_day_rounded)),
          ButtonSegment(value: true, label: Text('کەس بە کەس'), icon: Icon(Icons.person_rounded)),
        ],
        selected: {_byPerson},
        onSelectionChanged: (s) => setState(() => _byPerson = s.first),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 8, children: [
        for (final (k, label) in const [(null, 'هەردوو شەفت'), ('evening', 'ئێواران'), ('morning', 'بەیانیان')])
          ChoiceChip(label: Text(label), selected: _shift == k, onSelected: (_) => setState(() => _shift = k)),
      ]),
      const SizedBox(height: 8),
      if (rows.isEmpty)
        attEmptyView(Icons.filter_alt_off_rounded, 'هیچ تۆمارێک بۆ ئەم فلتەرە نییە')
      else if (_byPerson)
        ..._people(data, rows)
      else
        ..._days(data, rows),
    ];
  }

  List<Widget> _days(ShiftMonth data, List<ShiftEntry> rows) {
    final byDay = <DateTime, List<ShiftEntry>>{};
    for (final r in rows) {
      byDay.putIfAbsent(r.date, () => []).add(r);
    }
    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final d in days) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
          child: Row(children: [
            Text('${attWeekday(d)} ${d.day}/${d.month}',
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
            const Spacer(),
            Text('${byDay[d]!.length} کەس', style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
          ]),
        ),
        for (final g in _groups(byDay[d]!)) _groupCard(data, g),
      ],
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

  Widget _groupCard(ShiftMonth data, List<ShiftEntry> g) {
    final first = g.first;
    final color = shiftColor(first.shift);
    final closed = data.closed;
    final notes = {for (final r in g) if (r.note != null) r.note!};
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Icon(shiftIcon(first.shift), color: color, size: 20),
          ),
          const SizedBox(width: 10),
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
      ]),
    );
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

  List<Widget> _people(ShiftMonth data, List<ShiftEntry> rows) {
    final totals = ShiftMonth(rows: rows).totals;
    final byPerson = <int, List<ShiftTotal>>{};
    for (final t in totals) {
      byPerson.putIfAbsent(t.workerId, () => []).add(t);
    }
    int money(List<ShiftTotal> l) => l.fold(0, (a, t) => a + t.money);
    final people = byPerson.values.toList()..sort((a, b) => money(b).compareTo(money(a)));
    return [
      for (final list in people)
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppColors.line),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: Text(list.first.name, style: const TextStyle(fontWeight: FontWeight.w900))),
              Text('${AttendanceService.money(money(list))} د.',
                  style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.brand)),
            ]),
            for (final t in list) ...[
              const SizedBox(height: 6),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(shiftIcon(t.shift), size: 16, color: shiftColor(t.shift)),
                const SizedBox(width: 6),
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
