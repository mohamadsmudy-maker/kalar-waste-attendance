// ➖➕ لێبڕین و ئیزافییەکانم: کارتێکی کورت لە ئەکاونت + پەڕەیەکی تەواو
//   مانگ بە مانگ، فلتەر (لێبڕین / ئیزافی، هۆکار، گەڕان)، هۆکارە باوەکان،
//   و پەنجەرەی وردەکاری بە وێنە و شوێنی بەڵگە

import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/server_clock.dart';
import '../../theme.dart';
import '../../widgets/fine_evidence.dart';
import '../attendance_widgets.dart';
import '../../widgets/app_sheet.dart';

Color get _ink => AppColors.fg(Color(0xFF14231E));
Color get _bg => AppColors.wash;
const _months = [
  'کانوونی دووەم', 'شوبات', 'ئازار', 'نیسان', 'ئایار', 'حوزەیران', //
  'تەممووز', 'ئاب', 'ئەیلوول', 'تشرینی یەکەم', 'تشرینی دووەم', 'کانوونی یەکەم',
];
const _weekDays = ['دووشەممە', 'سێشەممە', 'چوارشەممە', 'پێنجشەممە', 'هەینی', 'شەممە', 'یەکشەممە'];

typedef AdjLoader = Future<List<AttAdjustment>> Function(DateTime month);

String _title(AttAdjustment a) => a.reason.isNotEmpty ? a.reason : (a.isOvertime ? 'ئیزافی' : 'لێبڕین');

/// تەنها ئەوانەی پەسەند کراون دەچنە ناو ژماردن
Iterable<AttAdjustment> _counted(Iterable<AttAdjustment> l) => l.where((a) => !a.isPending && !a.isRejected);

/// کارتی کورت لە ئەکاونت
class MyFinesTile extends StatelessWidget {
  const MyFinesTile({super.key, required this.month, required this.items, required this.money, this.loader});

  final DateTime month;
  final List<AttAdjustment> items;
  final bool money;
  final AdjLoader? loader;

  @override
  Widget build(BuildContext context) {
    final m = AttendanceService.money;
    final ded = _counted(items).where((a) => !a.isOvertime).toList();
    final ot = _counted(items).where((a) => a.isOvertime).toList();
    final dedSum = ded.fold<num>(0, (s, a) => s + a.amount);
    final otSum = ot.fold<num>(0, (s, a) => s + a.amount);
    final pending = items.where((a) => a.isPending).length;
    Widget pill(String t, Color c) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(AppRadius.xl)),
      child: Text(
        t,
        style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: AppText.sm),
      ),
    );
    return Container(
      margin: const EdgeInsets.only(top: 12),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: InkWell(
          key: const Key('my-fines-tile'),
          borderRadius: BorderRadius.circular(AppRadius.xl),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => MyFinesScreen(month: month, items: items, money: money, loader: loader),
            ),
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: attOrange.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                  child: const Icon(Icons.swap_vert_rounded, color: attOrange, size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'لێبڕین و ئیزافییەکان',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: _ink),
                      ),
                      const SizedBox(height: 4),
                      if (items.isEmpty)
                        Text(
                          '${_months[month.month - 1]}: هیچ لێبڕین و ئیزافییەک نییە',
                          style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
                        )
                      else
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (ded.isNotEmpty)
                              pill(money ? '${ded.length} لێبڕین • −${m(dedSum)}' : '${ded.length} لێبڕین', attRed),
                            if (ot.isNotEmpty)
                              pill(money ? '${ot.length} ئیزافی • +${m(otSum)}' : '${ot.length} ئیزافی', attGreen),
                            if (pending > 0) pill('$pending چاوەڕوان', attOrange),
                          ],
                        ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: AppColors.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class MyFinesScreen extends StatefulWidget {
  const MyFinesScreen({
    super.key,
    required this.month,
    required this.items,
    this.money = true,
    this.loader,
    this.today,
  });

  final DateTime month;
  final List<AttAdjustment> items;
  final bool money;
  final AdjLoader? loader;
  final DateTime? today;

  @override
  State<MyFinesScreen> createState() => _MyFinesScreenState();
}

class _MyFinesScreenState extends State<MyFinesScreen> {
  late DateTime _month = DateTime(widget.month.year, widget.month.month);
  late final DateTime _today = DateUtils.dateOnly(widget.today ?? ServerClock.now());
  late final Map<String, List<AttAdjustment>> _cache = {_mk(_month): widget.items};
  final _search = TextEditingController();
  bool _loading = false;
  bool _error = false;

  /// 'all' | 'ded' | 'ot'
  String _kind = 'all';
  String? _reason;

  String _mk(DateTime m) => '${m.year}-${m.month}';
  List<AttAdjustment>? get _all => _cache[_mk(_month)];
  bool get _isCurrent => _month.year == _today.year && _month.month == _today.month;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _go(int d) async {
    setState(() {
      _month = DateTime(_month.year, _month.month + d);
      _reason = null;
      _error = false;
    });
    if (_all != null) return;
    final l = widget.loader ?? AttendanceService.adjustments;
    setState(() => _loading = true);
    try {
      final r = await l(_month);
      if (mounted) setState(() => _cache[_mk(_month)] = r);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async {
    _cache.remove(_mk(_month));
    await _go(0);
  }

  List<AttAdjustment> get _filtered {
    final q = _search.text.trim();
    return [
      for (final a in _all ?? const <AttAdjustment>[])
        if ((_kind == 'all' || (_kind == 'ot') == a.isOvertime) &&
            (_reason == null || _title(a) == _reason) &&
            (q.isEmpty || a.why.contains(q) || a.createdBy.contains(q) || _title(a).contains(q)))
          a,
    ]..sort((a, b) => b.date.compareTo(a.date) != 0 ? b.date.compareTo(a.date) : b.id.compareTo(a.id));
  }

  // ───────────────────────── وردەکاری ─────────────────────────

  void _open(AttAdjustment a) {
    final m = AttendanceService.money;
    final c = a.isOvertime ? attGreen : attRed;
    final same = (_all ?? const <AttAdjustment>[]).where(
      (x) => _title(x) == _title(a) && !x.isOvertime == !a.isOvertime,
    );
    Widget line(IconData i, String k, String v, {Color? col}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(i, size: 19, color: AppColors.muted),
          const SizedBox(width: 10),
          SizedBox(
            width: 96,
            child: Text(k, style: TextStyle(color: AppColors.muted, fontSize: AppText.md)),
          ),
          Expanded(
            child: Text(
              v,
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md, color: col ?? _ink),
            ),
          ),
        ],
      ),
    );
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: SingleChildScrollView(
            key: const Key('fine-sheet'),
            padding: EdgeInsets.fromLTRB(20, AppSheetScope.isDialog(ctx) ? 20 : 4, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        color: c,
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                      ),
                      child: Icon(a.isOvertime ? Icons.add_rounded : Icons.remove_rounded, color: Colors.white, size: 32),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            a.isOvertime ? 'ئیزافی' : 'لێبڕین',
                            style: TextStyle(color: AppColors.muted, fontSize: AppText.sm),
                          ),
                          Text(
                            _title(a),
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl, color: _ink),
                          ),
                        ],
                      ),
                    ),
                    if (widget.money)
                      Text(
                        '${a.isOvertime ? '+' : '−'}${m(a.amount)}',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.h2, color: c),
                      ),
                  ],
                ),
                if (a.isPending || a.isRejected) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (a.isPending ? attOrange : AppColors.muted).withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Text(
                      a.isPending
                          ? 'چاوەڕوانی پەسەندکردنی ئەدمینە؛ هێشتا ناچێتە سەر مووچەکەت'
                          : 'ئەدمین ڕەتی کردەوە؛ ناژمێردرێت',
                      style: TextStyle(fontWeight: FontWeight.w800, color: a.isPending ? attOrange : AppColors.muted),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                const Divider(height: 1),
                const SizedBox(height: 6),
                line(Icons.event_rounded, 'ڕۆژ', '${_weekDays[a.date.weekday - 1]} ${AttendanceService.dmy(a.date)}'),
                if (a.createdBy.isNotEmpty) line(Icons.person_rounded, 'تۆمارکەر', a.createdBy),
                if (a.days != null && a.days! > 0) line(Icons.today_rounded, 'ڕۆژ (ئیزافی)', '${a.days}'),
                if (a.note.isNotEmpty) line(Icons.sticky_note_2_rounded, 'تێبینی', a.note),
                if (a.hasEvidence) ...[
                  const SizedBox(height: 6),
                  const Text('بەڵگە', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
                  FineEvidence(photo: a.photo, lat: a.lat, lng: a.lng),
                  if (a.lat != null)
                    Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        'دەست لە نەخشەکە بدە بۆ کردنەوەی شوێنەکە لە Google Maps',
                        style: TextStyle(color: AppColors.muted, fontSize: AppText.xs),
                      ),
                    ),
                ],
                if (same.length > 1) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: _bg, borderRadius: BorderRadius.circular(AppRadius.lg)),
                    child: Text(
                      'لەم مانگەدا ${same.length} جار «${_title(a)}»'
                      '${widget.money ? ' • کۆی ${m(same.fold<num>(0, (s, x) => s + x.amount))} دینار' : ''}',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.brandDeep,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                  ),
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('داخستن', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ───────────────────────── پێکهاتەکان ─────────────────────────

  Widget _monthBar() => Row(
    children: [
      IconButton.filledTonal(
        tooltip: 'مانگی پێشوو',
        onPressed: _loading ? null : () => _go(-1),
        icon: const Icon(Icons.chevron_left_rounded),
      ),
      Expanded(
        child: Column(
          children: [
            Text(
              '${_months[_month.month - 1]} ${_month.year}',
              style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900, color: _ink),
            ),
            if (_isCurrent) Text('ئەم مانگە', style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
          ],
        ),
      ),
      IconButton.filledTonal(
        key: const Key('fines-next'),
        tooltip: 'مانگی دواتر',
        onPressed: _isCurrent || _loading ? null : () => _go(1),
        icon: const Icon(Icons.chevron_right_rounded),
      ),
    ],
  );

  Widget _hero(List<AttAdjustment> all) {
    final m = AttendanceService.money;
    final ok = _counted(all);
    final ded = ok.where((a) => !a.isOvertime).toList();
    final ot = ok.where((a) => a.isOvertime).toList();
    final dedSum = ded.fold<num>(0, (s, a) => s + a.amount);
    final otSum = ot.fold<num>(0, (s, a) => s + a.amount);
    final pending = all.where((a) => a.isPending).length;
    // هۆکارە باوەکانی لێبڕین
    final reasons = <String, int>{};
    for (final a in ded) {
      reasons[_title(a)] = (reasons[_title(a)] ?? 0) + 1;
    }
    final top = reasons.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    Widget box(String k, String v, String sub, Color c) => Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: Colors.white.withValues(alpha: .1)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(k, style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: AppText.sm)),
            Text(
              v,
              style: TextStyle(color: c, fontWeight: FontWeight.w900, fontSize: AppText.xl),
            ),
            Text(sub, style: const TextStyle(color: Color(0x99FFFFFF), fontSize: AppText.xs)),
          ],
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        gradient: const LinearGradient(
          colors: [AppColors.brandDeep, Color(0xFF06221A)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.money) ...[
            const Text('کاریگەری لەسەر مووچەکەت', style: TextStyle(color: Color(0xB3FFFFFF), fontSize: AppText.sm)),
            Text(
              '${otSum - dedSum >= 0 ? '+' : '−'}${m((otSum - dedSum).abs())} دینار',
              style: TextStyle(
                color: otSum - dedSum >= 0 ? const Color(0xFF9BE3B9) : const Color(0xFFFFB4A8),
                fontWeight: FontWeight.w900,
                fontSize: 30,
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              box(
                'لێبڕین',
                widget.money ? '−${m(dedSum)}' : '${ded.length}',
                '${ded.length} جار',
                const Color(0xFFFFB4A8),
              ),
              const SizedBox(width: 8),
              box(
                'ئیزافی',
                widget.money ? '+${m(otSum)}' : '${ot.length}',
                '${ot.length} جار',
                const Color(0xFF9BE3B9),
              ),
              if (pending > 0) ...[
                const SizedBox(width: 8),
                box('چاوەڕوان', '$pending', 'هێشتا نەژمێردراوە', AppColors.gold),
              ],
            ],
          ),
          if (top.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('هۆکارە باوەکان', style: TextStyle(color: Color(0xB3FFFFFF), fontSize: AppText.sm)),
            const SizedBox(height: 6),
            for (final e in top.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Text(
                        e.key,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: AppText.sm),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: e.value / top.first.value,
                          minHeight: 7,
                          color: const Color(0xFFFFB4A8),
                          backgroundColor: Colors.white.withValues(alpha: .1),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 40,
                      child: Text(
                        '${e.value}×',
                        textAlign: TextAlign.end,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.sm),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _chip(String label, bool on, VoidCallback f, {Key? key, Color? color}) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 7),
    child: ChoiceChip(
      key: key,
      label: Text(label),
      selected: on,
      onSelected: (_) => f(),
      showCheckmark: false,
      selectedColor: color ?? AppColors.brandDeep,
      backgroundColor: AppColors.surface,
      side: BorderSide(color: on ? (color ?? AppColors.brandDeep) : AppColors.line),
      labelStyle: TextStyle(color: on ? Colors.white : _ink, fontWeight: FontWeight.w700, fontSize: AppText.sm),
    ),
  );

  Widget _w(Widget c) => Center(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: c),
      );

  Widget _filters(List<AttAdjustment> all) {
    final reasons = <String, int>{};
    for (final a in all) {
      if (_kind == 'all' || (_kind == 'ot') == a.isOvertime) reasons[_title(a)] = (reasons[_title(a)] ?? 0) + 1;
    }
    final names = reasons.keys.toList()..sort((a, b) => reasons[b]!.compareTo(reasons[a]!));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('fines-search'),
          controller: _search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'گەڕان: هۆکار، تێبینی، تۆمارکەر…',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(tooltip: 'داخستن', icon: const Icon(Icons.close_rounded), onPressed: () => setState(_search.clear)),
            filled: true,
            fillColor: AppColors.surface,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              borderSide: BorderSide(color: AppColors.line),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _chip(
                'هەموو',
                _kind == 'all',
                () => setState(() {
                  _kind = 'all';
                  _reason = null;
                }),
                key: const Key('k-all'),
              ),
              _chip(
                'لێبڕین',
                _kind == 'ded',
                () => setState(() {
                  _kind = 'ded';
                  _reason = null;
                }),
                key: const Key('k-ded'),
                color: attRed,
              ),
              _chip(
                'ئیزافی',
                _kind == 'ot',
                () => setState(() {
                  _kind = 'ot';
                  _reason = null;
                }),
                key: const Key('k-ot'),
                color: attGreen,
              ),
            ],
          ),
        ),
        if (names.length > 1) ...[
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final n in names)
                  _chip(
                    '$n (${reasons[n]})',
                    _reason == n,
                    () => setState(() => _reason = _reason == n ? null : n),
                    key: Key('r-$n'),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _card(AttAdjustment a) {
    final m = AttendanceService.money;
    final c = a.isOvertime ? attGreen : attRed;
    final off = a.isRejected;
    Widget tag(IconData i, String t, Color col) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: col.withValues(alpha: .1), borderRadius: BorderRadius.circular(AppRadius.xl)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(i, size: 13, color: col),
          const SizedBox(width: 3),
          Text(
            t,
            style: TextStyle(color: col, fontSize: AppText.xs, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          key: Key('fine-${a.id}'),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: () => _open(a),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: a.isPending ? attOrange.withValues(alpha: .6) : AppColors.line),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: (off ? AppColors.muted : c).withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                  child: Icon(
                    a.isOvertime ? Icons.add_rounded : Icons.remove_rounded,
                    color: off ? AppColors.muted : c,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _title(a),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: AppText.lg,
                          color: off ? AppColors.muted : _ink,
                          decoration: off ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      Text(
                        '${_weekDays[a.date.weekday - 1]} ${AttendanceService.dmy(a.date)}'
                        '${a.createdBy.isEmpty ? '' : ' • ${a.createdBy}'}',
                        style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
                      ),
                      if (a.note.isNotEmpty)
                        Text(
                          a.note,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
                        ),
                      if (a.hasEvidence || a.isPending || a.isRejected) ...[
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 5,
                          runSpacing: 4,
                          children: [
                            if (a.photo != null) tag(Icons.photo_camera_rounded, 'وێنە', attBlue),
                            if (a.lat != null) tag(Icons.place_rounded, 'شوێن', attBlue),
                            if (a.isPending) tag(Icons.hourglass_top_rounded, 'چاوەڕوان', attOrange),
                            if (a.isRejected) tag(Icons.block_rounded, 'ڕەتکرایەوە', AppColors.muted),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (widget.money)
                  Text(
                    '${a.isOvertime ? '+' : '−'}${m(a.amount)}',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: off ? AppColors.muted : c),
                  )
                else
                  Icon(Icons.chevron_right_rounded, color: AppColors.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final list = _filtered;
    final filtered = _kind != 'all' || _reason != null || _search.text.trim().isNotEmpty;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: AppColors.brandDeep,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          title: const Text('لێبڕین و ئیزافییەکان', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
        body: WideBody(maxWidth: 760, child: RefreshIndicator(
          onRefresh: _refresh,
          child: attStickyList(
            side: 14,
            bottomPad: 30,
            background: _bg,
            top: [
              _w(_monthBar()),
              const SizedBox(height: 12),
              if (_error)
                attErrorView('نەتوانرا بار بکرێت', _refresh)
              else if (all == null || _loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 60),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (all.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 50),
                          child: Column(
                            children: [
                              Icon(Icons.verified_rounded, size: 52, color: attGreen.withValues(alpha: .5)),
                              const SizedBox(height: 8),
                              Text(
                                'لەم مانگەدا هیچ لێبڕین و ئیزافییەک نییە',
                                style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        )
              else
                _w(_hero(all)),
            ],
            sticky: [
              if (!_error && all != null && !_loading && all.isNotEmpty) _w(_filters(all)),
            ],
            body: [
              if (!_error && all != null && !_loading && all.isNotEmpty)
                _w(Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${list.length} تۆمار',
                                style: TextStyle(color: AppColors.muted, fontSize: AppText.sm),
                              ),
                            ),
                            if (filtered)
                              TextButton.icon(
                                key: const Key('fines-clear'),
                                onPressed: () => setState(() {
                                  _kind = 'all';
                                  _reason = null;
                                  _search.clear();
                                }),
                                icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
                                label: const Text('لابردنی فلتەر'),
                              ),
                          ],
                        ),
                    const SizedBox(height: 4),
                        if (list.isEmpty)
                          Padding(
                            padding: EdgeInsets.symmetric(vertical: 30),
                            child: Text(
                              'بەم فلتەرە هیچ شتێک نییە',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.muted),
                            ),
                          ),
                    for (final a in list) _card(a),
                  ],
                )),
            ],
          ),
        )),
      ),
    );
  }
}
