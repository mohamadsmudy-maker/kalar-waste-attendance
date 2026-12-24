// lib/screens/store/store_history.dart
//
// 🕓 مێژووی مەخزەن: جوڵەکان ڕۆژ بە ڕۆژ، بە گەڕان و فلتەری جۆر.
//   • StoreMoveList     لیستەکە: تابی «مێژوو» و پەڕەی یەک کەرەستە / ئۆتۆمبێل / کرێکار
//   • MoveTile          یەک جوڵە (لە شاشەی پان یەک دێڕ، لە مۆبایل دوو)
//   • StoreHistoryPage  مێژووی یەک شت، بە کۆی هاتوو و دراو
//   • StoreCountsPage   ژماردنەکان، FuelAlertsPage گازی نائاسایی
import 'package:flutter/material.dart';

import '../../services/store_service.dart';
import '../../theme.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';

String _dmy(DateTime t) => '${t.day}/${t.month}/${t.year}';

/// «ئەمڕۆ • 24/12/2026»
String storeDayName(DateTime t) {
  final now = DateTime.now();
  final n = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(t.year, t.month, t.day)).inDays;
  return switch (n) { 0 => 'ئەمڕۆ • ${_dmy(t)}', 1 => 'دوێنێ • ${_dmy(t)}', _ => _dmy(t) };
}

/// جۆری جوڵە بۆ فلتەر
enum _Kind {
  all('هەموو'),
  give('دان'),
  receive('هاتن'),
  back('گەڕانەوە'),
  count('ژماردن');

  const _Kind(this.label);
  final String label;

  bool has(StoreMove m) => switch (this) {
        all => true,
        give => m.kind == 'out' || m.kind == 'lot',
        receive => m.kind == 'in',
        back => m.kind == 'return',
        count => m.kind == 'adjust',
      };
}

class StoreMoveList extends StatefulWidget {
  const StoreMoveList({super.key, required this.moves, this.onReturn, this.actions = const [], this.head, this.emptyText = 'هیچ جوڵەیەک نییە'});

  final List<StoreMove> moves;

  /// گەڕاندنەوە بۆ مەخزەن؛ null ← تەنها بینین
  final ValueChanged<StoreMove>? onReturn;

  /// دوگمەکانی لای گەڕان (ڕاپۆرت، PDF)
  final List<Widget> actions;

  /// لە سەرەوەی لیستەکە (بۆ نموونە کۆی ژمارەکان)
  final Widget? head;
  final String emptyText;

  @override
  State<StoreMoveList> createState() => _StoreMoveListState();
}

class _StoreMoveListState extends State<StoreMoveList> {
  _Kind _kind = _Kind.all;
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final all = widget.moves;
    final q = _q.trim();
    final found = [
      for (final m in all)
        if (q.isEmpty || '${m.item} ${m.worker ?? ''} ${m.vehicle ?? ''} ${m.by} ${m.note}'.contains(q)) m,
    ];
    final shown = [for (final m in found) if (_kind.has(m)) m];
    // یەک کەرەستە: ناوەکەی لە هەر ڕیزێکدا دووبارە نانووسرێتەوە
    final oneItem = {for (final m in all) m.item}.length <= 1;
    final days = <DateTime, List<StoreMove>>{};
    for (final m in shown) {
      (days[DateTime(m.at.year, m.at.month, m.at.day)] ??= []).add(m);
    }
    final search = TextField(
      key: const Key('history-search'),
      onChanged: (v) => setState(() => _q = v),
      decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'گەڕان: کەرەستە، کەس، ئۆتۆمبێل…'),
    );
    return ProPage(maxWidth: 1080, children: [
      if (widget.head != null) ...[widget.head!, const SizedBox(height: 12)],
      if (all.length > 6 || widget.actions.isNotEmpty) ...[
        LayoutBuilder(
          builder: (_, c) => c.maxWidth >= 760
              ? Row(children: [
                  Expanded(child: search),
                  for (final a in widget.actions) ...[const SizedBox(width: 10), a],
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (widget.actions.isNotEmpty) ...[
                    Row(children: [
                      for (final (i, a) in widget.actions.indexed) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: a)],
                    ]),
                    const SizedBox(height: 10),
                  ],
                  search,
                ]),
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final k in _Kind.values)
              if (k == _Kind.all || all.any(k.has))
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    key: Key('history-${k.name}'),
                    showCheckmark: false,
                    label: Text('${k.label}  ${found.where(k.has).length}'),
                    selected: _kind == k,
                    onSelected: (_) => setState(() => _kind = k),
                  ),
                ),
          ]),
        ),
        const SizedBox(height: 8),
      ],
      if (shown.isEmpty)
        attEmptyView(all.isEmpty ? Icons.history_rounded : Icons.search_off_rounded, all.isEmpty ? widget.emptyText : 'هیچ شتێک نەدۆزرایەوە'),
      for (final MapEntry(key: day, value: list) in days.entries) _day(day, list, oneItem),
    ]);
  }

  Widget _day(DateTime day, List<StoreMove> list, bool oneItem) {
    final sums = [
      for (final k in const [_Kind.give, _Kind.receive, _Kind.back, _Kind.count])
        if (list.any(k.has)) '${k.label} ${list.where(k.has).length}',
    ].join(' • ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ProCard(
        padding: EdgeInsets.zero,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            color: AppColors.wash,
            padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
            child: Row(children: [
              Expanded(child: Text(storeDayName(day), style: const TextStyle(fontWeight: FontWeight.w900))),
              Text(sums, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, fontWeight: FontWeight.w700)),
            ]),
          ),
          for (final (i, m) in list.indexed) ...[
            if (i > 0) Divider(height: 1, indent: 16, endIndent: 16, color: AppColors.line),
            MoveTile(
              m: m,
              dated: false,
              showItem: !oneItem,
              onReturn: widget.onReturn == null || !m.returnable ? null : () => widget.onReturn!(m),
            ),
          ],
        ]),
      ),
    );
  }
}

/// یەک جوڵە
class MoveTile extends StatelessWidget {
  const MoveTile({super.key, required this.m, this.onReturn, this.compact = false, this.dated = true, this.showItem = true});

  final StoreMove m;
  final VoidCallback? onReturn;

  /// بۆ لیستی بچووکی «دوایین جوڵەکان»
  final bool compact;

  /// ڕۆژەکەشی بنووسرێت (لەژێر ناونیشانی ڕۆژدا پێویست نییە)
  final bool dated;
  final bool showItem;

  @override
  Widget build(BuildContext context) {
    final (icon, color, sign, verb) = switch (m.kind) {
      'in' => (Icons.move_to_inbox_rounded, AppColors.present, '+', 'هات بۆ مەخزەن'),
      'return' => (Icons.keyboard_return_rounded, AppColors.info, '+', 'گەڕایەوە لە ${m.worker ?? ''}'),
      'adjust' => (Icons.fact_check_rounded, AppColors.muted, m.qty > 0 ? '+' : '−', 'ژماردن'),
      'lot' => (Icons.groups_rounded, AppColors.fuel, '−', 'درا بە ${m.worker ?? ''} بۆ دابەشکردن'),
      _ => (
        m.vehicleId != null ? Icons.local_shipping_rounded : Icons.person_rounded,
        AppColors.fuel,
        '−',
        'درا بە ${m.vehicle ?? m.worker ?? ''}',
      ),
    };
    final plus = sign == '+';
    final when = dated ? '${_dmy(m.at)} • ${attTime(m.at)}' : attTime(m.at);
    final extra = [
      if (m.odometer != null) '${storeQty(m.odometer!)} کم',
      if (m.cost != null) '${storeQty(m.cost!)} دینار',
      if (m.note.isNotEmpty && m.kind != 'lot') m.note,
      if (m.returned) 'گەڕاوەتەوە',
    ];
    const bold = TextStyle(fontSize: AppText.md, height: 1.5, fontWeight: FontWeight.w800);
    final small = TextStyle(fontSize: AppText.sm, color: AppColors.muted, height: 1.5);
    final amount = Text.rich(
      TextSpan(children: [
        TextSpan(
            text: '\u200e$sign${storeQty(m.qty.abs())}',
            style: TextStyle(
                fontSize: AppText.lg, fontWeight: FontWeight.w900, color: plus ? AppColors.onTint(color) : AppColors.ink)),
        TextSpan(text: ' ${m.unit}', style: small),
      ]),
      maxLines: 1,
      textAlign: TextAlign.end,
    );
    final tags = [
      if (m.closed != null) ProTag('${storeReasons[m.closed] ?? m.closed} • گۆڕدرایەوە', color: AppColors.danger),
      if (m.replaced != null) ProTag('لە جیاتی کۆنەکە (${storeReasons[m.replaced] ?? m.replaced})', color: AppColors.info),
      if (m.scanned == false) ProTag('بێ سکان', color: AppColors.hiVisText),
      if (m.confirm == 'pending') ProTag('چاوەڕێی پشتڕاستکردنەوە', color: AppColors.muted),
      if (m.confirm == 'yes') ProTag('وەرگر پشتڕاستی کردەوە', color: AppColors.present, icon: Icons.check_rounded),
      if (m.confirm == 'no')
        ProTag('وەرگر دەڵێت وەرینەگرتووە${(m.confirmNote ?? '').isEmpty ? '' : ': ${m.confirmNote}'}',
            color: AppColors.danger, icon: Icons.close_rounded),
    ];
    final back = onReturn == null
        ? null
        : OutlinedButton.icon(
            key: Key('move-return-${m.id}'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 38),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              textStyle: TextStyle(
                  fontFamily: AppTheme.body, fontFamilyFallback: AppTheme.fallback, fontSize: AppText.sm, fontWeight: FontWeight.w800),
            ),
            onPressed: onReturn,
            icon: const Icon(Icons.keyboard_return_rounded, size: 17),
            label: const Text('گەڕاندنەوە'),
          );

    return LayoutBuilder(builder: (_, c) {
      final wide = !compact && c.maxWidth >= 720;
      if (wide) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(children: [
            ProIcon(icon, color: color, size: 38),
            const SizedBox(width: 14),
            if (showItem) ...[
              Expanded(flex: 3, child: Text(m.item, maxLines: 2, overflow: TextOverflow.ellipsis, style: bold)),
              const SizedBox(width: 12),
            ],
            Expanded(
              flex: 6,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(verb, maxLines: 2, overflow: TextOverflow.ellipsis, style: showItem ? bold.copyWith(fontWeight: FontWeight.w600) : bold),
                if (extra.isNotEmpty) Text(extra.join(' • '), style: small),
                if (tags.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Wrap(spacing: 6, runSpacing: 4, children: tags)),
              ]),
            ),
            const SizedBox(width: 12),
            SizedBox(width: dated ? 170 : 86, child: Text(when, style: small)),
            Expanded(flex: 3, child: Text(m.by, maxLines: 1, overflow: TextOverflow.ellipsis, style: small)),
            const SizedBox(width: 12),
            // ژمارەکان لەژێر یەک: هەمان پانی لە هەموو ڕیزێکدا
            SizedBox(width: 110, child: amount),
            const SizedBox(width: 14),
            SizedBox(width: 132, child: back),
          ]),
        );
      }
      return Padding(
        padding: compact ? const EdgeInsets.symmetric(vertical: 8) : const EdgeInsets.fromLTRB(14, 11, 14, 11),
        child: Row(children: [
          ProIcon(icon, color: color, size: compact ? 34 : 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (showItem) Text(m.item, maxLines: 1, overflow: TextOverflow.ellipsis, style: bold),
              Text(verb,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: showItem ? bold.copyWith(fontWeight: FontWeight.w600, fontSize: AppText.sm) : bold),
              Text([when, ...extra, if (m.by.isNotEmpty) m.by].join(' • '), style: small),
              if (tags.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Wrap(spacing: 6, runSpacing: 4, children: tags)),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
            amount,
            if (back != null) ...[const SizedBox(height: 5), back],
          ]),
        ]),
      );
    });
  }
}

/// مێژووی یەک کەرەستە، ئۆتۆمبێل یان کرێکار
class StoreHistoryPage extends StatefulWidget {
  const StoreHistoryPage({super.key, required this.title, required this.loader});

  final String title;
  final Future<List<StoreMove>> Function() loader;

  @override
  State<StoreHistoryPage> createState() => _StoreHistoryPageState();
}

class _StoreHistoryPageState extends State<StoreHistoryPage> {
  late Future<List<StoreMove>> _data = widget.loader();

  void _reload() => setState(() => _data = widget.loader());

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppColors.paper,
          appBar: AppBar(
            title: Column(children: [
              Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              const Text('مێژووی جوڵەکان', style: TextStyle(color: Color(0xA6FFFFFF), fontSize: AppText.sm)),
            ]),
          ),
          body: FutureBuilder<List<StoreMove>>(
            future: _data,
            builder: (_, s) {
              if (s.hasError) return attErrorView(friendlyError(s.error!, 'بار نەکرا'), _reload);
              final l = s.data;
              if (l == null) return const Center(child: CircularProgressIndicator());
              return StoreMoveList(moves: l, head: _totals(l));
            },
          ),
        ),
      );

  /// کۆی هاتوو، دراو و گەڕاوە؛ تەنها کاتێک هەموو جوڵەکان یەک یەکەیان هەیە
  Widget? _totals(List<StoreMove> l) {
    if (l.isEmpty || {for (final m in l) m.unit}.length > 1) return null;
    num sum(_Kind k) => l.where(k.has).fold<num>(0, (a, m) => a + m.qty.abs());
    final unit = l.first.unit;
    final stats = [
      for (final (k, icon, label, color) in [
        (_Kind.receive, Icons.move_to_inbox_rounded, 'هاتووە', AppColors.present),
        (_Kind.give, Icons.outbox_rounded, 'دراوە', AppColors.fuel),
        (_Kind.back, Icons.keyboard_return_rounded, 'گەڕاوەتەوە', AppColors.info),
      ])
        if (l.any(k.has)) ProStat(icon: icon, label: label, value: storeQty(sum(k)), unit: unit, color: color),
    ];
    return stats.isEmpty ? null : ProGrid(minWidth: 150, maxCols: 3, minCols: stats.length.clamp(1, 2), children: stats);
  }
}

/// گازی نائاسایی: دوو جار لە ڕۆژێکدا، دووبارە دوای کیلۆمەترێکی کەم، یان مەسرەفی زۆر
class FuelAlertsPage extends StatelessWidget {
  const FuelAlertsPage({super.key, required this.alerts});

  final List<FuelAlert> alerts;

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppColors.paper,
          appBar: AppBar(title: const Text('گازی نائاسایی')),
          body: ProPage(maxWidth: ProWidth.form, children: [
            const ProCard(
              child: ProHint('ئەپەکە خۆی ئەمانە دەدۆزێتەوە: گاز دوو جار لە یەک ڕۆژدا، گازی نوێ دوای کەمتر لە 20 کم، یان مەسرەفێک کە '
                  'لە 40٪ زیاترە لە ئاسایی هەمان ئۆتۆمبێل. مەرج نییە دزی بێت، بەڵام شایەنی پرسیارن. تەنها سەرپەرشتیار ئەم لیستە دەبینێت.'),
            ),
            const SizedBox(height: 12),
            if (alerts.isEmpty)
              attEmptyView(Icons.verified_rounded, 'هیچ گازێکی نائاسایی نییە')
            else
              ProPanel(title: 'لە 30 ڕۆژی ڕابردوودا', icon: Icons.warning_amber_rounded, color: AppColors.danger, count: alerts.length, children: [
                for (final a in alerts)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      ProVehicleBadge(a.vehicle),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          if (!ProVehicleBadge.isNumber(a.vehicle)) Text(a.vehicle, style: const TextStyle(fontWeight: FontWeight.w900)),
                          Text(a.title, style: TextStyle(color: AppColors.fg(AppColors.danger), fontWeight: FontWeight.w800)),
                          Text([_dmy(a.at), attTime(a.at), if (a.by.isNotEmpty) 'دەری کرد: ${a.by}'].join(' • '),
                              style: TextStyle(color: AppColors.muted, fontSize: AppText.sm, height: 1.6)),
                          Text(a.detail, style: TextStyle(color: AppColors.muted, fontSize: AppText.sm, height: 1.6)),
                        ]),
                      ),
                      const SizedBox(width: 10),
                      Text('${storeQty(a.liters)} لیتر', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                    ]),
                  ),
              ]),
          ]),
        ),
      );
}

/// مێژووی ژماردنەکان: ژمارەی سیستەم، ژمارەی ڕاستەقینە و جیاوازی
class StoreCountsPage extends StatefulWidget {
  const StoreCountsPage({super.key, required this.title, this.item, this.loader});

  final String title;
  final int? item;
  final Future<List<StoreCount>> Function()? loader;

  @override
  State<StoreCountsPage> createState() => _StoreCountsPageState();
}

class _StoreCountsPageState extends State<StoreCountsPage> {
  late Future<List<StoreCount>> _data = _load();

  Future<List<StoreCount>> _load() => (widget.loader ?? () => StoreService.counts(item: widget.item))();

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppColors.paper,
          appBar: AppBar(title: Text(widget.title)),
          body: FutureBuilder<List<StoreCount>>(
            future: _data,
            builder: (_, s) {
              if (s.hasError) return attErrorView(friendlyError(s.error!, 'بار نەکرا'), () => setState(() => _data = _load()));
              final l = s.data;
              if (l == null) return const Center(child: CircularProgressIndicator());
              if (l.isEmpty) {
                return attEmptyView(Icons.fact_check_rounded,
                    'هێشتا هیچ جیاوازییەک لە ژماردندا نەبووە. لەسەر کەرەستەیەک «ژماردن» دابگرە و ژمارەی ڕاستەقینە بنووسە.');
              }
              final lost = l.where((c) => c.diff < 0 && c.value != null).fold<num>(0, (a, c) => a + c.value!.abs());
              final less = l.where((c) => c.diff < 0).length, more = l.where((c) => c.diff > 0).length;
              return ProPage(maxWidth: ProWidth.form, children: [
                ProGrid(minWidth: 150, maxCols: 3, minCols: 2, children: [
                  ProStat(icon: Icons.trending_down_rounded, label: 'جار کەم بوو', value: '$less', color: AppColors.danger, quiet: less == 0),
                  ProStat(icon: Icons.trending_up_rounded, label: 'جار زیاد بوو', value: '$more', color: AppColors.present, quiet: more == 0),
                  if (lost > 0)
                    ProStat(icon: Icons.payments_rounded, label: 'بەهای کەمبوو', value: '≈ ${storeQty(lost)}', unit: 'دینار', color: AppColors.danger),
                ]),
                const SizedBox(height: 12),
                ProPanel(children: [for (final c in l) _row(c)]),
              ]);
            },
          ),
        ),
      );

  Widget _row(StoreCount c) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.item, style: const TextStyle(fontWeight: FontWeight.w900)),
              Text('لە سیستەم ${storeQty(c.expected)} • ژمێردرا ${storeQty(c.counted)} ${c.unit}',
                  style: TextStyle(color: AppColors.muted, fontSize: AppText.sm, height: 1.6)),
              Text([_dmy(c.at), if (c.by.isNotEmpty) c.by].join(' • '), style: TextStyle(color: AppColors.muted, fontSize: AppText.sm, height: 1.6)),
            ]),
          ),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('\u200e${c.diff > 0 ? '+' : '-'}${storeQty(c.diff.abs())} ${c.unit}',
                style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: AppText.lg,
                    color: AppColors.fg(c.diff < 0 ? AppColors.danger : AppColors.present))),
            if (c.value != null && c.value != 0)
              Text('${storeQty(c.value!.abs())} دینار', style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
          ]),
        ]),
      );
}
