// lib/screens/store/store_lots_screen.dart
//
// 📦 دانی کەرەستە بە کۆمەڵ لە ڕێگەی چاودێرەوە
//   • مەخزەندار (keeper): «دانی نوێ بە چاودێر» ← کەرەستە + ژمارە + چاودێر؛ لیستی هەموو بەشەکان؛ داخستن
//   • چاودێر: «کەرەستەی لای من» ← سکانی QR ـی کرێکار یەکە یەکە (سکانەر خۆکار دووبارە دەکرێتەوە)
import '../../widgets/att_alert.dart';
import 'package:flutter/material.dart';

import '../../services/offline_cache.dart' show isNetworkError;
import '../../services/store_lot_service.dart';
import '../../services/store_service.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import '../qr_scan_screen.dart';
import 'store_screen.dart' show storeItemIcon;
import 'store_widgets.dart';

Color get _deep => AppColors.brandDeep;
Color get _gold => AppColors.gold;
Color get _muted => AppColors.muted;
Color get _line => AppColors.line;

bool lotQrOk(String v) => RegExp(r'^\s*KW[:\-]0*\d{1,12}\s*$', caseSensitive: false).hasMatch(v);

String _ago(DateTime? t) {
  if (t == null) return '';
  final now = DateTime.now();
  final d = DateTime(now.year, now.month, now.day).difference(DateTime(t.year, t.month, t.day)).inDays;
  final hm = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  return switch (d) { 0 => 'ئەمڕۆ $hm', 1 => 'دوێنێ $hm', _ => '${t.year}/${t.month}/${t.day}' };
}

class StoreLotsScreen extends StatefulWidget {
  const StoreLotsScreen({super.key, this.keeper = false, this.items = const []});

  /// true ← مەخزەندار/ئەدمین؛ false ← چاودێر (تەنها هی خۆی)
  final bool keeper;

  /// کەرەستەکانی مەخزەن (بۆ «دانی نوێ»)
  final List<StoreItem> items;

  @override
  State<StoreLotsScreen> createState() => _StoreLotsScreenState();
}

class _StoreLotsScreenState extends State<StoreLotsScreen> {
  List<StoreLot>? _lots;
  bool _error = false;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final l = await LotApi.list();
      if (mounted) setState(() => _lots = l);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _newLot() async {
    var items = widget.items;
    if (items.isEmpty) {
      // لە لاپەڕەی سەرەکیی ئەدمینەوە کراوەتەوە: لیستی کەرەستەکان خۆی دەهێنێت
      try {
        items = await StoreService.stock();
      } catch (e) {
        if (mounted) attSnack(context, friendlyError(e), ok: false);
        return;
      }
      if (!mounted) return;
    }
    final ok = await showAttSheet<bool>(context, (_) => NewLotSheet(items: items));
    if (ok == true) {
      _changed = true;
      await _load();
    }
  }

  // ── چاودێر: سکانی یەک لە دوای یەک ──
  Future<void> _scanLoop(StoreLot lot) async {
    var remaining = lot.remaining;
    var count = 0;
    final offline = <int>{};
    while (mounted && remaining > 0) {
      final code = await Navigator.of(context).push<String>(MaterialPageRoute(
        builder: (_) => QrScanScreen(
          accept: lotQrOk,
          title: '${lot.item}: QR ـی کرێکار',
          hint: count == 0
              ? 'QR ـی باجی کرێکار بخەرە ناو چوارچێوەکە. ماوە لای تۆ: $remaining'
              : '$count دانە درا • ماوە لای تۆ: $remaining. کرێکاری داهاتوو سکان بکە، یان بگەڕێوە.',
          wrongHint: 'ئەمە QR ـی باجی کرێکار نییە.',
        ),
      ));
      if (code == null || !mounted) break;
      LotCheck c;
      try {
        c = await LotApi.check(lot.id, code);
      } catch (e) {
        if (!mounted) return;
        final id = int.tryParse(code.replaceAll(RegExp(r'\D'), ''));
        if (!isNetworkError(e) || id == null) {
          attSnack(context, friendlyError(e), ok: false);
          continue;
        }
        // بێ ئینتەرنێت: هەڵدەگیرێت و دواتر دەنێردرێت
        if (offline.contains(id)) {
          attSnack(context, 'کرێکاری ژمارە $id پێشتر سکان کرا', ok: false);
          continue;
        }
        final ok = await attConfirm(context,
            title: 'بێ ئینتەرنێت',
            message: 'کرێکاری ژمارە $id. ${lot.item} هەڵدەگیرێت و کاتێک ئینتەرنێت گەڕایەوە خۆکار دەنێردرێت.\n\n'
                'ئەگەر ئەو کرێکارە پێشتر ${lot.item}ی هەبێت، ناردنەکە ڕەت دەکرێتەوە و لە لیستی «نەنێردراو» دەردەکەوێت.',
            action: 'هەڵگرتن',
            danger: false);
        if (!ok || !mounted) continue;
        await LotApi.queueGive(lot.id, id, 'دانی ${lot.item} بە کرێکاری ژمارە $id');
        if (!mounted) return;
        offline.add(id);
        remaining--;
        count++;
        _changed = true;
        attSnack(context, '📥 هەڵگیرا (بێ ئینتەرنێت) • ماوە لای تۆ: $remaining');
        continue;
      }
      if (!mounted) return;
      if (!c.ok) {
        attSnack(context, c.name == null ? lotMessage(c.status) : '${c.name}: ${lotMessage(c.status)}', ok: false);
        continue;
      }
      final left = await showAttSheet<int>(context, (_) => LotGiveSheet(lot: lot, check: c, remaining: remaining));
      if (left == null || !mounted) continue;
      remaining = left;
      count++;
      _changed = true;
      attSnack(context, '✅ ${lot.item} درا بە ${c.name} • ماوە لای تۆ: $remaining');
    }
    if (mounted) {
      if (remaining == 0 && count > 0) attSnack(context, 'هەموو ${lot.item}ـەکان دابەش کران ✅');
      await _load();
    }
  }

  Future<void> _open(StoreLot lot) async {
    final r = await showAttSheet<bool>(context, (_) => LotDetailSheet(lot: lot, keeper: widget.keeper));
    if (r == true) {
      _changed = true;
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lots = _lots;
    final open = lots?.where((l) => l.open).toList() ?? const <StoreLot>[];
    final closed = lots?.where((l) => !l.open).toList() ?? const <StoreLot>[];
    final held = open.fold<int>(0, (a, l) => a + l.remaining);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) Navigator.of(context).pop(_changed);
        },
        child: Scaffold(
          backgroundColor: AppColors.paper,
          appBar: AppBar(
            title: Text(widget.keeper ? 'دان بە چاودێر (بە کۆمەڵ)' : 'کەرەستەی لای من'),
            actions: [IconButton(tooltip: 'نوێکردنەوە', onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
          ),
          floatingActionButton: widget.keeper
              ? FloatingActionButton.extended(
                  key: const Key('lot-new'),
                  backgroundColor: _deep,
                  foregroundColor: Colors.white,
                  onPressed: _newLot,
                  icon: const Icon(Icons.group_add_rounded),
                  label: const Text('دانی نوێ بە چاودێر', style: TextStyle(fontWeight: FontWeight.w900)),
                )
              : null,
          body: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 96), children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1100),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _intro(held, open.length),
                    const SizedBox(height: 12),
                    if (_error)
                      attErrorView('بار نەکرا', _load)
                    else if (lots == null)
                      const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
                    else if (lots.isEmpty)
                      attEmptyView(Icons.inventory_2_outlined,
                          widget.keeper ? 'هێشتا هیچ کەرەستەیەک بە کۆمەڵ نەدراوە' : 'هیچ کەرەستەیەک لای تۆ نییە')
                    else ...[
                      if (open.isNotEmpty) attCardGrid([for (final l in open) _card(l)], minWidth: 360),
                      if (closed.isNotEmpty) ...[
                        Padding(
                          padding: EdgeInsets.only(top: 8, bottom: 8),
                          child: Text('داخراوەکان', style: TextStyle(fontWeight: FontWeight.w900, color: _muted)),
                        ),
                        attCardGrid([for (final l in closed) _card(l)], minWidth: 360),
                      ],
                    ],
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _intro(int held, int openCount) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          gradient: LinearGradient(colors: [Color(0xFF06221A), _deep, AppColors.emblemMid]),
        ),
        child: Row(children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: _gold, borderRadius: BorderRadius.circular(AppRadius.lg)),
            child: Icon(widget.keeper ? Icons.groups_rounded : Icons.qr_code_scanner_rounded, color: AppColors.deepText, size: 28),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                widget.keeper
                    ? (held > 0 ? '$held دانە لای چاودێرەکانە' : 'بە کۆمەڵ بیدە بە چاودێر')
                    : (held > 0 ? '$held دانە لای تۆیە بۆ دابەشکردن' : 'هیچ شتێک لای تۆ نەماوە'),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.lg),
              ),
              const SizedBox(height: 3),
              Text(
                widget.keeper
                    ? 'چاودێر QR ـی کرێکارەکان سکان دەکات و هەر دانەیەک دەچێتە سەر ئەکاونتی کرێکارەکە. ئەوەی دابەش نەکراوە لە مەخزەن ناژمێردرێت تا داخستنی بەشەکە.'
                    : 'دوگمەی سکان دابگرە و QR ـی باجی کرێکارەکان یەک لە دوای یەک بخوێنەوە. هەر دانەیەک دەچێتە سەر ئەکاونتی کرێکارەکە و لە سەر تۆ لادەچێت.',
                style: const TextStyle(color: Colors.white70, fontSize: AppText.sm, height: 1.5),
              ),
            ]),
          ),
        ]),
      );

  Widget _card(StoreLot l) {
    final done = !l.open;
    final scan = !widget.keeper && l.open && l.remaining > 0;
    return Material(
      key: Key('lot-${l.id}'),
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        side: BorderSide(color: l.open && l.remaining > 0 ? _gold.withValues(alpha: .7) : _line, width: 1.3),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        onTap: () => _open(l),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: done ? AppColors.paper : AppColors.soft(Color(0xFFFFF3DA)),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Icon(Icons.inventory_2_rounded, color: done ? _muted : AppColors.warn),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${l.taken} ${l.unit} ${l.item}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                  Text(
                    widget.keeper ? 'لای ${l.holderName} • ${_ago(l.at)}' : 'لە مەخزەن (${l.byName ?? ''}) • ${_ago(l.at)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: _muted, fontSize: AppText.sm),
                  ),
                ]),
              ),
              if (done)
                _pill('داخراوە', _muted)
              else if (l.remaining == 0)
                _pill('تەواو', AppColors.present),
            ]),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: l.progress,
                minHeight: 8,
                backgroundColor: AppColors.wash,
                color: AppColors.present,
              ),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: _stat('دابەشکراو', '${l.given}', AppColors.present)),
              if (!done && l.back > 0) Expanded(child: _stat('گەڕایەوە', '${l.back}', _muted)),
              Expanded(
                child: done
                    ? _stat('گەڕایەوە مەخزەن', '${l.returned ?? 0}', _muted)
                    : _stat(widget.keeper ? 'لای چاودێر' : 'لای تۆ', '${l.remaining}', AppColors.warn),
              ),
            ]),
            if (l.note.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('«${l.note}»', style: TextStyle(fontSize: AppText.sm, color: _muted)),
            ],
            if (scan) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 52,
                child: FilledButton.icon(
                  key: Key('lot-scan-${l.id}'),
                  style: FilledButton.styleFrom(
                    backgroundColor: _deep,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                  ),
                  onPressed: () => _scanLoop(l),
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  label: const Text('سکانی QR ـی کرێکار', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _stat(String label, String v, Color c) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: _muted, fontSize: AppText.xs)),
        Text(v, style: TextStyle(color: c, fontWeight: FontWeight.w900, fontSize: AppText.h2)),
      ]);
}

Widget _pill(String t, Color c) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.xl)),
      child: Text(t, style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
    );

// ═══════════════════════════════════════════════════════════════════
// 🆕 مەخزەندار: دانی نوێ بە چاودێر
// ═══════════════════════════════════════════════════════════════════
class NewLotSheet extends StatefulWidget {
  const NewLotSheet({super.key, required this.items});
  final List<StoreItem> items;

  @override
  State<NewLotSheet> createState() => _NewLotSheetState();
}

class _NewLotSheetState extends State<NewLotSheet> {
  List<LotHolder>? _holders;

  /// 🧺 چەند کەرەستە بە یەک جار: کەرەستە ← بڕ
  final Map<int, TextEditingController> _sel = {};
  LotHolder? _holder;
  final _note = TextEditingController();
  bool _busy = false;
  String? _err;

  List<StoreItem> get _items => [for (final i in widget.items) if (!i.fuel && i.active) i];

  @override
  void initState() {
    super.initState();
    LotApi.holders().then((h) {
      if (mounted) setState(() => _holders = h);
    }).catchError((Object e) {
      if (mounted) setState(() => _err = friendlyError(e));
    });
  }

  @override
  void dispose() {
    for (final c in _sel.values) {
      c.dispose();
    }
    _note.dispose();
    super.dispose();
  }

  StoreItem _it(int id) => _items.firstWhere((i) => i.id == id);
  int _n(int id) => int.tryParse(_sel[id]?.text.trim() ?? '') ?? 0;

  void _toggle(StoreItem i) => setState(() {
        final c = _sel.remove(i.id);
        if (c != null) {
          c.dispose();
        } else {
          _sel[i.id] = TextEditingController()..addListener(() => setState(() {}));
        }
        _err = null;
      });

  bool get _valid =>
      _sel.isNotEmpty && _holder != null && _sel.keys.every((id) => _n(id) > 0 && _n(id) <= _it(id).onHand);

  /// هەندێک بەش تۆمار کراون (تەنانەت ئەگەر دواتر یەکێک شکستی هێنا) ← لیستەکە نوێ بکرێتەوە
  bool _created = false;

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _err = null;
    });
    final done = <String>[];
    try {
      for (final id in _sel.keys.toList()) {
        final it = _it(id), n = _n(id);
        final r = await LotApi.create(id, _holder!.id, n, _note.text.trim());
        if (!mounted) return;
        if (r['status'] != 'ok') {
          setState(() => _err = '${it.name}: ${lotMessage('${r['status']}')}'
              '${done.isEmpty ? '' : '\n(${done.join('، ')} تۆمار کران)'}');
          return;
        }
        done.add('$n ${it.unit} ${it.name}');
        _created = true;
        setState(() => _sel.remove(id)?.dispose());
      }
      if (!mounted) return;
      attSnack(context, '${done.join('، ')} لەسەر ${_holder!.name} تۆمار کرا');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _err = '${friendlyError(e)}${done.isEmpty ? '' : '\n(${done.join('، ')} تۆمار کران)'}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = _sel.length;
    return PopScope(
      canPop: !_created,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) Navigator.of(context).pop(true);
      },
      child: _frame(n),
    );
  }

  /// دوگمەکە دەڵێت چی ماوە، نەک تەنها ناچالاک بێت
  String _buttonLabel(int n) {
    if (_holder == null) return 'سەرەتا چاودێرێک هەڵبژێرە';
    if (n == 0) return 'کەرەستەیەک هەڵبژێرە';
    final bad = _sel.keys.where((id) => _n(id) <= 0).map((id) => _it(id).name).toList();
    if (bad.isNotEmpty) return 'بڕی ${bad.first} بنووسە';
    if (_sel.keys.any((id) => _n(id) > _it(id).onHand)) return 'بڕەکە لە مەخزەن زیاترە';
    return n == 1 ? 'دان بە ${_first(_holder!.name)}' : 'دانی $n کەرەستە بە ${_first(_holder!.name)}';
  }

  String _first(String name) => name.trim().split(RegExp(r'\s+')).take(2).join(' ');

  Widget _step(int no, String text, {Widget? trailing, bool done = false}) => Padding(
        padding: const EdgeInsets.only(top: AppSpace.md, bottom: AppSpace.sm),
        child: Row(children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: done ? AppColors.present : _deep, shape: BoxShape.circle),
            child: done
                ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                : Text('$no', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.sm)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md))),
          ?trailing,
        ]),
      );

  Widget _holderCard(LotHolder h) {
    final on = _holder?.id == h.id;
    final initial = h.name.trim().isEmpty ? '?' : h.name.trim().characters.first;
    return Material(
      color: on ? _deep : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(color: on ? _deep : AttSheetFrame.line, width: on ? 2 : 1),
      ),
      child: InkWell(
        key: Key('lot-holder-${h.id}'),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: h.hasAccount && !_busy ? () => setState(() => _holder = h) : null,
        child: Opacity(
          opacity: h.hasAccount ? 1 : .5,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: on ? _gold : AppColors.wash,
                child: on
                    ? const Icon(Icons.check_rounded, color: Color(0xFF1B1405))
                    : Text(initial, style: TextStyle(color: _deep, fontWeight: FontWeight.w900, fontSize: AppText.lg)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_first(h.name),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w900, color: on ? Colors.white : AppColors.ink)),
                  Text(
                    [
                      if ((h.title ?? '').isNotEmpty) (h.title!.split('/').last),
                      if (!h.hasAccount) 'ئەکاونتی نییە',
                    ].join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: AppText.sm, color: on ? Colors.white70 : _muted),
                  ),
                ]),
              ),
              if (h.openLots > 0)
                Tooltip(
                  message: '${h.openLots} بەشی دابەش نەکراوی لایە',
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: on ? Colors.white24 : AppColors.warn.withValues(alpha: .14),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text('${h.openLots}',
                        style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: AppText.sm,
                            color: on ? Colors.white : AppColors.warn)),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _holders2() {
    if (_holders == null && _err == null) {
      return const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()));
    }
    final hs = _holders ?? const <LotHolder>[];
    if (hs.isEmpty) return AttSheetFrame.info('هیچ چاودێرێک نییە', icon: Icons.person_off_rounded);
    return LayoutBuilder(builder: (_, box) {
      final cols = box.maxWidth >= 520 ? 3 : 2;
      final w = (box.maxWidth - (cols - 1) * 8) / cols;
      return Wrap(spacing: 8, runSpacing: 8, children: [
        for (final h in hs) SizedBox(width: w, child: _holderCard(h)),
      ]);
    });
  }

  Widget _qtyCard(int id) {
    final it = _it(id);
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpace.sm),
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      decoration: BoxDecoration(
        color: AttSheetFrame.soft,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(storeItemIcon(it.name), size: 20, color: _deep),
          const SizedBox(width: 6),
          Expanded(child: Text(it.name, style: const TextStyle(fontWeight: FontWeight.w900))),
          IconButton(
            key: Key('lot-remove-$id'),
            tooltip: 'لابردنی ${it.name}',
            visualDensity: VisualDensity.compact,
            onPressed: _busy ? null : () => _toggle(it),
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ]),
        StoreQtyInput(
          fieldKey: Key('lot-qty-$id'),
          controller: _sel[id]!,
          unit: it.unit,
          label: 'بڕی ${it.name}',
          max: it.onHand,
          quick: const [5, 10, 20, 40],
          enabled: !_busy,
        ),
      ]),
    );
  }

  /// پوختە: پێش تۆمارکردن بە ڕوونی دەبینیت چی دەدرێت بە کێ
  Widget _summary() => Container(
        key: const Key('lot-summary'),
        margin: const EdgeInsets.only(top: AppSpace.md),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: _deep, borderRadius: BorderRadius.circular(AppRadius.lg)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.assignment_ind_rounded, color: _gold, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text('لەسەر ${_holder!.name} تۆمار دەکرێت',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
            ),
          ]),
          const SizedBox(height: 8),
          for (final id in _sel.keys)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(children: [
                Icon(storeItemIcon(_it(id).name), color: Colors.white70, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(_it(id).name, style: const TextStyle(color: Colors.white))),
                Text('${_n(id)} ${_it(id).unit}',
                    textDirection: TextDirection.rtl,
                    style: TextStyle(color: _gold, fontWeight: FontWeight.w900)),
              ]),
            ),
          const SizedBox(height: 8),
          const Text('چاودێر بە سکانی QR ـی کرێکار یەکە یەکە دابەشی دەکات',
              style: TextStyle(color: Colors.white70, fontSize: AppText.sm)),
        ]),
      );

  Widget _frame(int n) {
    final itemsDone = n > 0 && _sel.keys.every((id) => _n(id) > 0 && _n(id) <= _it(id).onHand);
    return AttSheetFrame(
      title: 'دانی کەرەستە بە چاودێر',
      subtitle: 'چاودێر، کەرەستە و بڕ هەڵبژێرە',
      accent: _deep,
      icon: Icons.group_add_rounded,
      button: attSheetButton(
        key: const Key('lot-send'),
        label: _buttonLabel(n),
        icon: _valid ? Icons.check_rounded : Icons.info_outline_rounded,
        color: _deep,
        onPressed: _valid && !_busy ? _send : null,
      ),
      children: [
        _step(1, 'بە کام چاودێر؟', done: _holder != null),
        _holders2(),
        _step(2, 'کام کەرەستانە؟',
            done: itemsDone,
            trailing: n == 0
                ? Text('دەتوانیت چەندێک هەڵبژێریت', style: TextStyle(color: _muted, fontSize: AppText.sm))
                : Text('$n هەڵبژێردرا', style: TextStyle(color: _deep, fontWeight: FontWeight.w800))),
        StoreItemGrid(
          keyPrefix: 'lot-item',
          items: _items,
          selected: _sel.keys.toSet(),
          disableEmpty: true,
          enabled: !_busy,
          badges: {for (final id in _sel.keys) if (_n(id) > 0) id: '${_n(id)}'},
          onTap: _toggle,
        ),
        if (_sel.isNotEmpty) ...[
          _step(3, 'چەند؟', done: itemsDone),
          for (final id in _sel.keys) _qtyCard(id),
        ],
        AttSheetFrame.label('تێبینی (ئارەزوومەندانە)'),
        TextField(
          key: const Key('lot-note'),
          controller: _note,
          maxLength: 200,
          decoration: const InputDecoration(hintText: 'بۆ نموونە: بۆ تیمی سەر جادە'),
        ),
        if (_valid) _summary(),
        if (_err != null) ...[const SizedBox(height: 8), AttSheetFrame.info(_err!, color: attRed, icon: Icons.error_outline_rounded)],
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// ✋ چاودێر: پێدان بە کرێکارێک (دوای سکان)
// ═══════════════════════════════════════════════════════════════════
/// ئەنجام: ژمارەی ماوە لای چاودێر (دوای دان)، یان null ئەگەر پاشگەز بووەوە
class LotGiveSheet extends StatefulWidget {
  const LotGiveSheet({super.key, required this.lot, required this.check, required this.remaining});
  final StoreLot lot;
  final LotCheck check;
  final int remaining;

  @override
  State<LotGiveSheet> createState() => _LotGiveSheetState();
}

class _LotGiveSheetState extends State<LotGiveSheet> {
  String? _reason;
  bool _busy = false;
  String? _err;

  Future<void> _give() async {
    setState(() {
      _busy = true;
      _err = null;
    });
    try {
      final r = await LotApi.give(widget.lot.id, widget.check.id!, widget.check.hasOpen ? _reason : null);
      if (!mounted) return;
      if (r['status'] == 'ok') {
        Navigator.pop(context, (r['remaining'] as num?)?.toInt() ?? widget.remaining - 1);
      } else {
        setState(() => _err = lotMessage('${r['status']}'));
      }
    } catch (e) {
      if (mounted) setState(() => _err = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.check;
    final l = widget.lot;
    final needReason = c.hasOpen;
    return AttSheetFrame(
      title: c.name ?? '',
      subtitle: [if ((c.title ?? '').isNotEmpty) c.title!, 'ژمارە ${c.id}'].join(' • '),
      accent: _deep,
      button: attSheetButton(
        key: const Key('lot-give'),
        label: needReason ? 'گۆڕینەوە: ${l.item} بدە' : 'دانی ${l.item}',
        icon: needReason ? Icons.autorenew_rounded : Icons.check_rounded,
        color: needReason ? AppColors.warn : AppColors.present,
        onPressed: _busy || (needReason && _reason == null) ? null : _give,
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(AppRadius.lg)),
          child: Row(children: [
            Icon(Icons.inventory_2_rounded, color: AppColors.deepText, size: 30),
            const SizedBox(width: 10),
            Expanded(
              child: Text('1 ${l.unit} ${l.item}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl)),
            ),
            Text('لای تۆ: ${widget.remaining}', style: TextStyle(fontWeight: FontWeight.w800, color: _muted)),
          ]),
        ),
        if (needReason) ...[
          const SizedBox(height: 12),
          AttSheetFrame.info(
            c.thisLot
                ? 'ئەم کرێکارە ${c.lastDays == 0 ? 'ئەمڕۆ' : '${c.lastDays} ڕۆژ لەمەوبەر'} لەم بەشەوە ${l.item}ی وەرگرتووە. ئەگەر بە هەڵە دووبارە سکانت کردووە، پاشگەز ببەرەوە.'
                : 'ئەم کرێکارە ${c.lastDays == 0 ? 'ئەمڕۆ' : '${c.lastDays} ڕۆژ لەمەوبەر'} ${l.item}ی وەرگرتووە. بۆ دانی تازە، بڵێ کۆنەکە چی لێهاتووە.',
            color: AppColors.warn,
            icon: Icons.warning_amber_rounded,
          ),
          AttSheetFrame.label('کۆنەکە چی لێهاتووە؟'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (k, v) in lotReasons)
              ChoiceChip(
                key: Key('lot-reason-$k'),
                selected: _reason == k,
                onSelected: (_) => setState(() => _reason = k),
                label: Text(v),
                labelStyle: TextStyle(fontWeight: FontWeight.w800, color: _reason == k ? Colors.white : AppColors.ink),
                selectedColor: AppColors.warn,
                showCheckmark: false,
              ),
          ]),
        ] else ...[
          const SizedBox(height: 12),
          AttSheetFrame.info('دەچێتە سەر ئەکاونتی ${c.name} و لە ژمارەی لای تۆ کەم دەبێتەوە.',
              color: AppColors.present, icon: Icons.check_circle_outline_rounded),
        ],
        if (_err != null) ...[const SizedBox(height: 8), AttSheetFrame.info(_err!, color: attRed, icon: Icons.error_outline_rounded)],
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// 📋 وردەکاری بەشێک: کێ وەریگرتووە + داخستن (مەخزەندار) / هەڵوەشاندنەوە (هەمان ڕۆژ)
// ═══════════════════════════════════════════════════════════════════
class LotDetailSheet extends StatefulWidget {
  const LotDetailSheet({super.key, required this.lot, required this.keeper});
  final StoreLot lot;
  final bool keeper;

  @override
  State<LotDetailSheet> createState() => _LotDetailSheetState();
}

class _LotDetailSheetState extends State<LotDetailSheet> {
  List<LotGiven>? _given;
  List<LotReturn> _rets = const [];
  late int _qty = widget.lot.qty, _back = widget.lot.back;
  bool _busy = false;
  bool _changed = false;
  String? _err;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final g = await LotApi.given(widget.lot.id);
      if (mounted) setState(() => _given = g);
    } catch (e) {
      if (mounted) setState(() => _err = friendlyError(e));
    }
    try {
      final r = await LotApi.returns(widget.lot.id);
      if (mounted) setState(() => _rets = r);
    } catch (_) {
      // لیستی گەڕانەوەکان تەنها زانیاری زیادەیە
    }
  }

  Future<void> _undo(LotGiven g) async {
    final ok = await attConfirm(context,
        title: 'هەڵوەشاندنەوەی دان بە ${g.worker}؟',
        message: 'لە ئەکاونتی کرێکارەکە لادەچێت و دەگەڕێتەوە سەر ژمارەی لای چاودێر.',
        action: 'هەڵوەشاندنەوە');
    if (!ok || !mounted) return;
    final r = await LotApi.undo(g.moveId);
    if (!mounted) return;
    if (r == 'ok') {
      _changed = true;
      attSnack(context, 'هەڵوەشایەوە');
      _load();
    } else {
      attSnack(context, lotMessage(r), ok: false);
    }
  }

  int get _left => _qty - (_given?.length ?? widget.lot.given);

  /// گەڕاندنەوەی بەشێک: وەک ٤٠ یەلەک درا، ٢٠ی هێنایەوە
  Future<void> _giveBack() async {
    final l = widget.lot;
    final max = _left;
    if (max <= 0) return;
    final qc = TextEditingController(text: '$max');
    final nc = TextEditingController();
    final n = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final v = int.tryParse(qc.text.trim()) ?? 0;
        final ok = v > 0 && v <= max;
        return AttAlert(
          icon: const Icon(Icons.assignment_return_rounded, color: Color(0xFF14563C)),
          title: Text('چەند ${l.unit} ${l.item} هێنایەوە؟'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('لای ${l.holderName}: $max ${l.unit}', style: TextStyle(color: _muted)),
            const SizedBox(height: 10),
            TextField(
              key: const Key('lot-ret-qty'),
              controller: qc,
              autofocus: true,
              keyboardType: TextInputType.number,
              onChanged: (_) => set(() {}),
              decoration: InputDecoration(
                labelText: 'ژمارە',
                suffixText: l.unit,
                errorText: qc.text.isEmpty || ok ? null : 'لە ١ تا $max',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('lot-ret-note'),
              controller: nc,
              decoration: const InputDecoration(labelText: 'تێبینی (ئارەزوومەندانە)'),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('پاشگەزبوونەوە')),
            FilledButton(
              key: const Key('lot-ret-go'),
              onPressed: ok ? () => Navigator.pop(ctx, v) : null,
              child: Text(ok ? 'وەرگرتنەوەی $v ${l.unit}' : 'وەرگرتنەوە'),
            ),
          ],
        );
      }),
    );
    final note = nc.text.trim();
    // دوای تەواوبوونی ئەنیمەیشنی داخستنی دیالۆگەکە لادەبرێن
    Future.delayed(const Duration(milliseconds: 600), () {
      qc.dispose();
      nc.dispose();
    });
    if (n == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final r = await LotApi.giveBack(l.id, n, note);
      if (!mounted) return;
      if (r['status'] == 'ok') {
        _changed = true;
        attSnack(context, '$n ${l.unit} گەڕایەوە ناو مەخزەن و لەسەر ${l.holderName} لاچوو');
        if (r['closed'] == true) {
          Navigator.pop(context, true);
          return;
        }
        setState(() {
          _qty -= n;
          _back += n;
        });
        _load();
      } else {
        attSnack(context, lotMessage('${r['status']}'), ok: false);
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _close() async {
    final l = widget.lot;
    final left = _left;
    final ok = await attConfirm(context,
        title: 'داخستنی ئەم بەشە؟',
        message: left > 0
            ? '$left ${l.unit} ${l.item} لە ${l.holderName} وەردەگریتەوە و دەگەڕێتەوە ناو مەخزەن.'
            : 'هەمووی دابەش کراوە؛ تەنها دادەخرێت.',
        action: 'داخستن',
        danger: false);
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final r = await LotApi.close(l.id);
      if (!mounted) return;
      if (r['status'] == 'ok') {
        attSnack(context, '${r['returned']} ${l.unit} گەڕایەوە ناو مەخزەن');
        Navigator.pop(context, true);
      } else {
        attSnack(context, lotMessage('${r['status']}'), ok: false);
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = widget.lot;
    final now = DateTime.now();
    final g = _given;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: AttSheetFrame(
        title: '${l.taken} ${l.unit} ${l.item}',
        subtitle: 'لای ${l.holderName} • ${_ago(l.at)}',
        accent: _deep,
        icon: Icons.inventory_2_rounded,
        button: widget.keeper && l.open
            ? attSheetButton(
                key: const Key('lot-close'),
                label: 'داخستن و وەرگرتنەوەی ماوە',
                icon: Icons.assignment_return_rounded,
                color: _deep,
                onPressed: _busy ? null : _close,
              )
            : attSheetButton(
                label: 'داخستن', icon: Icons.close_rounded, color: _deep, onPressed: () => Navigator.pop(context, _changed)),
        children: [
          Row(children: [
            Expanded(child: _box('دابەشکراو', '${g?.length ?? l.given}', AppColors.present)),
            const SizedBox(width: 8),
            Expanded(child: _box('گەڕایەوە', '${l.open ? _back : (l.returned ?? _back)}', _muted)),
            if (l.open) ...[
              const SizedBox(width: 8),
              Expanded(child: _box('ماوە لای', '$_left', AppColors.warn)),
            ],
          ]),
          if (widget.keeper && l.open && _left > 0) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const Key('lot-return'),
              onPressed: _busy ? null : _giveBack,
              icon: const Icon(Icons.keyboard_return_rounded),
              label: const Text('گەڕاندنەوەی بەشێک بۆ مەخزەن'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
            ),
          ],
          if (_rets.isNotEmpty) ...[
            AttSheetFrame.label('گەڕانەوەکان بۆ مەخزەن'),
            for (final r in _rets)
              Padding(
                key: Key('lot-ret-${r.id}'),
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(children: [
                  Icon(Icons.keyboard_return_rounded, size: 18, color: _muted),
                  const SizedBox(width: 8),
                  Text('${r.qty} ${l.unit}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      [_ago(r.at), if (r.by != null) r.by!, if (r.note.isNotEmpty) r.note].join(' • '),
                      style: TextStyle(fontSize: AppText.xs, color: _muted),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ]),
              ),
          ],
          if (l.note.isNotEmpty) ...[const SizedBox(height: 8), Text('«${l.note}»', style: TextStyle(color: _muted))],
          AttSheetFrame.label('کێ وەریگرتووە؟'),
          if (_err != null)
            AttSheetFrame.info(_err!, color: attRed, icon: Icons.error_outline_rounded)
          else if (g == null)
            const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
          else if (g.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('هێشتا بە کەس نەدراوە', textAlign: TextAlign.center, style: TextStyle(color: _muted)),
            )
          else
            for (final (i, x) in g.indexed)
              Container(
                key: Key('lot-given-${x.moveId}'),
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
                decoration: BoxDecoration(
                  color: AttSheetFrame.soft,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Row(children: [
                  SizedBox(
                    width: 28,
                    child: Text('${g.length - i}',
                        textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w900, color: _muted)),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(x.worker, style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text(
                        [_ago(x.at), if (x.replaced != null) 'گۆڕینەوە: ${lotReasonLabel(x.replaced)}'].join(' • '),
                        style: TextStyle(fontSize: AppText.xs, color: _muted),
                      ),
                    ]),
                  ),
                  if (l.open && x.undoable(now))
                    IconButton(
                      key: Key('lot-undo-${x.moveId}'),
                      tooltip: 'هەڵوەشاندنەوە',
                      onPressed: () => _undo(x),
                      icon: const Icon(Icons.undo_rounded, color: attRed),
                    ),
                ]),
              ),
        ],
      ),
    );
  }

  Widget _box(String label, String v, Color c) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: c.withValues(alpha: .08), borderRadius: BorderRadius.circular(AppRadius.lg)),
        child: Column(children: [
          Text(v, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.h2, color: c)),
          Text(label, style: TextStyle(color: _muted, fontSize: AppText.sm)),
        ]),
      );
}

// ═══════════════════════════════════════════════════════════════════
// 🟡 چاودێر: شریتی «X دانە لای تۆیە» لە سەرەوەی لیستی ئامادەبوون
// ═══════════════════════════════════════════════════════════════════
class MyLotsBanner extends StatefulWidget {
  const MyLotsBanner({super.key});

  @override
  State<MyLotsBanner> createState() => _MyLotsBannerState();
}

class _MyLotsBannerState extends State<MyLotsBanner> {
  List<StoreLot> _open = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await LotApi.list(days: 1);
      if (mounted) setState(() => _open = [for (final x in l) if (x.mine && x.open && x.remaining > 0) x]);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_open.isEmpty) return const SizedBox.shrink();
    final total = _open.fold<int>(0, (a, l) => a + l.remaining);
    final what = _open.map((l) => '${l.remaining} ${l.item}').join('، ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: AppColors.soft(Color(0xFFE9F4EE)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: AppColors.present.withValues(alpha: .4)),
        ),
        child: InkWell(
          key: const Key('lots-banner'),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: () async {
            await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StoreLotsScreen()));
            await _load();
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Icon(Icons.inventory_2_rounded, color: AppColors.deepText),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$total دانە کەرەستە لای تۆیە بۆ دابەشکردن',
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                  Text(what, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: _muted, fontSize: AppText.sm)),
                ]),
              ),
              Icon(Icons.qr_code_scanner_rounded, color: AppColors.deepText),
            ]),
          ),
        ),
      ),
    );
  }
}
