// 📦 کەرەستەکانم: هەموو ئەو شتانەی لە مەخزەنەوە وەرمگرتوون
//   گەڕان، فلتەر (لای خۆمە / گەڕێنراوە، ماوە، جۆری کەرەستە)، کۆکردنەوە بە مانگ،
//   و پەنجەرەی وردەکاری بۆ هەر یەکێک (بڕ، کات، کێ دای، چەند ماوەیە لای خۆتە)

import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/server_clock.dart';
import '../../services/staff_tools.dart';
import '../../theme.dart';
import '../attendance_widgets.dart' show attStickyList;
import '../../widgets/app_sheet.dart';

Color get _ink => AppColors.fg(Color(0xFF14231E));
const _gold = Color(0xFFB8901F);
Color get _goldSoft => AppColors.soft(Color(0xFFFFF6DD));
Color get _bg => AppColors.wash;
const _months = [
  'کانوونی دووەم', 'شوبات', 'ئازار', 'نیسان', 'ئایار', 'حوزەیران', //
  'تەممووز', 'ئاب', 'ئەیلوول', 'تشرینی یەکەم', 'تشرینی دووەم', 'کانوونی یەکەم',
];

IconData itemIcon(String n) {
  if (n.contains('گاز')) return Icons.local_gas_station_rounded;
  if (n.contains('گسک')) return Icons.cleaning_services_rounded;
  if (n.contains('جزمە') || n.contains('پێڵاو')) return Icons.hiking_rounded;
  if (n.contains('دەستکێش')) return Icons.back_hand_rounded;
  if (n.contains('هێلەک') || n.contains('جل') || n.contains('چاکەت')) return Icons.checkroom_rounded;
  if (n.contains('بێڵ') || n.contains('خاکەناز')) return Icons.agriculture_rounded;
  if (n.contains('کڵاو')) return Icons.engineering_rounded;
  if (n.contains('ماسک')) return Icons.masks_rounded;
  if (n.contains('مەتەری')) return Icons.water_drop_rounded;
  if (n.contains('حاوێ') || n.contains('سەتڵ')) return Icons.delete_rounded;
  return Icons.inventory_2_rounded;
}

/// دۆخی کەرەستەیەک
enum ItemState { have, returned, swapped }

extension EquipmentState on Equipment {
  ItemState get state => !returned
      ? ItemState.have
      : (note.contains('گۆڕدرایەوە') ? ItemState.swapped : ItemState.returned);

  /// چەند ڕۆژ لای بووە (تا ئەمڕۆ یان تا گەڕانەوە)
  int keptDays(DateTime today) =>
      (returnedOn ?? today).difference(DateUtils.dateOnly(givenOn)).inDays.clamp(0, 100000).toInt();

  /// تێبینی بێ دەقی خۆکاری «گۆڕدرایەوە»
  String get cleanNote => note.split(' • ').map((s) => s.trim()).where((s) => s.isNotEmpty).join(' • ');
}

String _ago(int d) => switch (d) {
      0 => 'ئەمڕۆ',
      1 => 'دوێنێ',
      < 30 => '$d ڕۆژ لەمەوبەر',
      < 365 => '${d ~/ 30} مانگ لەمەوبەر',
      _ => '${d ~/ 365} ساڵ لەمەوبەر',
    };

String _span(int d) => switch (d) {
      0 => 'کەمتر لە ڕۆژێک',
      < 30 => '$d ڕۆژ',
      < 365 => '${d ~/ 30} مانگ و ${d % 30} ڕۆژ',
      _ => '${d ~/ 365} ساڵ',
    };

/// کارتی بچووکی ئەکاونت: کورتە + دەستلێدان بۆ کردنەوەی پەڕەکە
class MyItemsTile extends StatelessWidget {
  const MyItemsTile({super.key, required this.items, this.onRefresh});

  final List<Equipment> items;
  final Future<List<Equipment>> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final have = items.where((e) => !e.returned).toList();
    final pieces = have.fold<int>(0, (a, e) => a + e.qty);
    final kinds = have.map((e) => e.item).toSet().length;
    final last = items.isEmpty ? null : items.map((e) => e.givenOn).reduce((a, b) => a.isAfter(b) ? a : b);
    final today = DateUtils.dateOnly(ServerClock.now());
    final fresh = have.where((e) => today.difference(DateUtils.dateOnly(e.givenOn)).inDays <= 3).length;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: InkWell(
          key: const Key('my-items-tile'),
          borderRadius: BorderRadius.circular(AppRadius.xl),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => MyItemsScreen(items: items, loader: onRefresh)),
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
                  decoration: BoxDecoration(color: _goldSoft, borderRadius: BorderRadius.circular(AppRadius.lg)),
                  child: const Icon(Icons.inventory_2_rounded, color: _gold, size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text('کەرەستەکانم',
                              style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: _ink)),
                          if (fresh > 0) ...[
                            const SizedBox(width: 7),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                              decoration: BoxDecoration(color: AppColors.gold, borderRadius: BorderRadius.circular(AppRadius.xl)),
                              child: Text('$fresh نوێ',
                                  style: const TextStyle(
                                      fontSize: AppText.xs, fontWeight: FontWeight.w800, color: Colors.white)),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        have.isEmpty
                            ? 'ئێستا هیچ کەرەستەیەک لای تۆ نییە'
                            : '$pieces دانە لای خۆتە • $kinds جۆر',
                        style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
                      ),
                      if (last != null)
                        Text('دوایین وەرگرتن: ${AttendanceService.dmy(last)}',
                            style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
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

class MyItemsScreen extends StatefulWidget {
  const MyItemsScreen({super.key, required this.items, this.loader, this.today});

  final List<Equipment> items;
  final Future<List<Equipment>> Function()? loader;
  final DateTime? today;

  @override
  State<MyItemsScreen> createState() => _MyItemsScreenState();
}

class _MyItemsScreenState extends State<MyItemsScreen> {
  late List<Equipment> _all = widget.items;
  late final DateTime _today = DateUtils.dateOnly(widget.today ?? ServerClock.now());
  final _search = TextEditingController();

  /// 'all' | 'have' | 'back'
  String _state = 'all';

  /// 'all' | 'month' | '3m' | 'year'
  String _period = 'all';
  String? _item;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final l = widget.loader;
    if (l == null) return;
    try {
      final r = await l();
      if (mounted) setState(() => _all = r);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('نەتوانرا نوێ بکرێتەوە')));
      }
    }
  }

  bool _inPeriod(Equipment e) {
    final d = DateUtils.dateOnly(e.givenOn);
    return switch (_period) {
      'month' => d.year == _today.year && d.month == _today.month,
      '3m' => !d.isBefore(DateTime(_today.year, _today.month - 2)),
      'year' => d.year == _today.year,
      _ => true,
    };
  }

  List<Equipment> get _filtered {
    final q = _search.text.trim();
    return [
      for (final e in _all)
        if ((_state == 'all' || (_state == 'have') == !e.returned) &&
            _inPeriod(e) &&
            (_item == null || e.item == _item) &&
            (q.isEmpty || e.item.contains(q) || e.note.contains(q) || e.createdBy.contains(q)))
          e,
    ]..sort((a, b) => b.givenOn.compareTo(a.givenOn) != 0 ? b.givenOn.compareTo(a.givenOn) : b.id.compareTo(a.id));
  }

  // ───────────────────────── وردەکاری ─────────────────────────

  void _open(Equipment e) {
    final same = _all.where((x) => x.item == e.item).toList()..sort((a, b) => b.givenOn.compareTo(a.givenOn));
    final total = same.fold<int>(0, (a, x) => a + x.qty);
    final idx = same.indexOf(e);
    final prev = idx >= 0 && idx + 1 < same.length ? same[idx + 1] : null;
    final st = e.state;
    final (stText, stColor) = switch (st) {
      ItemState.have => ('لای خۆتە', AppColors.brand),
      ItemState.returned => ('گەڕێنرایەوە بۆ مەخزەن', AppColors.muted),
      ItemState.swapped => ('گۆڕدرایەوە بە تازە', AppColors.fuel),
    };
    Widget line(IconData i, String k, String v, {Color? c}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(i, size: 19, color: AppColors.muted),
              const SizedBox(width: 10),
              SizedBox(width: 110, child: Text(k, style: TextStyle(color: AppColors.muted, fontSize: AppText.md))),
              Expanded(
                child: Text(v, style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md, color: c ?? _ink)),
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
            key: const Key('item-sheet'),
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 62,
                      height: 62,
                      decoration: BoxDecoration(color: _goldSoft, borderRadius: BorderRadius.circular(AppRadius.xl)),
                      child: Icon(itemIcon(e.item), color: _gold, size: 32),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.item, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.h2, color: _ink)),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: stColor.withValues(alpha: .12),
                              borderRadius: BorderRadius.circular(AppRadius.xl),
                            ),
                            child: Text(stText,
                                style: TextStyle(color: stColor, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      children: [
                        Text('${e.qty}',
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 30, color: AppColors.brand)),
                        Text('بڕ', style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 6),
                line(Icons.event_available_rounded, 'ڕێکەوتی وەرگرتن',
                    '${AttendanceService.dmy(e.givenOn)}  (${_ago(_today.difference(DateUtils.dateOnly(e.givenOn)).inDays)})'),
                if (e.createdBy.isNotEmpty) line(Icons.person_rounded, 'دەری کرد', e.createdBy),
                if (e.returnedOn != null)
                  line(st == ItemState.swapped ? Icons.autorenew_rounded : Icons.assignment_return_rounded,
                      st == ItemState.swapped ? 'گۆڕدرایەوە لە' : 'گەڕێنرایەوە لە', AttendanceService.dmy(e.returnedOn!),
                      c: stColor),
                line(Icons.timelapse_rounded, e.returned ? 'ماوەی لات بوو' : 'ماوەی لای خۆتە', _span(e.keptDays(_today))),
                if (e.cleanNote.isNotEmpty) line(Icons.sticky_note_2_rounded, 'تێبینی', e.cleanNote),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: _bg, borderRadius: BorderRadius.circular(AppRadius.lg)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('مێژووی ${e.item} لای تۆ',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, color: _ink)),
                      const SizedBox(height: 4),
                      Text(
                        [
                          '${same.length} جار وەرتگرتووە • کۆی $total دانە',
                          if (prev != null)
                            'پێش ئەمە: ${AttendanceService.dmy(prev.givenOn)} '
                                '(${_span(DateUtils.dateOnly(e.givenOn).difference(DateUtils.dateOnly(prev.givenOn)).inDays)} پێشتر)',
                        ].join('\n'),
                        style: TextStyle(color: AppColors.muted, fontSize: AppText.sm, height: 1.6),
                      ),
                      if (same.length > 1) ...[
                        const SizedBox(height: 8),
                        for (final x in same.take(6))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                Icon(
                                  x == e ? Icons.radio_button_checked_rounded : Icons.circle,
                                  size: x == e ? 14 : 8,
                                  color: x == e ? _gold : AppColors.line,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(AttendanceService.dmy(x.givenOn),
                                      style: TextStyle(
                                          fontSize: AppText.sm, fontWeight: x == e ? FontWeight.w800 : FontWeight.w600)),
                                ),
                                Text('× ${x.qty}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm)),
                                const SizedBox(width: 10),
                                SizedBox(
                                  width: 80,
                                  child: Text(
                                    switch (x.state) {
                                      ItemState.have => 'لای خۆتە',
                                      ItemState.returned => 'گەڕێنرایەوە',
                                      ItemState.swapped => 'گۆڕدرایەوە',
                                    },
                                    textAlign: TextAlign.end,
                                    style: TextStyle(color: AppColors.muted, fontSize: AppText.sm),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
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

  Widget _hero() {
    final have = _all.where((e) => !e.returned).toList();
    final pieces = have.fold<int>(0, (a, e) => a + e.qty);
    final back = _all.where((e) => e.returned).fold<int>(0, (a, e) => a + e.qty);
    final month = _all
        .where((e) => e.givenOn.year == _today.year && e.givenOn.month == _today.month)
        .fold<int>(0, (a, e) => a + e.qty);
    Widget stat(String v, String k) => Expanded(
          child: Column(
            children: [
              Text(v, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.h2)),
              Text(k, style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: AppText.xs)),
            ],
          ),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        gradient: const LinearGradient(
          colors: [AppColors.brandDeep, Color(0xFF06221A)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('ئێستا لای خۆتە', style: TextStyle(color: Color(0xB3FFFFFF), fontSize: AppText.sm)),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('$pieces',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 40, height: 1.1)),
              const SizedBox(width: 6),
              const Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: Text('دانە', style: TextStyle(color: Color(0xB3FFFFFF))),
              ),
            ],
          ),
          if (have.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final g in _groupHave(have))
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(itemIcon(g.$1), size: 15, color: AppColors.gold),
                        const SizedBox(width: 5),
                        Text('${g.$1} × ${g.$2}',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: AppText.sm)),
                      ],
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Container(height: 1, color: Colors.white.withValues(alpha: .12)),
          const SizedBox(height: 12),
          Row(
            children: [
              stat('${_all.fold<int>(0, (a, e) => a + e.qty)}', 'کۆی وەرگیراو'),
              stat('$month', 'ئەم مانگە'),
              stat('$back', 'گەڕێنراوە'),
            ],
          ),
        ],
      ),
    );
  }

  static List<(String, int)> _groupHave(List<Equipment> have) {
    final m = <String, int>{};
    for (final e in have) {
      m[e.item] = (m[e.item] ?? 0) + e.qty;
    }
    return m.entries.map((e) => (e.key, e.value)).toList()..sort((a, b) => b.$2.compareTo(a.$2));
  }

  Widget _chip(String label, bool on, VoidCallback f, {Key? key, IconData? icon}) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 7),
        child: ChoiceChip(
          key: key,
          avatar: icon == null ? null : Icon(icon, size: 16, color: on ? Colors.white : _gold),
          label: Text(label),
          selected: on,
          onSelected: (_) => f(),
          showCheckmark: false,
          selectedColor: AppColors.brandDeep,
          backgroundColor: AppColors.surface,
          side: BorderSide(color: on ? AppColors.brandDeep : AppColors.line),
          labelStyle: TextStyle(color: on ? Colors.white : _ink, fontWeight: FontWeight.w700, fontSize: AppText.sm),
        ),
      );

  Widget _w(Widget c) => Center(
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: c),
      );

  Widget _filters() {
    final names = <String, int>{};
    for (final e in _all) {
      names[e.item] = (names[e.item] ?? 0) + 1;
    }
    final sorted = names.keys.toList()..sort((a, b) => names[b]!.compareTo(names[a]!));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('items-search'),
          controller: _search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'گەڕان: ناوی کەرەستە، کێ دای، تێبینی…',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _search.text.isEmpty
                ? null
                : IconButton(tooltip: 'داخستن', 
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => setState(() => _search.clear()),
                  ),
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
          child: Row(children: [
            _chip('هەموو', _state == 'all', () => setState(() => _state = 'all'), key: const Key('st-all')),
            _chip('لای خۆمە', _state == 'have', () => setState(() => _state = 'have'), key: const Key('st-have')),
            _chip('گەڕێنراوە / گۆڕدراو', _state == 'back', () => setState(() => _state = 'back'),
                key: const Key('st-back')),
          ]),
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final (k, t) in [('all', 'هەموو کات'), ('month', 'ئەم مانگە'), ('3m', '٣ مانگ'), ('year', 'ئەمساڵ')])
              _chip(t, _period == k, () => setState(() => _period = k),
                  key: Key('pe-$k'), icon: k == 'all' ? null : Icons.calendar_month_rounded),
          ]),
        ),
        if (sorted.length > 1) ...[
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final n in sorted)
                _chip('$n (${names[n]})', _item == n, () => setState(() => _item = _item == n ? null : n),
                    key: Key('it-$n'), icon: itemIcon(n)),
            ]),
          ),
        ],
      ],
    );
  }

  Widget _card(Equipment e) {
    final st = e.state;
    final days = _today.difference(DateUtils.dateOnly(e.givenOn)).inDays;
    final fresh = st == ItemState.have && days <= 3;
    final (badge, bc) = switch (st) {
      ItemState.have => ('لای خۆتە', AppColors.brand),
      ItemState.returned => ('گەڕێنرایەوە', AppColors.muted),
      ItemState.swapped => ('گۆڕدرایەوە', AppColors.fuel),
    };
    final off = st != ItemState.have;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          key: Key('item-${e.id}'),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: () => _open(e),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: fresh ? AppColors.gold.withValues(alpha: .7) : AppColors.line),
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: off ? AppColors.wash : _goldSoft,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                  ),
                  child: Icon(itemIcon(e.item), color: off ? AppColors.muted : _gold, size: 24),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(e.item,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontWeight: FontWeight.w900, fontSize: AppText.lg, color: off ? AppColors.muted : _ink)),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                            decoration: BoxDecoration(
                              color: fresh ? AppColors.gold : bc.withValues(alpha: .12),
                              borderRadius: BorderRadius.circular(AppRadius.xl),
                            ),
                            child: Text(fresh ? 'نوێ' : badge,
                                style: TextStyle(
                                    fontSize: AppText.xs, fontWeight: FontWeight.w800, color: fresh ? Colors.white : bc)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${AttendanceService.dmy(e.givenOn)} • ${_ago(days)}',
                        style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
                      ),
                      if (e.createdBy.isNotEmpty || e.returnedOn != null)
                        Text(
                          [
                            if (e.createdBy.isNotEmpty) 'دەری کرد: ${e.createdBy}',
                            if (e.returnedOn != null)
                              '${st == ItemState.swapped ? 'گۆڕدرا' : 'گەڕایەوە'}: ${AttendanceService.dmy(e.returnedOn!)}',
                          ].join(' • '),
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: AppText.xs, color: AppColors.muted),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(minWidth: 48),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: off ? AppColors.wash : AppColors.mint,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Text('× ${e.qty}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontWeight: FontWeight.w900, fontSize: AppText.lg, color: off ? AppColors.muted : AppColors.brand)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _filtered;
    // کۆکردنەوە بە مانگ
    final groups = <String, List<Equipment>>{};
    for (final e in list) {
      groups.putIfAbsent('${_months[e.givenOn.month - 1]} ${e.givenOn.year}', () => []).add(e);
    }
    final filtered = _state != 'all' || _period != 'all' || _item != null || _search.text.trim().isNotEmpty;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: AppColors.brandDeep,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          title: const Text('کەرەستەکانم', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
        body: WideBody(maxWidth: 760, child: RefreshIndicator(
          onRefresh: _refresh,
          child: attStickyList(
            side: 14,
            topPad: 14,
            bottomPad: 30,
            background: _bg,
            top: [_w(_hero())],
            sticky: [_w(_filters())],
            body: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${list.length} تۆمار • ${list.fold<int>(0, (a, e) => a + e.qty)} دانە',
                              style: TextStyle(color: AppColors.muted, fontSize: AppText.sm),
                            ),
                          ),
                          if (filtered)
                            TextButton.icon(
                              key: const Key('items-clear'),
                              onPressed: () => setState(() {
                                _state = 'all';
                                _period = 'all';
                                _item = null;
                                _search.clear();
                              }),
                              icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
                              label: const Text('لابردنی فلتەر'),
                            ),
                        ],
                      ),
                      if (list.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 40),
                          child: Column(
                            children: [
                              Icon(Icons.inventory_2_outlined, size: 48, color: AppColors.muted.withValues(alpha: .5)),
                              const SizedBox(height: 8),
                              Text(
                                _all.isEmpty ? 'هێشتا هیچ کەرەستەیەکت وەرنەگرتووە' : 'بەم فلتەرە هیچ شتێک نییە',
                                style: TextStyle(color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                      for (final g in groups.entries) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
                          child: Row(
                            children: [
                              Text(g.key,
                                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, color: _ink)),
                              const SizedBox(width: 8),
                              Expanded(child: Container(height: 1, color: AppColors.line)),
                              const SizedBox(width: 8),
                              Text('${g.value.fold<int>(0, (a, e) => a + e.qty)} دانە',
                                  style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
                            ],
                          ),
                        ),
                        for (final e in g.value) _card(e),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        )),
      ),
    );
  }
}
