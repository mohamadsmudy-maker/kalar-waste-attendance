// lib/screens/admin/shift_work_entry_screen.dart
//
// ➕ تۆمارکردنی ئیشی شەفت: شەفت و جۆری کار ← ڕۆژەکان ← کەسەکان ← (سەیارە و تێبینی).
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/ops_service.dart' show Vehicle;
import '../../services/shift_work.dart';
import '../../theme.dart';
import '../admin/quick_search.dart' show quickMatches;
import '../attendance_widgets.dart';
import '../store/store_widgets.dart' show StoreStep;
import 'shift_work_kinds.dart';
import 'shift_work_screen.dart' show shiftColor, shiftIcon, shiftLabel;

/// ئەنجام بۆ لیستەکە: پەیام و ڕۆژی یەکەم (بۆ کردنەوەی مانگەکەی)
class ShiftSavedResult {
  const ShiftSavedResult(this.message, this.date);

  final String message;
  final DateTime date;
}

/// ژمارەی پارە لە خانەیەک (ژمارەی کوردی/عەرەبیش)؛ null = بەتاڵ یان هەڵە
num? parseMoney(String s) {
  const a = '٠١٢٣٤٥٦٧٨٩', p = '۰۱۲۳۴۵۶۷۸۹';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = a.indexOf(ch), j = p.indexOf(ch);
    b.write(i >= 0 ? '$i' : (j >= 0 ? '$j' : ch));
  }
  final n = int.tryParse(b.toString().replaceAll(RegExp(r'[\s,.٬]'), ''));
  return n == null || n <= 0 || n > 10000000 ? null : n;
}

class _Pick {
  _Pick(this.person, this.job);

  final ShiftPerson person;
  String job; // driver | worker
  num? rate; // null = نرخی سەرەوە
}

class ShiftWorkEntryScreen extends StatefulWidget {
  const ShiftWorkEntryScreen({super.key, required this.service, required this.today, required this.month, this.shift = 'evening'});

  final ShiftWorkService service;
  final DateTime today, month;
  final String shift;

  @override
  State<ShiftWorkEntryScreen> createState() => _ShiftWorkEntryScreenState();
}

class _ShiftWorkEntryScreenState extends State<ShiftWorkEntryScreen> {
  late String _shift = widget.shift;
  late DateTime _calMonth = widget.month.isAfter(widget.today)
      ? DateTime(widget.today.year, widget.today.month)
      : DateTime(widget.month.year, widget.month.month);
  List<WorkKind>? _kinds;
  int? _kindId;
  final _driverRate = TextEditingController();
  final _workerRate = TextEditingController();
  final _dates = <DateTime>{};
  List<ShiftPerson>? _people;
  final _picked = <int, _Pick>{};
  final _note = TextEditingController();
  Vehicle? _vehicle;
  String _q = '';
  String? _filter; // null | driver | worker | picked
  String? _error;
  bool _saving = false;
  bool _done = false;
  int _peopleReq = 0;

  @override
  void initState() {
    super.initState();
    _loadKinds();
    _loadPeople();
  }

  @override
  void dispose() {
    _driverRate.dispose();
    _workerRate.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _loadKinds() async {
    try {
      final k = await widget.service.kinds();
      if (!mounted) return;
      setState(() {
        _kinds = k;
        _error = null;
        if (!_shiftKinds.any((x) => x.id == _kindId)) _selectKind(_shiftKinds.firstOrNull);
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e, 'بار نەبوو'));
    }
  }

  Future<void> _loadPeople() async {
    final req = ++_peopleReq;
    try {
      final p = await widget.service.people(_shift, _dates.toList()..sort());
      if (!mounted || req != _peopleReq) return;
      setState(() {
        _people = p;
        _error = null;
      });
    } catch (e) {
      if (mounted && req == _peopleReq) setState(() => _error = friendlyError(e, 'بار نەبوو'));
    }
  }

  List<WorkKind> get _shiftKinds => [for (final k in _kinds ?? const <WorkKind>[]) if (k.shift == _shift && k.active) k];

  WorkKind? get _kind => _shiftKinds.where((k) => k.id == _kindId).firstOrNull;

  void _selectKind(WorkKind? k) {
    _kindId = k?.id;
    _driverRate.text = k?.driverSalary == null ? '' : '${k!.driverSalary!.round()}';
    _workerRate.text = k?.workerSalary == null ? '' : '${k!.workerSalary!.round()}';
  }

  void _setShift(String s) {
    if (s == _shift) return;
    setState(() {
      _shift = s;
      _people = null;
      _selectKind(_shiftKinds.firstOrNull);
    });
    _loadPeople();
  }

  void _toggleDate(DateTime d) {
    setState(() {
      if (!_dates.remove(d)) _dates.add(d);
    });
    _loadPeople();
  }

  num? _roleRate(String job) => parseMoney(job == 'driver' ? _driverRate.text : _workerRate.text);

  num? _rateOf(_Pick p) => p.rate ?? _roleRate(p.job);

  /// بۆچی دوگمەکە ناچالاکە (null = ئامادەیە)
  String? get _blocked {
    if (_kind == null) return 'جۆری کار هەڵبژێرە';
    if (_dates.isEmpty) return 'ڕۆژ هەڵبژێرە';
    if (_picked.isEmpty) return 'کەس هەڵبژێرە';
    if (_picked.values.any((p) => _rateOf(p) == null)) return 'نرخی مانگانە بنووسە';
    return null;
  }

  int get _estimate => _picked.values.fold(0, (a, p) => a + shiftPay(_rateOf(p) ?? 0, _dates.length));

  Future<void> _save() async {
    final kind = _kind;
    if (_blocked != null || kind == null || _saving) return;
    final dates = _dates.toList()..sort();
    final busy = _picked.values.fold(0, (a, p) {
      final now = _people?.where((x) => x.id == p.person.id).firstOrNull;
      return a + (now?.busy.where((b) => _dates.contains(DateUtils.dateOnly(b.$1))).length ?? 0);
    });
    final ok = await attConfirm(
      context,
      title: 'تۆمارکردنی ئیشی ${shiftLabel(_shift)}',
      message: '${kind.name}: ${_picked.length} کەس × ${dates.length} ڕۆژ\n'
          'کۆی ئەم تۆمارە: ${AttendanceService.money(_estimate)} د.'
          '${busy > 0 ? '\n$busy تۆماری کۆن دەگۆڕدرێت.' : ''}',
      action: 'تۆمار بکە',
      danger: false,
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    try {
      final r = await widget.service.save(
        dates: dates,
        shift: _shift,
        kindId: kind.id,
        vehicleId: _vehicle?.id,
        note: _note.text,
        items: [
          for (final p in _picked.values)
            ShiftItem(workerId: p.person.id, job: p.job, title: kind.title(p.job), salary: _rateOf(p)!),
        ],
      );
      if (!mounted) return;
      if (r.ok) {
        _done = true;
        Navigator.of(context).pop(ShiftSavedResult(r.message, dates.first));
        return;
      }
      attSnack(context, r.message, ok: false);
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'تۆمار نەکرا'), ok: false);
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _pickVehicle() async {
    try {
      final list = await widget.service.vehicles();
      if (!mounted) return;
      final r = await attPickSheet<int>(context, title: 'سەیارە', icon: Icons.local_shipping_rounded, options: [
        (0, 'بێ سەیارە', null),
        for (final v in list) (v.id, v.label, v.driverName),
      ]);
      if (r == null || !mounted) return;
      setState(() => _vehicle = list.where((v) => v.id == r).firstOrNull);
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'سەیارەکان بار نەبوون'), ok: false);
    }
  }

  // ── شێوە ──

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return PopScope(
      canPop: _picked.isEmpty || _done,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final nav = Navigator.of(context);
        final leave = await attConfirm(context,
            title: 'دەرچوون بەبێ تۆمارکردن؟', message: 'هەڵبژاردنەکانت پاشەکەوت نەکراون.', action: 'دەرچوون');
        if (leave && mounted) {
          setState(() => _done = true);
          nav.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('تۆمارکردنی ئیشی شەفت')),
        bottomNavigationBar: _bottomBar(),
        body: _error != null && (_kinds == null || _people == null)
            ? attErrorView(_error!, () {
                setState(() => _error = null);
                _loadKinds();
                _loadPeople();
              })
            : wide
                ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      flex: 5,
                      child: ListView(padding: const EdgeInsets.all(16), children: [
                        _kindStep(),
                        _dateStep(),
                        _extraStep(),
                      ]),
                    ),
                    Expanded(
                      flex: 6,
                      child: CustomScrollView(slivers: [
                        const SliverToBoxAdapter(child: SizedBox(height: 16)),
                        ..._peopleSlivers(const EdgeInsets.fromLTRB(16, 0, 16, 16)),
                      ]),
                    ),
                  ])
                : CustomScrollView(slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      sliver: SliverList.list(children: [_kindStep(), _dateStep()]),
                    ),
                    ..._peopleSlivers(const EdgeInsets.fromLTRB(14, 0, 14, 12)),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                      sliver: SliverToBoxAdapter(child: _extraStep()),
                    ),
                  ]),
      ),
    );
  }

  Widget _card(int n, String title, List<Widget> children, {String? trailing}) => StoreStep(n, title,
      trailing: trailing, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children));

  Widget _kindStep() {
    final kind = _kind;
    // دەقی گەورە: دوو خانەی نرخ لە ژێر یەکتر، بۆ ئەوەی ناونیشانەکان نەبڕێن
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 12.5;
    return _card(1, 'شەفت و جۆری کار', [
      SegmentedButton<String>(
        segments: [
          for (final s in const ['evening', 'morning'])
            ButtonSegment(value: s, label: Text(shiftLabel(s)), icon: Icon(shiftIcon(s), color: shiftColor(s))),
        ],
        selected: {_shift},
        onSelectionChanged: (s) => _setShift(s.first),
      ),
      const SizedBox(height: 10),
      if (_kinds == null)
        const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
      else
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in _shiftKinds)
            ChoiceChip(
              key: ValueKey('kind-${k.id}'),
              label: Text(k.name),
              selected: k.id == _kindId,
              onSelected: (_) => setState(() => _selectKind(k)),
            ),
          ActionChip(
            avatar: const Icon(Icons.edit_rounded, size: 16),
            label: const Text('جۆرەکان'),
            onPressed: () async {
              await showWorkKinds(context, widget.service);
              if (mounted) await _loadKinds();
            },
          ),
        ]),
      if (kind != null) ...[
        const SizedBox(height: 12),
        if (stacked) ...[
          _rateField(const ValueKey('rate-driver'), _driverRate, kind.driverTitle),
          const SizedBox(height: 10),
          _rateField(const ValueKey('rate-worker'), _workerRate, kind.workerTitle),
        ] else
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: _rateField(const ValueKey('rate-driver'), _driverRate, kind.driverTitle)),
            const SizedBox(width: 10),
            Expanded(child: _rateField(const ValueKey('rate-worker'), _workerRate, kind.workerTitle)),
          ]),
        const SizedBox(height: 6),
        Text('نرخی مانگانە (دینار). هەر ڕۆژێک = مانگانە ÷ 30.',
            style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
      ],
    ]);
  }

  Widget _rateField(Key key, TextEditingController c, String label) {
    final n = parseMoney(c.text);
    return TextField(
      key: key,
      controller: c,
      keyboardType: TextInputType.number,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      onChanged: (_) => setState(() {}),
      decoration: InputDecoration(
        labelText: label,
        hintText: 'نرخ',
        helperText: n == null ? null : 'ڕۆژێک ≈ ${AttendanceService.money(shiftPay(n, 1))}',
        helperMaxLines: 2,
      ),
    );
  }

  Widget _dateStep() {
    final sorted = _dates.toList()..sort();
    final yesterday = DateTime(widget.today.year, widget.today.month, widget.today.day - 1);
    return _card(2, 'ڕۆژەکان', [
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final (label, d) in [('ئەمڕۆ', widget.today), ('دوێنێ', yesterday)])
          FilterChip(
            label: Text(label),
            selected: _dates.contains(d),
            onSelected: (_) {
              setState(() => _calMonth = DateTime(d.year, d.month));
              _toggleDate(d);
            },
          ),
        if (_dates.isNotEmpty)
          ActionChip(
            avatar: const Icon(Icons.clear_rounded, size: 16),
            label: const Text('پاککردنەوە'),
            onPressed: () {
              setState(_dates.clear);
              _loadPeople();
            },
          ),
      ]),
      const SizedBox(height: 8),
      // لە ویندۆزیش ڕۆژژمێرەکە بچووک دەمێنێتەوە
      Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: _Calendar(
            month: _calMonth,
            today: widget.today,
            selected: _dates,
            onMonth: (m) => setState(() => _calMonth = m),
            onTap: _toggleDate,
          ),
        ),
      ),
      if (sorted.isNotEmpty) ...[
        const SizedBox(height: 6),
        Text('هەڵبژێردراو (${sorted.length}): ${[for (final d in sorted) '${d.day}/${d.month}'].join('، ')}',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm)),
      ],
    ]);
  }

  List<Widget> _peopleSlivers(EdgeInsets padding) {
    final people = _people;
    // ڕیزبەندییەکە (بە ناو، لە سێرڤەرەوە) ناگۆڕێت: کەسی هەڵبژێردراو لە ژێر پەنجەت ناڕوات
    final shown = [
      for (final p in people ?? const <ShiftPerson>[])
        if ((_filter != 'picked' || _picked.containsKey(p.id)) &&
            (_filter != 'driver' || p.job == 'driver') &&
            (_filter != 'worker' || p.job != 'driver') &&
            (_q.trim().isEmpty || quickMatches(_q.trim(), p.name)))
          p,
    ];
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: padding.copyWith(top: 0, bottom: 0),
          child: _card(3, 'کەسەکان', [
            TextField(
              key: const ValueKey('people-search'),
              onChanged: (v) => setState(() => _q = v),
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'گەڕان بە ناو'),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 6, children: [
              for (final (k, label) in [
                (null, 'هەموو'),
                ('driver', 'شۆفێر'),
                ('worker', 'کرێکار'),
                ('picked', 'هەڵبژێردراو (${_picked.length})'),
              ])
                ChoiceChip(label: Text(label), selected: _filter == k, onSelected: (_) => setState(() => _filter = k)),
              // هەمیشە هەیە: دەرکەوتنی لیستەکە ناجوڵێنێت
              ActionChip(
                avatar: const Icon(Icons.clear_rounded, size: 16),
                label: const Text('لابردنی هەموو'),
                onPressed: _picked.isEmpty ? null : () => setState(_picked.clear),
              ),
            ]),
          ]),
        ),
      ),
      if (people == null)
        const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())))
      else if (shown.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('هیچ کەسێک نەدۆزرایەوە', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
          ),
        )
      else
        SliverPadding(
          padding: padding,
          sliver: SliverList.builder(
            itemCount: shown.length,
            itemBuilder: (_, i) => _personRow(shown[i]),
          ),
        ),
    ];
  }

  Widget _personRow(ShiftPerson p) {
    final pick = _picked[p.id];
    final selected = pick != null;
    final busy = [for (final b in p.busy) if (_dates.contains(DateUtils.dateOnly(b.$1))) b];
    final standing = p.salary != null
        ? 'مووچەی ${shiftLabel(_shift)}: ${AttendanceService.money(p.salary!)}'
        : '${shiftLabel(_shift)}ی نییە';
    void toggle() => setState(() {
          if (selected) {
            _picked.remove(p.id);
          } else {
            _picked[p.id] = _Pick(p, p.job == 'driver' ? 'driver' : 'worker');
          }
        });
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? AppColors.soft(const Color(0xFFEFF8F2)) : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: selected ? AppColors.brand : AppColors.line, width: selected ? 1.6 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('person-${p.id}'),
          onTap: toggle,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 6, 10, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Checkbox(value: selected, onChanged: (_) => toggle()),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text('${p.job == 'driver' ? 'شۆفێر' : 'کرێکار'} • $standing',
                        style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                  ]),
                ),
                if (busy.isNotEmpty)
                  Tooltip(
                    message: busy.map((b) => '${b.$1.day}/${b.$1.month}: ${b.$2}').join('\n'),
                    child: Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text('${busy.length} ڕۆژ تۆمارکراوە', style: const TextStyle(fontSize: AppText.xs)),
                      backgroundColor: AppColors.warn.withValues(alpha: .14),
                    ),
                  ),
              ]),
              if (pick != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 12, top: 4),
                  child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    SegmentedButton<String>(
                      style: const ButtonStyle(visualDensity: VisualDensity.compact),
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 'driver', label: Text('شۆفێر')),
                        ButtonSegment(value: 'worker', label: Text('کرێکار')),
                      ],
                      selected: {pick.job},
                      onSelectionChanged: (s) => setState(() => pick.job = s.first),
                    ),
                    ActionChip(
                      key: ValueKey('rate-${p.id}'),
                      avatar: const Icon(Icons.payments_rounded, size: 16),
                      label: Text(_rateOf(pick) == null ? 'نرخ دیاری بکە' : AttendanceService.money(_rateOf(pick)!)),
                      onPressed: () => _editRate(pick),
                    ),
                  ]),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  Future<void> _editRate(_Pick pick) async {
    final current = _rateOf(pick);
    final r = await promptText(context,
        title: 'نرخی مانگانە بۆ ${pick.person.name}',
        hint: 'بەتاڵ = نرخی سەرەوە',
        action: 'باشە',
        initial: current == null ? '' : '${current.round()}');
    if (r == null || !mounted) return;
    if (r.trim().isEmpty) {
      setState(() => pick.rate = null);
    } else if (parseMoney(r) == null) {
      attSnack(context, 'ژمارەیەکی دروست بنووسە', ok: false);
    } else {
      setState(() => pick.rate = parseMoney(r));
    }
  }

  Widget _extraStep() => _card(4, 'سەیارە و تێبینی', trailing: 'ئارەزوومەندانە', [
        attSheetRow(
          key: const ValueKey('pick-vehicle'),
          icon: Icons.local_shipping_rounded,
          title: _vehicle?.label ?? 'کام سەیارە دەرچوو؟',
          sub: _vehicle == null ? 'هەڵبژێرە' : _vehicle!.driverName,
          onTap: _pickVehicle,
        ),
        TextField(
          controller: _note,
          maxLength: 200,
          decoration: const InputDecoration(labelText: 'تێبینی', hintText: 'بۆ نموونە: کوژاندنەوەی ئاگر، پاککردنەوەی بازاڕ'),
        ),
      ]);

  Widget _bottomBar() {
    final blocked = _blocked;
    return Material(
      color: AppColors.surface,
      elevation: 10,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(blocked ?? '${_picked.length} کەس × ${_dates.length} ڕۆژ',
                    style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                Text('${AttendanceService.money(blocked == null ? _estimate : 0)} د.',
                    key: const ValueKey('estimate'),
                    style: TextStyle(fontSize: AppText.h2, fontWeight: FontWeight.w900, color: AppColors.brand)),
              ]),
            ),
            FilledButton.icon(
              key: const ValueKey('save'),
              style: FilledButton.styleFrom(minimumSize: const Size(140, 50)),
              onPressed: blocked != null || _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2))
                  : const Icon(Icons.check_rounded),
              label: const Text('تۆمارکردن', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// ڕۆژژمێرێکی بچووک کە چەند ڕۆژێکی تێدا هەڵدەبژێردرێت (هەفتە لە شەممەوە)
class _Calendar extends StatelessWidget {
  const _Calendar({required this.month, required this.today, required this.selected, required this.onMonth, required this.onTap});

  final DateTime month, today;
  final Set<DateTime> selected;
  final ValueChanged<DateTime> onMonth;
  final ValueChanged<DateTime> onTap;

  static const _week = ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'هـ'];

  @override
  Widget build(BuildContext context) {
    final count = DateUtils.getDaysInMonth(month.year, month.month);
    final lead = (DateTime(month.year, month.month).weekday + 1) % 7; // شەممە = ٠
    final canNext = !DateTime(month.year, month.month + 1).isAfter(today);
    return Column(children: [
      Row(children: [
        IconButton(
            tooltip: 'مانگی پێشوو',
            onPressed: () => onMonth(DateTime(month.year, month.month - 1)),
            icon: const Icon(Icons.chevron_right_rounded)),
        Expanded(
          child: Text('${month.month}/${month.year}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900)),
        ),
        IconButton(
            tooltip: 'مانگی دواتر',
            onPressed: canNext ? () => onMonth(DateTime(month.year, month.month + 1)) : null,
            icon: const Icon(Icons.chevron_left_rounded)),
      ]),
      Row(children: [
        for (final (i, w) in _week.indexed)
          Expanded(
            child: Text(w,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: i == 6 ? AppColors.fg(attRed) : AppColors.muted)),
          ),
      ]),
      const SizedBox(height: 4),
      GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        childAspectRatio: 1.1,
        children: [
          for (var i = 0; i < lead; i++) const SizedBox.shrink(),
          for (var day = 1; day <= count; day++) _cell(DateTime(month.year, month.month, day)),
        ],
      ),
    ]);
  }

  Widget _cell(DateTime d) {
    final on = selected.contains(d);
    final future = d.isAfter(today);
    final friday = d.weekday == DateTime.friday;
    return Material(
      color: on ? AppColors.fill(AppColors.brand) : (friday ? AppColors.wash : Colors.transparent),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: d == today && !on ? BorderSide(color: AppColors.brand, width: 1.4) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('day-${d.year}-${d.month}-${d.day}'),
        onTap: future ? null : () => onTap(d),
        child: Semantics(
          button: !future,
          selected: on,
          child: Center(
            child: Text('${d.day}',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: on
                      ? Colors.white
                      : future
                          ? AppColors.outlineStrong
                          : (friday ? AppColors.fg(attRed) : null),
                )),
          ),
        ),
      ),
    );
  }
}
